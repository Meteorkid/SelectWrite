import Foundation

/// Keeps the rules for accepting an AppKit termination request in one testable
/// place. Sparkle, the menu and system logout all go through this policy.
enum ApplicationTerminationPolicy {
    /// AppKit can request termination while SwiftUI is still building the
    /// MenuBarExtra scene. The app delegate sets this flag only after
    /// `applicationDidFinishLaunching` has completed, so a fixed startup timer
    /// no longer cancels a Sparkle quit that arrives just after launch.
    static func shouldTerminate(
        hasFinishedLaunching: Bool,
        isTestHost: Bool
    ) -> Bool {
        // XCTest can send a quit AppleEvent while async tests are still running.
        if isTestHost {
            return false
        }
        return hasFinishedLaunching
    }
}
