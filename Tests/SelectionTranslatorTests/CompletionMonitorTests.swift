import CoreGraphics
import XCTest
@testable import SelectionTranslator

final class CompletionMonitorTests: XCTestCase {
    func testInputMethodKeepsOrdinaryTab() {
        XCTAssertFalse(CompletionKey.optionTab.accepts(flags: [], repeating: false))
        XCTAssertTrue(CompletionKey.optionTab.accepts(flags: .maskAlternate, repeating: false))
        XCTAssertFalse(CompletionKey.tab.accepts(flags: .maskAlternate, repeating: false))
        XCTAssertTrue(CompletionKey.tab.accepts(flags: [], repeating: false))
    }

    func testOtherShortcutsAndKeyRepeatPassThrough() {
        for shortcut in [CompletionKey.tab, .optionTab] {
            for modifier: CGEventFlags in [.maskCommand, .maskShift, .maskControl, .maskSecondaryFn] {
                XCTAssertFalse(shortcut.accepts(flags: modifier, repeating: false))
                XCTAssertFalse(shortcut.accepts(flags: modifier.union(.maskAlternate), repeating: false))
            }
            XCTAssertFalse(shortcut.accepts(flags: [], repeating: true))
            XCTAssertFalse(shortcut.accepts(flags: .maskAlternate, repeating: true))
        }
    }

    func testOnlyShortVisibleSingleLineSuggestionsAreAccepted() {
        XCTAssertTrue(CompletionMonitor.validSuffix(" 先核查重复题。"))
        XCTAssertTrue(CompletionMonitor.validSuffix(String(repeating: "文", count: 160)))
        for invalid in ["", "  ", "a\nb", "a\tb", "a\u{2028}b", String(repeating: "x", count: 161)] {
            XCTAssertFalse(CompletionMonitor.validSuffix(invalid))
        }
    }
}
