import XCTest
@testable import SelectionTranslator

final class ApplicationTerminationTests: XCTestCase {
    func testQuitIsCancelledBeforeLaunchFinishes() {
        XCTAssertFalse(
            ApplicationTerminationPolicy.shouldTerminate(
                hasFinishedLaunching: false,
                isTestHost: false
            )
        )
    }

    func testQuitIsAllowedAfterLaunchFinishes() {
        XCTAssertTrue(
            ApplicationTerminationPolicy.shouldTerminate(
                hasFinishedLaunching: true,
                isTestHost: false
            )
        )
    }

    func testFinishedLaunchStillBlocksTestHost() {
        XCTAssertFalse(
            ApplicationTerminationPolicy.shouldTerminate(
                hasFinishedLaunching: true,
                isTestHost: true
            )
        )
    }

    func testQuitIsAllowedImmediatelyAfterLaunchFinishes() {
        // There is no separate time gate after the delegate has completed
        // launching; Sparkle must be able to quit a just-finished app.
        XCTAssertTrue(
            ApplicationTerminationPolicy.shouldTerminate(
                hasFinishedLaunching: true,
                isTestHost: false
            )
        )
    }
}
