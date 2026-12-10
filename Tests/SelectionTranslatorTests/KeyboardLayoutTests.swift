import XCTest
import Carbon.HIToolbox
@testable import SelectionTranslator

final class KeyboardLayoutTests: XCTestCase {
    func testPureMappingIsCaseInsensitive() {
        XCTAssertEqual(
            KeyboardLayout.keyCode(for: "c", mapping: ["c": 8]),
            8
        )
        XCTAssertEqual(
            KeyboardLayout.keyCode(for: "C", mapping: ["c": 8]),
            8
        )
    }

    func testPureMappingReturnsNilForUnknownCharacter() {
        XCTAssertNil(
            KeyboardLayout.keyCode(for: "z", mapping: ["c": 8])
        )
    }

    func testCurrentLayoutCanResolveCopyKey() async throws {
        let keyCode = try await MainActor.run {
            try XCTUnwrap(KeyboardLayout.keyCode(for: "c"))
        }
        XCTAssertLessThan(keyCode, 128)
    }

    func testANSIKeyRemainsAvailableAsFallback() {
        XCTAssertEqual(CGKeyCode(kVK_ANSI_C), 8)
    }
}
