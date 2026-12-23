import XCTest
@testable import SelectionTranslator

final class PermissionGrantPolicyTests: XCTestCase {
    func testOlderMacUsesDragOrPlus() {
        XCTAssertEqual(
            PermissionGrantPolicy.style(for: OperatingSystemVersion(majorVersion: 26, minorVersion: 6, patchVersion: 0)),
            .dragOrPlus
        )
        XCTAssertEqual(
            PermissionGrantPolicy.style(for: OperatingSystemVersion(majorVersion: 27, minorVersion: 2, patchVersion: 1)),
            .dragOrPlus
        )
    }

    func testMacOS273AndLaterUsePlusOnly() {
        XCTAssertEqual(
            PermissionGrantPolicy.style(for: OperatingSystemVersion(majorVersion: 27, minorVersion: 3, patchVersion: 0)),
            .plusButtonOnly
        )
        XCTAssertEqual(
            PermissionGrantPolicy.style(for: OperatingSystemVersion(majorVersion: 27, minorVersion: 4, patchVersion: 0)),
            .plusButtonOnly
        )
        XCTAssertEqual(
            PermissionGrantPolicy.style(for: OperatingSystemVersion(majorVersion: 28, minorVersion: 0, patchVersion: 0)),
            .plusButtonOnly
        )
    }

    func testAccessibilityPaneNameMatchesGrantStyle() {
        XCTAssertEqual(PermissionGrantPolicy.accessibilitySettingsName(for: .dragOrPlus), "辅助功能")
        XCTAssertEqual(PermissionGrantPolicy.accessibilitySettingsName(for: .plusButtonOnly), "系统与 App 保护覆盖")
    }
}