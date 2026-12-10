import XCTest
@testable import SelectionTranslator

final class HoverWordTests: XCTestCase {
    private func word(at offset: Int, in text: String) -> String? {
        guard let range = WordBoundary.range(at: offset, in: text) else { return nil }
        return (text as NSString).substring(with: range)
    }

    func testWordRangeExpandsFromUTF16Offset() {
        let text = "The quick brown fox jumps over the lazy dog."
        XCTAssertEqual(word(at: 6, in: text), "quick")
        XCTAssertEqual(word(at: 22, in: text), "jumps")
        XCTAssertEqual(word(at: text.utf16.count - 1, in: text), "dog")
    }

    func testWordRangeKeepsInternalApostropheAndHyphen() {
        XCTAssertEqual(word(at: 2, in: "don't stop"), "don't")
        XCTAssertEqual(word(at: 7, in: "state-of-the-art design"), "state-of-the-art")
    }

    func testWordRangeTrimsSurroundingPunctuation() {
        let text = "\"quoted\", then (parenthesized)."
        XCTAssertEqual(word(at: 2, in: text), "quoted")
        XCTAssertEqual(word(at: 12, in: text), "then")
        XCTAssertEqual(word(at: 20, in: text), "parenthesized")
    }

    func testWordRangeHandlesCJKAndEmojiWithoutCrashing() {
        XCTAssertNotNil(WordBoundary.range(at: 2, in: "这是翻译工具"))
        XCTAssertNotNil(WordBoundary.range(at: 8, in: "hello 👋 world"))
        XCTAssertNil(WordBoundary.range(at: 0, in: " \n\t "))
    }
}
