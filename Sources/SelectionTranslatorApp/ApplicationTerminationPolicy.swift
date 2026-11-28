import Foundation

/// Keeps the rules for accepting an AppKit termination request in one testable
/// place. Sparkle, the menu and system logout all go through this policy.
enum ApplicationTerminationPolicy {
    /// AppKit can request termination while SwiftUI is still building the
    /// MenuBarExtra scene, and its automatic-termination machinery keeps
    /// probing a menu-bar app that has no regular window. The app delegate sets
    /// `hasFinishedLaunching` after `applicationDidFinishLaunching`; automatic
    /// termination is rejected separately unless a visible update window or an
    /// explicit user request makes the quit intentional.
    static func shouldTerminate(
        hasFinishedLaunching: Bool,
        isTestHost: Bool,
        isExplicitRequest: Bool,
        hasVisibleWindow: Bool
    ) -> Bool {
        // XCTest can send a quit AppleEvent while async tests are still running.
        if isTestHost {
            return false
        }
        guard hasFinishedLaunching else { return false }
        return isExplicitRequest || hasVisibleWindow
    }
}
