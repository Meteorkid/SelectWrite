import Foundation

/// A compact encrypted search index for history records.
///
/// SQLite cannot run `LIKE` against AES-GCM ciphertext, and decrypting the
/// whole account for every keystroke does not scale. Each record instead gets
/// a Bloom filter of its normalized Unicode-scalar 1-grams and 2-grams. The bits
/// are derived from an HMAC subkey, so the filter reveals nothing readable
/// without the Keychain secret. A query checks the filter first and only the
/// possible matches are decrypted and verified with the original substring
/// semantics.
enum HistorySearchBloom {
    private static let minBits = 512
    private static let maxBits = 32_768
    private static let bitsPerGram = 8
    private static let hashCount = 4

    static func make(for record: QueryRecord, cipher: HistoryCipher) -> Data {
        let fields = [
            record.sourceText,
            record.translatedText,
            record.context,
            record.appName
        ]
        // Foundation's localized case-insensitive search applies collation
        // equivalences that simple folding cannot reproduce (for example
        // Devanagari virama + consonant vs. anusvara). Records containing
        // combining marks use an all-ones filter so those equivalences are
        // never hidden; the exact check still decides the final result.
        if fields.contains(where: containsNonBaseCharacter) {
            return Data(repeating: 0xFF, count: minBits / 8)
        }
        var result = grams(in: record.sourceText)
        result.formUnion(grams(in: record.translatedText))
        result.formUnion(grams(in: record.context))
        result.formUnion(grams(in: record.appName))
        return make(grams: result, cipher: cipher)
    }

    static func make(grams: Set<String>, cipher: HistoryCipher) -> Data {
        let bitCount = bitCount(for: grams.count)
        var bytes = [UInt8](repeating: 0, count: bitCount / 8)
        for gram in grams {
            guard let digest = cipher.blindIndexDigest(for: gram) else { continue }
            let first = word(from: digest, offset: 0)
            let second = word(from: digest, offset: 8) | 1
            for index in 0..<hashCount {
                let position = Int(
                    (first &+ UInt64(index) &* second) % UInt64(bitCount)
                )
                bytes[position >> 3] |= UInt8(1 << (position & 7))
            }
        }
        return Data(bytes)
    }

    /// A query with one scalar uses the 1-gram index; longer queries use all
    /// of their scalar 2-grams. Scalars rather than Characters are important:
    /// Foundation treats a ZWJ family emoji as one Character and also reports
    /// its individual people as matches, so Character n-grams would miss that
    /// case. The exact substring check happens later, so Bloom collisions can
    /// only add candidates, never remove a match.
    static func queryGrams(for search: String) -> [String] {
        var scalars = Array(normalize(search).unicodeScalars)
        // A combining mark in the query can be ignored by Foundation's
        // localized comparison (for example "क़" matches "क"). Remove
        // non-base scalars for candidate selection; records that actually
        // contain marks already use an all-ones filter.
        if scalars.contains(where: { CharacterSet.nonBaseCharacters.contains($0) }) {
            let baseScalars = scalars.filter {
                !CharacterSet.nonBaseCharacters.contains($0)
            }
            if !baseScalars.isEmpty {
                scalars = baseScalars
            }
        }
        guard !scalars.isEmpty else { return [] }
        if scalars.count == 1 {
            return [String(scalars[0])]
        }
        var grams = Set<String>()
        for index in 0..<(scalars.count - 1) {
            grams.insert(String(scalars[index]) + String(scalars[index + 1]))
        }
        return Array(grams)
    }

    /// HMAC digests for a query's grams, computed once per search rather than
    /// once per candidate row. Full-history searches can probe tens of
    /// thousands of filters, so repeating HMAC-SHA256 inside the row loop was
    /// the dominant cost of a rare-term query.
    struct QueryHash {
        let first: UInt64
        let second: UInt64
    }

    /// Returns the precomputed digests for `grams`. If the cipher cannot
    /// produce a digest, returns `nil` so the caller treats every row as a
    /// possible match rather than hiding results.
    static func queryHashes(
        for grams: [String],
        cipher: HistoryCipher
    ) -> [QueryHash]? {
        var hashes: [QueryHash] = []
        hashes.reserveCapacity(grams.count)
        for gram in grams {
            guard let digest = cipher.blindIndexDigest(for: gram),
                  digest.count >= 16 else {
                return nil
            }
            hashes.append(
                QueryHash(
                    first: word(from: digest, offset: 0),
                    second: word(from: digest, offset: 8) | 1
                )
            )
        }
        return hashes
    }

    /// Returns `true` when the filter may contain every query gram. A missing
    /// or malformed filter is treated as a possible match so an interrupted
    /// backfill cannot hide a record; the caller decrypts and verifies it.
    static func mightContain(
        blob: Data?,
        hashes: [QueryHash]?
    ) -> Bool {
        guard let blob, isValid(blob) else { return true }
        guard let hashes else { return true }
        let bitCount = blob.count * 8
        for hash in hashes {
            for index in 0..<hashCount {
                let position = Int(
                    (hash.first &+ UInt64(index) &* hash.second) % UInt64(bitCount)
                )
                let mask = UInt8(1 << (position & 7))
                if blob[position >> 3] & mask == 0 {
                    return false
                }
            }
        }
        return true
    }

    /// A valid filter is a power-of-two number of bytes between the configured
    /// minimum and maximum. Anything else is treated as "maybe" so corrupt or
    /// tampered data can never hide a matching row.
    private static func isValid(_ blob: Data) -> Bool {
        let byteCount = blob.count
        guard byteCount >= minBits / 8, byteCount <= maxBits / 8 else {
            return false
        }
        return byteCount & (byteCount - 1) == 0
    }

    private static func containsNonBaseCharacter(_ text: String) -> Bool {
        if text.unicodeScalars.contains(where: CharacterSet.nonBaseCharacters.contains) {
            return true
        }
        // A precomposed character can decompose into a base plus a mark
        // under NFKC (for example Devanagari QA). Check that form too.
        return text.precomposedStringWithCompatibilityMapping.unicodeScalars.contains(
            where: CharacterSet.nonBaseCharacters.contains
        )
    }

    private static func grams(in text: String) -> Set<String> {
        let scalars = Array(normalize(text).unicodeScalars)
        var grams = Set<String>()
        for scalar in scalars {
            grams.insert(String(scalar))
        }
        guard scalars.count > 1 else { return grams }
        for index in 0..<(scalars.count - 1) {
            grams.insert(String(scalars[index]) + String(scalars[index + 1]))
        }
        return grams
    }

    private static func normalize(_ text: String) -> String {
        text.folding(
            options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive],
            locale: .current
        )
        .lowercased()
        .precomposedStringWithCompatibilityMapping
    }

    private static func bitCount(for gramCount: Int) -> Int {
        let desired = min(maxBits, max(minBits, gramCount * bitsPerGram))
        var bits = minBits
        while bits < desired {
            bits <<= 1
        }
        return min(bits, maxBits)
    }

    private static func word(from data: Data, offset: Int) -> UInt64 {
        var value: UInt64 = 0
        for index in 0..<8 {
            value = (value << 8) | UInt64(data[offset + index])
        }
        return value
    }
}
