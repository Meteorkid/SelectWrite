import AppKit
import SwiftUI
import os.log

@MainActor
final class TranslationPanelController {
    private let log = Logger(subsystem: "com.meteor.SelectionTranslator", category: "panel")
    private var panel: TranslationPanel?
    private var model: TranslationViewModel?
    private var dismissMonitors: [Any] = []

    /// AppState owns the settings store; the panel is created outside SwiftUI,
    /// so it asks for the current appearance each time a panel is shown.
    var appearanceProvider: () -> AppAppearance = { .native }

    func show(
        capture: CaptureResult,
        settings: AppSettings,
        apiKeyProvider: @escaping @Sendable () -> String,
        accountID: UUID,
        onOpenLibrary: @escaping () -> Void
    ) {
        hide()

        let viewModel = TranslationViewModel()
        let appearance = appearanceProvider()
        let view = TranslationPanelView(
            model: viewModel,
            onClose: { [weak self] in
                self?.hide()
            },
            onOpenLibrary: onOpenLibrary
        )
        .stAppearance(appearance)
        let panel = makePanel(rootView: view, width: 480, height: 420)
        panel.onCancel = { [weak self] in self?.hide() }
        self.panel = panel
        self.model = viewModel

        position(panel, anchor: capture.selectionBounds)
        panel.orderFrontRegardless()
        installDismissMonitors(for: panel)
        log.info("translation panel shown")
        viewModel.start(
            capture: capture,
            settings: settings,
            apiKeyProvider: apiKeyProvider,
            accountID: accountID
        )
    }

    func showError(
        _ message: String,
        actionTitle: String? = nil,
        onAction: (() -> Void)? = nil
    ) {
        log.info("showError: \(message, privacy: .public)")
        hide()

        let view = ErrorPanelView(
            message: message,
            actionTitle: actionTitle,
            onAction: onAction,
            onClose: { [weak self] in
                self?.hide()
            },
            height: actionTitle == nil ? 190 : 240
        )
        .stAppearance(appearanceProvider())
        let panel = makePanel(rootView: view, width: 480, height: actionTitle == nil ? 190 : 240)
        panel.onCancel = { [weak self] in self?.hide() }
        self.panel = panel

        position(panel)
        panel.orderFrontRegardless()
        installDismissMonitors(for: panel)
    }

    func showPermissionHelp(
        onOpenSettings: @escaping () -> Void,
        onUseClipboard: @escaping () -> Void,
        onClose: @escaping () -> Void
    ) {
        hide()

        let view = PermissionPanelView(
            onOpenSettings: onOpenSettings,
            onUseClipboard: onUseClipboard,
            onClose: onClose
        )
        .stAppearance(appearanceProvider())
        let panel = makePanel(rootView: view, width: 480, height: 250)
        panel.onCancel = { [weak self] in self?.hide() }
        self.panel = panel

        position(panel)
        panel.orderFrontRegardless()
        installDismissMonitors(for: panel)
    }

    func hide() {
        removeDismissMonitors()
        model?.cancel()
        model = nil
        // `orderOut` alone leaves the borderless panel alive in AppKit's
        // window list; close it so repeated translations do not accumulate
        // hidden NSHostingView trees.
        panel?.orderOut(nil)
        panel?.close()
        panel = nil
    }

    private func makePanel<Content: View>(
        rootView: Content,
        width: CGFloat,
        height: CGFloat
    ) -> TranslationPanel {
        let panel = TranslationPanel(
            contentRect: NSRect(x: 0, y: 0, width: width, height: height),
            styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isReleasedWhenClosed = false
        panel.isMovableByWindowBackground = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        let hosting = NSHostingView(rootView: rootView)
        hosting.wantsLayer = true
        hosting.layer?.cornerRadius = STTheme.panelRadius
        hosting.layer?.masksToBounds = true
        panel.contentView = hosting
        return panel
    }

    private func position(_ panel: NSPanel, anchor: CGRect? = nil) {
        let mouse = NSEvent.mouseLocation
        let reference = anchor.map { CGPoint(x: $0.midX, y: $0.midY) } ?? mouse
        let screen = NSScreen.screens.first {
            NSMouseInRect(reference, $0.frame, false)
        } ?? NSScreen.main
        guard let visible = screen?.visibleFrame else { return }

        let origin = PanelPlacement.origin(
            for: panel.frame.size,
            anchor: anchor,
            fallback: mouse,
            visibleFrame: visible
        )
        panel.setFrameOrigin(origin)
    }

    /// The panel behaves like a popover: Escape or a click outside dismisses
    /// it. A local monitor covers clicks inside this app; the global monitor
    /// covers clicks in other apps, which is the common case for a
    /// non-activating floating panel.
    private func installDismissMonitors(for panel: NSPanel) {
        removeDismissMonitors()

        let global = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]
        ) { [weak self] _ in
            Task { @MainActor in self?.hide() }
        }
        let local = NSEvent.addLocalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]
        ) { [weak self, weak panel] event in
            guard let self, let panel, panel.isVisible else { return event }
            if event.window !== panel {
                Task { @MainActor in self.hide() }
            }
            return event
        }
        dismissMonitors = [global, local].compactMap { $0 }
    }

    private func removeDismissMonitors() {
        for monitor in dismissMonitors {
            NSEvent.removeMonitor(monitor)
        }
        dismissMonitors.removeAll()
    }
}
