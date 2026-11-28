import XCTest
@testable import SelectionTranslator

final class ApplicationTerminationTests: XCTestCase {
    func testQuitIsCancelledBeforeLaunchFinishes() {
        XCTAssertFalse(
            ApplicationTerminationPolicy.shouldTerminate(
                hasFinishedLaunching: false,
                isTestHost: false,
                isExplicitRequest: true,
                hasVisibleWindow: true
            )
        )
    }

    func testAutomaticTerminationIsCancelledAfterLaunch() {
        // A menu-bar app has no regular window; AppKit's automatic termination
        // probes must not close it just because the scene is not built yet.
        XCTAssertFalse(
            ApplicationTerminationPolicy.shouldTerminate(
                hasFinishedLaunching: true,
                isTestHost: false,
                isExplicitRequest: false,
                hasVisibleWindow: false
            )
        )
    }

    func testVisibleUpdateWindowAllowsTermination() {
        XCTAssertTrue(
            ApplicationTerminationPolicy.shouldTerminate(
                hasFinishedLaunching: true,
                isTestHost: false,
                isExplicitRequest: false,
                hasVisibleWindow: true
            )
        )
    }

    func testExplicitQuitAllowsTerminationWithoutWindow() {
        XCTAssertTrue(
            ApplicationTerminationPolicy.shouldTerminate(
                hasFinishedLaunching: true,
                isTestHost: false,
                isExplicitRequest: true,
                hasVisibleWindow: false
            )
        )
    }

    func testFinishedLaunchStillBlocksTestHost() {
        XCTAssertFalse(
            ApplicationTerminationPolicy.shouldTerminate(
                hasFinishedLaunching: true,
                isTestHost: true,
                isExplicitRequest: true,
                hasVisibleWindow: true
            )
        )
    }
}
