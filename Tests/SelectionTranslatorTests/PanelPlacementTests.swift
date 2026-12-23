import XCTest
@testable import SelectionTranslator

final class PanelPlacementTests: XCTestCase {
    private let screen = CGRect(x: 0, y: 0, width: 1_440, height: 900)
    private let panel = CGSize(width: 480, height: 420)

    func testPanelSitsBelowSelectionWhenThereIsRoom() {
        let anchor = CGRect(x: 100, y: 600, width: 200, height: 20)
        let origin = PanelPlacement.origin(
            for: panel,
            anchor: anchor,
            fallback: .zero,
            visibleFrame: screen
        )
        XCTAssertEqual(origin.x, 100)
        XCTAssertEqual(origin.y, 600 - 420 - 12)
    }

    func testPanelFlipsAboveSelectionNearBottom() {
        let anchor = CGRect(x: 100, y: 100, width: 200, height: 20)
        let origin = PanelPlacement.origin(
            for: panel,
            anchor: anchor,
            fallback: .zero,
            visibleFrame: screen
        )
        XCTAssertEqual(origin.x, 100)
        XCTAssertEqual(origin.y, 132)
    }

    func testPanelClampsToRightEdge() {
        let anchor = CGRect(x: 1_300, y: 600, width: 100, height: 20)
        let origin = PanelPlacement.origin(
            for: panel,
            anchor: anchor,
            fallback: .zero,
            visibleFrame: screen
        )
        XCTAssertEqual(origin.x, 1_440 - 480 - 8)
    }

    func testPanelFallsBackToMousePosition() {
        let origin = PanelPlacement.origin(
            for: panel,
            anchor: nil,
            fallback: CGPoint(x: 100, y: 200),
            visibleFrame: screen
        )
        XCTAssertEqual(origin.x, 116)
        XCTAssertEqual(origin.y, 8)
    }

    func testPanelKeepsVisibleWhenDisplayIsSmallerThanPanel() {
        let origin = PanelPlacement.origin(
            for: panel,
            anchor: CGRect(x: 10, y: 10, width: 20, height: 20),
            fallback: .zero,
            visibleFrame: CGRect(x: 0, y: 0, width: 400, height: 300)
        )
        XCTAssertEqual(origin, .zero)
    }

    func testAccessibilityRectIsFlippedToCocoaCoordinates() {
        let rect = SelectionHitTest.cocoaRect(
            fromAccessibility: CGRect(x: 100, y: 50, width: 200, height: 20),
            primaryScreenHeight: 1_000
        )
        XCTAssertEqual(rect, CGRect(x: 100, y: 930, width: 200, height: 20))
    }

    func testIconCentresBelowSelection() {
        let size = CGSize(width: 46, height: 46)
        let anchor = CGRect(x: 200, y: 500, width: 120, height: 20)
        let origin = PanelPlacement.iconOrigin(
            for: size,
            anchor: anchor,
            fallback: .zero,
            visibleFrame: screen
        )
        XCTAssertEqual(origin.x, 200 + 60 - 23)
        XCTAssertEqual(origin.y, 500 - 46 - 10)
    }

    func testIconFlipsAboveSelectionNearBottom() {
        let size = CGSize(width: 46, height: 46)
        let anchor = CGRect(x: 200, y: 20, width: 120, height: 20)
        let origin = PanelPlacement.iconOrigin(
            for: size,
            anchor: anchor,
            fallback: .zero,
            visibleFrame: screen
        )
        XCTAssertEqual(origin.y, 40 + 10)
    }

    func testIconPicksRoomierSideForTallSelection() {
        let size = CGSize(width: 46, height: 46)
        let anchor = CGRect(x: 200, y: 40, width: 120, height: 810)
        let origin = PanelPlacement.iconOrigin(
            for: size,
            anchor: anchor,
            fallback: .zero,
            visibleFrame: screen
        )
        // More room above the selection (850 -> 900) than below it (0 -> 40).
        XCTAssertEqual(origin.y, 900 - 46 - 6)
    }

    func testIconFallsBackNearPointerAndClampsToScreen() {
        let size = CGSize(width: 46, height: 46)
        let origin = PanelPlacement.iconOrigin(
            for: size,
            anchor: nil,
            fallback: CGPoint(x: 1_430, y: 20),
            visibleFrame: screen
        )
        XCTAssertEqual(origin.x, 1_440 - 46 - 6)
        XCTAssertEqual(origin.y, 6)
    }
}
