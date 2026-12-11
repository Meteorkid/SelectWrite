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

    @MainActor
    func testPermissionRefreshHandlesGrantAndRevocationIndependently() {
        var grants: Set<SetupPermission> = [.screenRecording]
        var monitorUpdates = 0
        let assistant = PermissionAssistant(readPermissions: { grants }, applyChanges: { monitorUpdates += 1 })
        XCTAssertEqual(assistant.allowed, [.screenRecording])

        grants.insert(.accessibility)
        assistant.refresh()
        XCTAssertEqual(assistant.allowed, [.accessibility, .screenRecording])
        grants.remove(.screenRecording)
        assistant.refresh()
        assistant.refresh()
        XCTAssertEqual(assistant.allowed, [.accessibility])
        XCTAssertEqual(monitorUpdates, 1)

        grants.remove(.accessibility)
        assistant.refresh()
        XCTAssertTrue(assistant.allowed.isEmpty)
        XCTAssertEqual(monitorUpdates, 2)
    }

    @MainActor
    func testRecheckPicksUpDelayedGrantWithoutAnotherActivation() async {
        var grants: Set<SetupPermission> = []
        let updated = expectation(description: "异步授权后更新监听器")
        let assistant = PermissionAssistant(readPermissions: { grants }, applyChanges: {
            if grants.contains(.accessibility) { updated.fulfill() }
        })

        assistant.recheck()
        XCTAssertTrue(assistant.allowed.isEmpty)
        grants = [.accessibility, .screenRecording]
        await fulfillment(of: [updated], timeout: 3)
        XCTAssertEqual(assistant.allowed, grants)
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
