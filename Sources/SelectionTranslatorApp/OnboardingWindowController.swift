import AppKit
import SwiftUI
import os.log

@MainActor
final class OnboardingWindowController: NSObject, NSWindowDelegate {
    private let log = Logger(subsystem: "com.meteor.SelectionTranslator", category: "onboarding")
    private var window: NSWindow?
    private var onComplete: (() -> Void)?

    func show(
        store: SettingsStore,
        onOpenPrivacy: @escaping () -> Void,
        onComplete: @escaping () -> Void
    ) {
        self.onComplete = onComplete

        if window == nil {
            let view = OnboardingView(
                store: store,
                onComplete: { [weak self] in self?.window?.close() },
                onOpenPrivacy: onOpenPrivacy
            )
            let hosting = NSHostingView(rootView: view)
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 676, height: 622),
                styleMask: [.titled, .closable],
                backing: .buffered,
                defer: false
            )
            window.title = "欢迎使用 \(AppVersion.product)"
            window.isReleasedWhenClosed = false
            window.contentView = hosting
            window.delegate = self
            window.center()
            self.window = window
            log.info("onboarding window created")
        }

        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        window?.orderFrontRegardless()
    }

    func windowWillClose(_ notification: Notification) {
        guard let closing = notification.object as? NSWindow, closing === window else { return }
        let callback = onComplete
        window = nil
        onComplete = nil
        PermissionAssistant.shared.dismiss()
        callback?()
    }
}
