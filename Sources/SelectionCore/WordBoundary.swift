import Foundation

/// Expands a UTF-16 character offset into the word that contains it.
///
/// Accessibility ranges are UTF-16 offsets, not `String.Index` values. The
/// tokenizer below therefore works on `NSString` so a word containing emoji or
/// composed characters cannot shift the range by a few code units.
enum WordBoundary {
    static let maximumWordLength = 80

    static func range(at offset: Int, in text: String) -> NSRange? {
        let nsText = text as NSString
        guard nsText.length > 0 else { return nil }

        var anchor = min(max(offset, 0), nsText.length - 1)
        var found: NSRange?

        // A pointer at the end of a line often reports the insertion point
        // after the last character. Walk back a few characters instead of
        // returning nil for an otherwise obvious word.
        for _ in 0..<8 {
            found = wordRange(containing: anchor, in: nsText)
            if found != nil { break }
            guard anchor > 0 else { break }
            anchor -= 1
        }

        guard var range = found ?? contiguousRange(around: anchor, in: nsText) else { return nil }
        range = trimmed(range, in: nsText)
        range = expandedHyphenated(range, in: nsText)
        guard range.length > 0,
              range.length <= maximumWordLength,
              range.location + range.length <= nsText.length else {
            return nil
        }

        let word = nsText.substring(with: range)
        guard !word.contains("\n"), !word.contains("\r") else { return nil }
        guard word.rangeOfCharacter(from: .alphanumerics) != nil else { return nil }
        return range
    }

    private static func wordRange(containing offset: Int, in text: NSString) -> NSRange? {
        var result: NSRange?
        text.enumerateSubstrings(
            in: NSRange(location: 0, length: text.length),
            options: [.byWords, .substringNotRequired]
        ) { _, range, _, stop in
            guard range.length > 0 else { return }
            if range.location <= offset && offset < range.location + range.length {
                result = range
                stop.pointee = true
            }
        }
        return result
    }

    /// Tokenizers can include a trailing comma or a leading quote. Strip only
    /// the outer punctuation/whitespace so `state-of-the-art` and `don't`
    /// remain intact.

    /// Chinese text is not reliably segmented by `.byWords` on every system
    /// locale. Fall back to a contiguous alphanumeric/CJK run so hover lookup
    /// still produces a useful string instead of nothing.
    private static func contiguousRange(around offset: Int, in text: NSString) -> NSRange? {
        guard offset >= 0, offset < text.length else { return nil }
        var start = offset
        var end = offset + 1
        while start > 0, isWordScalar(text.character(at: start - 1)) {
            start -= 1
        }
        while end < text.length, isWordScalar(text.character(at: end)) {
            end += 1
        }
        guard end > start else { return nil }
        return NSRange(location: start, length: end - start)
    }

    /// Keep compounds such as `state-of-the-art` together when the pointer is
    /// over any hyphen-separated segment. The tokenizer treats each segment as
    /// a separate word, which would otherwise translate only “of”.
    private static func expandedHyphenated(_ range: NSRange, in text: NSString) -> NSRange {
        var start = range.location
        var end = range.location + range.length

        while end < text.length, text.character(at: end) == 0x2D {
            let nextStart = end + 1
            guard nextStart < text.length, isWordScalar(text.character(at: nextStart)) else { break }
            var nextEnd = nextStart
            while nextEnd < text.length, isWordScalar(text.character(at: nextEnd)) {
                nextEnd += 1
            }
            end = nextEnd
        }

        while start > 0, text.character(at: start - 1) == 0x2D {
            let previousEnd = start - 1
            guard previousEnd > 0, isWordScalar(text.character(at: previousEnd - 1)) else { break }
            var previousStart = previousEnd - 1
            while previousStart > 0, isWordScalar(text.character(at: previousStart - 1)) {
                previousStart -= 1
            }
            start = previousStart
        }

        return NSRange(location: start, length: end - start)
    }

    private static func isWordScalar(_ value: unichar) -> Bool {
        guard let scalar = UnicodeScalar(value) else { return false }
        return CharacterSet.alphanumerics.contains(scalar)
            || scalar == "'"
            || scalar == "’"
    }

    private static func trimmed(_ range: NSRange, in text: NSString) -> NSRange {
        var start = range.location
        var end = range.location + range.length
        let trimmable = CharacterSet.whitespacesAndNewlines
            .union(.punctuationCharacters)
            .union(.symbols)

        while start < end {
            let scalar = text.character(at: start)
            guard let unicode = UnicodeScalar(scalar), trimmable.contains(unicode) else { break }
            start += 1
        }
        while end > start {
            let scalar = text.character(at: end - 1)
            guard let unicode = UnicodeScalar(scalar), trimmable.contains(unicode) else { break }
            end -= 1
        }
        return NSRange(location: start, length: end - start)
    }
}
