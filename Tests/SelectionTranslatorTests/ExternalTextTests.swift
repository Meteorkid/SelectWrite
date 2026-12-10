import XCTest
@testable import SelectionTranslator

final class ExternalTextTests: XCTestCase {
    func testIdenticalTextAtDifferentLocationsIsStale() throws {
        let draft = "测试 + 测试"
        let first = try XCTUnwrap(ExternalTextSnapshot(
            value: draft, range: NSRange(location: 0, length: 2), allowCaret: false
        ))
        let second = try XCTUnwrap(ExternalTextSnapshot(
            value: draft, range: NSRange(location: 5, length: 2), allowCaret: false
        ))
        XCTAssertEqual(first.text, second.text)
        XCTAssertNotEqual(first, second)
    }

    func testCaretChecksFullValueButExposesOnlyShortPrefix() throws {
        let prefix = String(repeating: "好", count: 399) + "🙂"
        let caret = NSRange(location: 402, length: 0)
        let original = try XCTUnwrap(ExternalTextSnapshot(
            value: "甲" + prefix, range: caret, allowCaret: true
        ))
        XCTAssertEqual(original.text, "")
        XCTAssertEqual(original.prefix, prefix)
        XCTAssertTrue(original.atLineEnd)
        for value in ["乙" + prefix, "甲" + prefix + "新"] {
            let changed = try XCTUnwrap(ExternalTextSnapshot(value: value, range: caret, allowCaret: true))
            XCTAssertNotEqual(original, changed)
            XCTAssertEqual(changed.atLineEnd, !value.hasSuffix("新"))
        }
    }

    func testReadbackRequiresExactReplacementAtTheOriginalRange() throws {
        let target = try XCTUnwrap(ExternalTextSnapshot(
            value: "🙂搜索 搜索", range: NSRange(location: 2, length: 2), allowCaret: false
        ))
        XCTAssertTrue(target.matchesReplacement("检索", in: "🙂检索 搜索"))
        XCTAssertFalse(target.matchesReplacement("检索", in: "🙂搜索 检索"))
        XCTAssertFalse(target.matchesReplacement("检索", in: "🙂搜索 搜索"))
    }

    func testRejectsInvalidUTF16OffsetsAndUnexpectedCaret() {
        for offset in [1, 3, Int.max] {
            XCTAssertNil(ExternalTextSnapshot(
                value: "🙂", range: NSRange(location: offset, length: 0), allowCaret: true
            ))
        }
        XCTAssertNil(ExternalTextSnapshot(value: "🙂", range: NSRange(location: 0, length: 1), allowCaret: false))
        XCTAssertNil(ExternalTextSnapshot(value: "e\u{301}", range: NSRange(location: 1, length: 0), allowCaret: true))
        XCTAssertNil(ExternalTextSnapshot(value: "文", range: NSRange(location: 1, length: 0), allowCaret: false))
    }
}
