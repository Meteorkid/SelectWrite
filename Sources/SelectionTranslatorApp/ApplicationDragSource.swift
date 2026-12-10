import AppKit
import SwiftUI

enum ApplicationBundleLink {
    static var current: URL? {
        applicationURL(at: Bundle.main.bundleURL)
    }

    static func applicationURL(at url: URL) -> URL? {
        guard url.isFileURL, url.pathExtension.lowercased() == "app",
              (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true,
              Bundle(url: url)?.infoDictionary?["CFBundlePackageType"] as? String == "APPL"
        else { return nil }
        return url
    }

    @MainActor static func reveal() {
        guard let url = current else { return }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    // Give the destination the existing bundle's file URL. No file promise or temporary copy.
    static func draggingItem(for url: URL) -> NSDraggingItem? {
        guard let app = applicationURL(at: url) else { return nil }
        return NSDraggingItem(pasteboardWriter: app as NSURL)
    }

    static func operations(for context: NSDraggingContext) -> NSDragOperation {
        context == .outsideApplication ? [.copy, .link, .generic] : []
    }
}

struct ApplicationDragSource: View {
    var body: some View {
        let url = ApplicationBundleLink.current
        let tint = url == nil ? Color.secondary : .accentColor
        let outline = RoundedRectangle(cornerRadius: 10, style: .continuous)

        HStack(spacing: 10) {
            STBrandMark(size: 42)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: url?.lastPathComponent ?? "未找到应用程序")
                    .font(.system(size: 13, weight: .semibold))
                    .truncationMode(.middle)
                Text(url == nil ? "请从 .app 启动后再试" : "按住拖到权限列表")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            .lineLimit(1)
            Spacer(minLength: 0)
            Image(systemName: url == nil ? "exclamationmark.circle" : "hand.draw")
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(tint)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity)
        .frame(height: 64)
        .background(tint.opacity(0.07), in: outline)
        .overlay(outline.strokeBorder(tint.opacity(0.45), style: StrokeStyle(lineWidth: 1, dash: [5, 3])))
        .overlay {
            if let url {
                DragSurface(url: url)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("ApplicationDragSource")
    }
}

private struct DragSurface: NSViewRepresentable {
    let url: URL

    func makeNSView(context: Context) -> DragView { DragView() }

    func updateNSView(_ view: DragView, context: Context) {
        view.url = url
        view.toolTip = "按住此处，拖到「系统设置」的权限列表中，再打开应用旁的开关。\n\(url.path)"
    }

    final class DragView: NSView, NSDraggingSource {
        var url: URL?
        private var start: NSPoint?

        // Keep System Settings in front when the drag starts in an inactive window.
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func shouldDelayWindowOrdering(for event: NSEvent) -> Bool { true }
        override var mouseDownCanMoveWindow: Bool { false }

        override func resetCursorRects() {
            addCursorRect(bounds, cursor: .openHand)
        }

        override func mouseDown(with event: NSEvent) {
            NSApp.preventWindowOrdering()
            start = event.locationInWindow
        }

        override func mouseUp(with event: NSEvent) {
            start = nil
        }

        override func mouseDragged(with event: NSEvent) {
            let point = event.locationInWindow
            guard let origin = start, hypot(point.x - origin.x, point.y - origin.y) >= 3 else { return }
            start = nil
            guard let url, let item = ApplicationBundleLink.draggingItem(for: url) else { return }
            let cursor = convert(point, from: nil)
            let frame = NSRect(x: cursor.x - 22, y: cursor.y - 22, width: 44, height: 44)
            item.setDraggingFrame(frame, contents: NSWorkspace.shared.icon(forFile: url.path))
            beginDraggingSession(with: [item], event: event, source: self)
        }

        func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
            ApplicationBundleLink.operations(for: context)
        }
    }
}
