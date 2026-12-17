import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    /// AppKit sends at least one quit request while SwiftUI is still building
    /// the MenuBarExtra scene. Ignore termination until launch has completed;
    /// later menu, logout and Sparkle termination requests must proceed.
    private var hasFinishedLaunching = false
    private var explicitTerminationRequested = false

    /// Called by the menu's explicit Quit item and by the app-termination
    /// command replacement. AppKit's automatic termination must not be
    /// confused with a real user quit.
    func requestTermination() {
        explicitTerminationRequested = true
    }

    func applicationWillFinishLaunching(_ notification: Notification) {
        // Keep the app visible in the Dock and app switcher. The menu-bar
        // extra remains available, but a regular activation policy also gives
        // the user a stable way to bring the app back after closing windows.
        NSApp.setActivationPolicy(.regular)
        ProcessInfo.processInfo.disableAutomaticTermination("Menu bar translator must stay running")
    }

    func applicationShouldHandleReopen(
        _ sender: NSApplication,
        hasVisibleWindows flag: Bool
    ) -> Bool {
        // A regular app with only a MenuBarExtra scene has no main window to
        // restore. Clicking the Dock icon should still produce a usable
        // window instead of silently doing nothing.
        if !flag {
            AppState.shared?.openSettings()
        }
        NSApp.activate(ignoringOtherApps: true)
        return true
    }

    func applicationDidFinishLaunching(_ notification: Notification) {

        // Fresh installs see the setup guide before Sparkle's first
        // automatic check; existing installs start the updater immediately.
        let environment = ProcessInfo.processInfo.environment
        let showingOnboarding = environment["ST_SKIP_ONBOARDING"] == "1"
            ? false
            : (AppState.shared?.presentOnboardingIfNeeded() ?? false)
        if !showingOnboarding {
            AppState.shared?.startUpdater()
        }

        // Start the official-build 7-day trial clock on first launch and
        // silently refresh an existing activation at most once a day.
        // This never blocks features or touches local data.
        if environment["XCTestConfigurationFilePath"] == nil {
            Task { @MainActor in
                SoftwareLicenseStore.shared.load()
            }
        }

        if environment["ST_OPEN_SETTINGS"] == "1" {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                AppState.shared?.openSettings()
            }
        }

        hasFinishedLaunching = true
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        let caller = ExternalURLCallerVerifier.currentIdentity()
        Task { @MainActor in
            AppState.shared?.handle(urls, caller: caller)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        OCRService.cancelActiveCaptures()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        // XCTest can send a quit AppleEvent while async tests are still
        // running; keep the test host alive. During scene setup AppKit may
        // request termination before the menu bar item exists; the delegate
        // flag is false until `applicationDidFinishLaunching` completes. Once
        // the app is actually running, let menu, system logout and Sparkle
        // installation quit normally.
        let isTestHost = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        let currentAppleEvent = NSAppleEventManager.shared().currentAppleEvent
        let isExplicitRequest = explicitTerminationRequested || currentAppleEvent != nil
        // Ignore the 34×33 NSStatusBarWindow: it is always visible even though
        // the app has no regular window, and would otherwise make AppKit's
        // automatic termination look intentional. Sparkle's update alert is
        // ~570×402; settings and other user windows are larger than this floor.
        let hasVisibleWindow = NSApp.windows.contains {
            $0.isVisible && $0.frame.width >= 200 && $0.frame.height >= 100
        }
        if ApplicationTerminationPolicy.shouldTerminate(
            hasFinishedLaunching: hasFinishedLaunching,
            isTestHost: isTestHost,
            isExplicitRequest: isExplicitRequest,
            hasVisibleWindow: hasVisibleWindow
        ) {
            return .terminateNow
        }
        return .terminateCancel
    }
}
