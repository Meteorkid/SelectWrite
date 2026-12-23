import XCTest
@testable import SelectionTranslator

final class PermissionPanelPlacementTests: XCTestCase {
    private let screen = CGRect(x: 0, y: 0, width: 1_440, height: 900)
    private let panel = CGSize(width: 336, height: 330)
    private let settings = CGRect(x: 360, y: 150, width: 720, height: 620)

    func testPanelSitsToTheRightOfSystemSettingsWhenThereIsRoom() {
        let origin = PermissionPanelPlacement.origin(
            panelSize: panel,
            settingsFrame: settings,
            visibleFrame: screen
        )
        XCTAssertEqual(origin.x, settings.maxX + 12)
        XCTAssertEqual(origin.y, settings.maxY - panel.height)
    }

    func testPanelFlipsToTheLeftWhenRightEdgeIsCrowded() {
        let edgeSettings = CGRect(x: 620, y: 150, width: 720, height: 620)
        let origin = PermissionPanelPlacement.origin(
            panelSize: panel,
            settingsFrame: edgeSettings,
            visibleFrame: screen
        )
        XCTAssertEqual(origin.x, edgeSettings.minX - panel.width - 12)
        XCTAssertEqual(origin.y, edgeSettings.maxY - panel.height)
    }

    func testPanelClampsBelowMenuBarAndAboveDock() {
        let highSettings = CGRect(x: 300, y: 380, width: 720, height: 520)
        let origin = PermissionPanelPlacement.origin(
            panelSize: panel,
            settingsFrame: highSettings,
            visibleFrame: screen
        )
        XCTAssertEqual(origin.y, screen.maxY - panel.height - 12)
    }

    func testPanelFallsBackToTopRightBeforeSettingsOpens() {
        let origin = PermissionPanelPlacement.origin(
            panelSize: panel,
            settingsFrame: nil,
            visibleFrame: screen
        )
        XCTAssertEqual(origin.x, screen.maxX - panel.width - 12)
        XCTAssertEqual(origin.y, screen.maxY - panel.height - 12)
    }

    func testQuartzWindowBoundsFlipIntoCocoaCoordinates() {
        let quartz = CGRect(x: 120, y: 80, width: 720, height: 620)
        let cocoa = PermissionPanelPlacement.cocoaRect(
            fromQuartz: quartz,
            primaryScreenHeight: 1_000
        )
        XCTAssertEqual(cocoa, CGRect(x: 120, y: 300, width: 720, height: 620))
    }
}