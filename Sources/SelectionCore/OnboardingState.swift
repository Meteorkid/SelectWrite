import Foundation

/// One-time first-run guide. This is deliberately separate from `AppSettings`
/// so existing installs can be marked as already-onboarded during migration.
enum OnboardingState {
    static let completedKey = "SelectionTranslator.onboardingCompleted.v1"

    private static let startedKey = "SelectionTranslator.onboardingInProgress.v1"

    // System Settings may ask for a relaunch after granting capture access.
    // A saved model during setup does not imply the guide was completed.
    static func beginIfNeeded(defaults: UserDefaults = .standard) {
        if shouldShow(defaults: defaults) { defaults.set(true, forKey: startedKey) }
    }

    static func migrateExistingSettings(defaults: UserDefaults = .standard) {
        if !defaults.bool(forKey: startedKey) && shouldShow(defaults: defaults) {
            markCompleted(defaults: defaults)
        }
    }

    static func shouldShow(defaults: UserDefaults = .standard) -> Bool {
        !defaults.bool(forKey: completedKey)
    }

    static func markCompleted(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: startedKey)
        defaults.set(true, forKey: completedKey)
        defaults.synchronize()
    }

    static func reset(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: startedKey)
        defaults.removeObject(forKey: completedKey)
        defaults.synchronize()
    }
}
