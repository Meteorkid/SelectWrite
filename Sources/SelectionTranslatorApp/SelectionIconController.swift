import AppKit
import SwiftUI

final class SelectionIconPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

private struct SelectionIconView: View {
    var onActivate: () -> Void
    var onHoverChange: (Bool) -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: onActivate) {
            STBrandMark(size: 32)
                .padding(4)
                .background(
                    Circle()
                        .fill(.regularMaterial)
                        .shadow(color: .black.opacity(0.24), radius: 5, y: 2)
                )
                .overlay(
                    Circle()
                        .stroke(Color.primary.opacity(hovering ? 0.22 : 0.12), lineWidth: 1)
                )
                .scaleEffect(hovering ? 1.06 : 1)
                .animation(.spring(response: 0.22, dampingFraction: 0.78), value: hovering)
        }
        .buttonStyle(.plain)
        .padding(3)
        .contentShape(Circle())
        .onHover { inside in
            hovering = inside
            onHoverChange(inside)
        }
        .help("翻译选中的文字")
        .accessibilityLabel("翻译选中的文字")
    }
}

private struct SelectionActionBar: View {
    let actions: [WritingAction]
    let group: WritingGroup?
    let availableWidth: CGFloat
    let onNavigate: (WritingGroup?) -> Void
    let onTranslate: () -> Void
    let onWriting: (WritingAction) -> Void

    private func members(of group: WritingGroup) -> [WritingAction] {
        actions.filter { $0.id != WritingAction.codex.id && $0.group == group }
    }

    private var separator: some View {
        Color(nsColor: .separatorColor).frame(width: 1, height: 16)
    }

    var body: some View {
        ActionRows(maxWidth: availableWidth - 28) {
            if let group {
                Button { onNavigate(nil) } label: {
                    Label("返回", systemImage: "chevron.left")
                }
                separator
                ForEach(members(of: group)) { action in
                    Button { onWriting(action) } label: {
                        Text(verbatim: action.title)
                    }
                }
            } else {
                Button(action: onTranslate) { Label("翻译", systemImage: "character.bubble") }
                separator
                if actions.contains(where: { $0.id == WritingAction.codex.id }) {
                    Button { onWriting(.codex) } label: {
                        Label("Codex 任务", systemImage: "sparkle")
                            .foregroundStyle(Color.accentColor)
                    }
                    separator
                }
                ForEach(WritingGroup.allCases, id: \.rawValue) { item in
                    if !members(of: item).isEmpty {
                        Button(item.rawValue) { onNavigate(item) }
                    }
                }
            }
        }
        .font(.system(size: 12, weight: .medium))
        .buttonStyle(.borderless)
        .padding(.horizontal, 11)
        .padding(.vertical, 4)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(.primary.opacity(0.12)))
        .padding(3)
        .fixedSize()
    }
}

/// Measure each button at its natural width so a long submenu can wrap
/// without shrinking its labels or leaving buttons outside the panel.
private struct ActionRows: Layout {
    let maxWidth: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        layout(subviews, origin: nil)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        _ = layout(subviews, origin: bounds.origin)
    }

    private func layout(_ subviews: Subviews, origin: CGPoint?) -> CGSize {
        var x: CGFloat = 0
        var y: CGFloat = 0
        var width: CGFloat = 0
        let rowHeight: CGFloat = 28
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0, x + size.width > maxWidth {
                x = 0
                y += rowHeight
            }
            if let origin {
                view.place(at: CGPoint(x: origin.x + x, y: origin.y + y + rowHeight / 2),
                           anchor: .leading, proposal: ProposedViewSize(size))
            }
            width = max(width, x + size.width)
            x += size.width + 8
        }
        return CGSize(width: width, height: y + rowHeight)
    }
}

@MainActor
final class SelectionIconController {
    private var panel: SelectionIconPanel?
    private var capture: CaptureResult?
    private var onActivate: ((CaptureResult) -> Void)?
    private var hideTask: Task<Void, Never>?
    private var hoverTask: Task<Void, Never>?

