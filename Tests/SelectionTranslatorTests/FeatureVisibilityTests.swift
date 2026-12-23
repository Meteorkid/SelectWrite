import Foundation
import XCTest
@testable import SelectionTranslator

final class FeatureVisibilityTests: XCTestCase {
    func testLegacySettingsDefaultToAllFeaturesVisible() throws {
        var settings = AppSettings()
        settings.features.showCodingFeatures = false
        let encoded = try JSONEncoder().encode(settings)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        object.removeValue(forKey: "features")
        let legacy = try JSONSerialization.data(withJSONObject: object)

        let decoded = try JSONDecoder().decode(AppSettings.self, from: legacy)
        XCTAssertEqual(decoded.features, FeatureVisibility())
        XCTAssertTrue(decoded.features.showReadingActions)
        XCTAssertTrue(decoded.features.showWritingActions)
        XCTAssertTrue(decoded.features.showCodingFeatures)
    }

    func testFeatureVisibilityRoundTripAndPartialDefaults() throws {
        var features = FeatureVisibility()
        features.showReadingActions = false
        features.showCodingFeatures = false
        let decoded = try JSONDecoder().decode(
            FeatureVisibility.self,
            from: JSONEncoder().encode(features)
        )
        XCTAssertEqual(decoded, features)
        XCTAssertTrue(decoded.showWritingActions)

        let partial = try JSONDecoder().decode(
            FeatureVisibility.self,
            from: Data(#"{"showCodingFeatures":false}"#.utf8)
        )
        XCTAssertTrue(partial.showReadingActions)
        XCTAssertTrue(partial.showWritingActions)
        XCTAssertFalse(partial.showCodingFeatures)
    }

    func testVisibleMenuHidesGroupsWithoutDroppingCustomActions() throws {
        var options = WritingOptions()
        options.menuEnabled = true
        let custom = WritingAction(title: "精简", instruction: "保留原意，删掉套话")
        options.actions = [custom]

        XCTAssertEqual(options.visibleMenu(for: FeatureVisibility()), WritingAction.builtIns + [custom])

        var features = FeatureVisibility()
        features.showReadingActions = false
        XCTAssertEqual(
            options.visibleMenu(for: features).map(\.group),
            [.coding, .writing, .writing, .coding, .coding, .coding, .custom]
        )

        features.showWritingActions = false
        XCTAssertEqual(
            options.visibleMenu(for: features).map(\.group),
            [.coding, .coding, .coding, .coding, .custom]
        )

        features.showCodingFeatures = false
        XCTAssertEqual(options.visibleMenu(for: features), [custom])
        XCTAssertFalse(options.visibleMenu(for: features).contains(.codex))
        XCTAssertTrue(FeatureVisibility().allows(.custom))
    }

    func testCodingToggleCoversCodexAndProgrammingActions() {
        var features = FeatureVisibility()
        features.showCodingFeatures = false
        XCTAssertFalse(features.allows(.coding))
        XCTAssertTrue(features.allows(.reading))
        XCTAssertTrue(features.allows(.writing))
        XCTAssertFalse(WritingAction.builtIns.contains { $0.group == .coding && features.allows($0.group) })
        XCTAssertTrue(WritingAction.builtIns.filter { $0.group == .reading || $0.group == .writing }
            .allSatisfy { features.allows($0.group) })
    }
}