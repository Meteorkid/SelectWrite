import AppKit
import ApplicationServices
import Carbon.HIToolbox

@MainActor
enum SelectionCaptureService {
    static let blockedBundleIDs: Set<String> = [
        "com.apple.Terminal",
        "com.googlecode.iterm2",
        "com.apple.KeychainAccess",
        "com.apple.Passwords",
        "com.1password.1password",
        "com.agilebits.onepassword7",
        "com.bitwarden.desktop"
    ]

    static func capture(maxContextLength: Int, useClipboardFallback: Bool) async -> CaptureResult? {
        let app = NSWorkspace.shared.frontmostApplication
        AX.prepareAccessibility(for: app)

        if let result = accessibilityCapture(maxContextLength: maxContextLength) {
            return result
        }

        guard useClipboardFallback,
              let app,
              app.processIdentifier != ProcessInfo.processInfo.processIdentifier else {
            return nil
        }
        // The clipboard fallback must honor the same sensitive-app blocklist
        // as the Accessibility path. Otherwise a secure input field that
        // exposes no AX selection could still leak via a simulated copy.
        if let bundleID = app.bundleIdentifier,
           blockedBundleIDs.contains(bundleID) {
            return nil
        }

        let appName = app.localizedName ?? "Unknown"
        let bundleID = app.bundleIdentifier
        let targetPID = app.processIdentifier
        // TIS input-source APIs assert the main queue. Resolve the layout key
        // before entering the detached clipboard fallback.
        let copyKeyCode = KeyboardLayout.keyCode(for: "c")

        return await Task.detached(priority: .userInitiated) {
            guard !IsSecureEventInputEnabled(),
                  let selected = ClipboardFallback.copySelection(
                    targetPID: targetPID,
                    copyKeyCode: copyKeyCode
                  ),
                  !selected.isEmpty else {
                return nil
            }
            return CaptureResult(
                selectedText: selected,
                context: "",
                appName: appName,
                bundleID: bundleID,
                windowTitle: nil,
                source: .clipboard
            )
        }.value
    }

    static func prepareAccessibility(for app: NSRunningApplication?) {
        AX.prepareAccessibility(for: app)
    }

    static func accessibilityCapture(
        maxContextLength: Int,
        near point: CGPoint? = nil
    ) -> CaptureResult? {
        guard !IsSecureEventInputEnabled() else { return nil }

        let app = NSWorkspace.shared.frontmostApplication
        if let app, app.processIdentifier == ProcessInfo.processInfo.processIdentifier {
            // Selecting text inside our own panel/settings must not become a
            // new translation source when a global shortcut fires.
            return nil
        }
        let bundleID = app?.bundleIdentifier
        if let bundleID, blockedBundleIDs.contains(bundleID) {
            return nil
        }

        AX.prepareAccessibility(for: app)

        guard let element = AX.focusedElement(),
              !AX.isSecureTextField(element) else {
            return nil
        }

        if let point,
           let frame = AX.frame(of: element) {
            let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
            let axPoint = SelectionHitTest.accessibilityPoint(
                fromCocoa: point,
                primaryScreenHeight: primaryHeight
            )
            guard SelectionHitTest.isPoint(axPoint, near: frame) else {
                return nil
            }
        }

        guard let selected = AX.selectedText(of: element),
              !selected.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }

        let range = AX.selectedRange(of: element, matching: selected)
        let context = range.map {
            ContextExtractor.context(around: $0, in: element, maxLength: maxContextLength)
        } ?? ""
        let selectionBounds = (range.flatMap {
            AX.bounds(for: $0, in: element)
        } ?? AX.selectedTextMarkerBounds(of: element)).map {
            SelectionHitTest.cocoaRect(
                fromAccessibility: $0,
                primaryScreenHeight: NSScreen.screens.first?.frame.height ?? 0
            )
        }

        return CaptureResult(
            selectedText: selected,
            context: context,
            appName: app?.localizedName ?? "Unknown",
            bundleID: bundleID,
            windowTitle: AX.windowTitle(of: element),
            source: .accessibility,
            selectionBounds: selectionBounds
        )
    }
}
