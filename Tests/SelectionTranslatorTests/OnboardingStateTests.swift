import Foundation
import XCTest
@testable import SelectionTranslator

final class OnboardingStateTests: XCTestCase {
    private var defaults: UserDefaults!
    private var suiteName: String!

    override func setUp() {
        super.setUp()
        suiteName = "SelectionTranslatorTests.Onboarding.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        defaults.removePersistentDomain(forName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        suiteName = nil
        super.tearDown()
    }

    func testFirstRunShowsOnboarding() {
        XCTAssertTrue(OnboardingState.shouldShow(defaults: defaults))
    }

    func testCompletedStateSuppressesOnboarding() {
        OnboardingState.markCompleted(defaults: defaults)
        XCTAssertFalse(OnboardingState.shouldShow(defaults: defaults))
        XCTAssertTrue(defaults.bool(forKey: OnboardingState.completedKey))
    }

    func testResetAllowsOnboardingAgain() {
        OnboardingState.markCompleted(defaults: defaults)
        OnboardingState.reset(defaults: defaults)
        XCTAssertTrue(OnboardingState.shouldShow(defaults: defaults))
    }

    func testRestartWhileConfiguringModelKeepsGuideVisible() {
        OnboardingState.beginIfNeeded(defaults: defaults)
        OnboardingState.migrateExistingSettings(defaults: defaults)
        XCTAssertTrue(OnboardingState.shouldShow(defaults: defaults))
        OnboardingState.markCompleted(defaults: defaults)
        OnboardingState.beginIfNeeded(defaults: defaults)
        XCTAssertFalse(OnboardingState.shouldShow(defaults: defaults))
    }

    func testExistingSetupIsNeverForcedBackIntoGuide() {
        OnboardingState.migrateExistingSettings(defaults: defaults)
        XCTAssertFalse(OnboardingState.shouldShow(defaults: defaults))
    }

    func testCodexShortcutRequiresAccessLocalEndpointAndAllowedTarget() {
        var settings = AppSettings()
        var options = WritingOptions()
        func issue(_ trusted: Bool = true) -> String? {
            SetupCompletion.issue(settings: settings, options: options, trusted: trusted)
        }
        XCTAssertNotNil(issue())
        settings = LocalOllama.configured(settings, model: "qwen2.5:3b")
        XCTAssertNotNil(issue(false))
        XCTAssertNil(issue())
        XCTAssertFalse(options.tabEnabled)
        options.allowedAppID = "com.apple.TextEdit"
        XCTAssertNotNil(issue())
        options.allowedAppID = SetupCompletion.codex
        XCTAssertNil(issue())
        settings.excludedBundleIDs.append(SetupCompletion.codex)
        XCTAssertNotNil(issue())
    }
}