    var isVisible: Bool { panel != nil }

    func contains(_ point: NSPoint) -> Bool {
        panel?.frame.contains(point) == true
    }

    func show(
        capture: CaptureResult,
        near point: NSPoint,
        anchor: CGRect? = nil,
        hoverToTranslate: Bool,
        actions: [WritingAction] = [],
        onWriting: @escaping (WritingAction) -> Void = { _ in },
        onActivate: @escaping (CaptureResult) -> Void
    ) {
        hide()

        self.capture = capture
        self.onActivate = onActivate

        let view = SelectionIconView(
            onActivate: { [weak self] in self?.activate() },
            onHoverChange: { [weak self] hovering in
                if hovering {
                    self?.scheduleHover(enabled: hoverToTranslate)
                } else {
                    self?.hoverTask?.cancel()
                    self?.hoverTask = nil
                }
            }
        )
        let panel = SelectionIconPanel(
            contentRect: NSRect(x: 0, y: 0, width: 46, height: 46),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isReleasedWhenClosed = false
        self.panel = panel
        if actions.isEmpty {
            panel.contentView = FirstMouseHostingView(rootView: view)
            position(panel, near: point, anchor: anchor)
            scheduleHide(after: 4_500_000_000)
        } else {
            panel.hasShadow = true
            showActions(actions, group: nil, near: point, anchor: anchor, onWriting: onWriting)
        }
        panel.orderFrontRegardless()
    }

    private func showActions(
        _ actions: [WritingAction],
        group: WritingGroup?,
        near point: NSPoint,
        anchor: CGRect?,
        onWriting: @escaping (WritingAction) -> Void
    ) {
        guard let panel else { return }
        let screen = NSScreen.screens.first { $0.frame.contains(point) } ?? NSScreen.main
        let bar = SelectionActionBar(
            actions: actions,
            group: group,
            availableWidth: (screen?.visibleFrame.width ?? 760) - 8,
            onNavigate: { [weak self] destination in
                self?.showActions(actions, group: destination, near: point, anchor: anchor, onWriting: onWriting)
            },
            onTranslate: { [weak self] in self?.activate() },
            onWriting: { [weak self] action in
                self?.hide()
                onWriting(action)
            }
        )
        let host = FirstMouseHostingView(rootView: bar)
        panel.contentView = host
        panel.setContentSize(host.fittingSize)
        position(panel, near: point, anchor: anchor)
        scheduleHide(after: 15_000_000_000)
    }

    private func scheduleHide(after delay: UInt64) {
        hideTask?.cancel()
        hideTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: delay)
            guard !Task.isCancelled else { return }
            self?.hide()
        }
    }

    /// A floating icon should not survive a click elsewhere. Local mouse
    /// events inside the icon panel are left alone so the button still works.
    func hideIfClickOutside(_ event: NSEvent) {
        guard let panel, event.window === panel else {
            hide()
            return
        }
    }

    func hide() {
        hideTask?.cancel()
        hideTask = nil
        hoverTask?.cancel()
        hoverTask = nil
        panel?.orderOut(nil)
        panel?.close()
        panel = nil
        capture = nil
        onActivate = nil
    }

    private func scheduleHover(enabled: Bool) {
        guard enabled else { return }
        hoverTask?.cancel()
        hoverTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 550_000_000)
            guard !Task.isCancelled else { return }
            self?.activate()
        }
    }

    private func activate() {
        guard let capture, let onActivate else { return }
        hide()
        onActivate(capture)
    }

    private func position(_ panel: NSPanel, near point: NSPoint, anchor: CGRect?) {
        let screen = NSScreen.screens.first { NSMouseInRect(point, $0.frame, false) } ?? NSScreen.main
        guard let visible = screen?.visibleFrame else { return }
        let origin = PanelPlacement.iconOrigin(
            for: panel.frame.size,
            anchor: anchor,
            fallback: point,
            visibleFrame: visible
        )
        panel.setFrameOrigin(origin)
    }
}
