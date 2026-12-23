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

    static func displayName(for url: URL) -> String {
        if let bundle = Bundle(url: url) {
            let display = bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
            let name = bundle.object(forInfoDictionaryKey: "CFBundleName") as? String
            if let display, !display.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return display
            }
            if let name, !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return name
            }
        }
        return url.deletingPathExtension().lastPathComponent
    }

    /// The real bundle icon matches the icon System Settings shows in its
    /// permission list, making it obvious which app is being dragged.
    static func icon(for url: URL) -> NSImage? {
        guard applicationURL(at: url) != nil else { return nil }
        return NSWorkspace.shared.icon(forFile: url.path)
    }

    // Give the destination the existing bundle's file URL. No file promise or temporary copy.
    static func draggingItem(for url: URL) -> NSDraggingItem? {
        guard let app = applicationURL(at: url) else { return nil }
        return NSDraggingItem(pasteboardWriter: app as NSURL)
    }

    static func operations(for context: NSDraggingContext) -> NSDragOperation {
        context == .outsideApplication ? [.copy, .link, .generic] : []
    }

    /// A compact drag preview with the same app icon and name. The system
    /// default preview is only the raw icon; this makes the destination clear
    /// while the pointer is over the System Settings list.
    static func draggingImage(
        for url: URL,
        scale: CGFloat = NSScreen.main?.backingScaleFactor ?? 2
    ) -> NSImage? {
        guard let app = applicationURL(at: url) else { return nil }
        let logicalSize = NSSize(width: 188, height: 58)
        let pixelsWide = Int(logicalSize.width * scale)
        let pixelsHigh = Int(logicalSize.height * scale)
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: pixelsWide,
            pixelsHigh: pixelsHigh,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ), let context = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
        rep.size = logicalSize

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        context.imageInterpolation = .high

        let card = NSRect(origin: .zero, size: logicalSize).insetBy(dx: 3, dy: 3)
        let path = NSBezierPath(roundedRect: card, xRadius: 12, yRadius: 12)

        let shadow = NSShadow()
        shadow.shadowBlurRadius = 8
        shadow.shadowOffset = NSSize(width: 0, height: -2)
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.22)
        NSGraphicsContext.saveGraphicsState()
        shadow.set()
        NSColor.windowBackgroundColor.withAlphaComponent(0.97).setFill()
        path.fill()
        NSGraphicsContext.restoreGraphicsState()

        NSColor.separatorColor.withAlphaComponent(0.55).setStroke()
        path.lineWidth = 1
        path.stroke()

        let icon = NSWorkspace.shared.icon(forFile: app.path)
        icon.draw(
            in: NSRect(x: 12, y: (logicalSize.height - 36) / 2, width: 36, height: 36),
            from: .zero,
            operation: .sourceOver,
            fraction: 1
        )

        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byTruncatingMiddle
        let name = displayName(for: app) as NSString
        let titleAttributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 13, weight: .semibold),
            .foregroundColor: NSColor.labelColor,
            .paragraphStyle: paragraph,
        ]
        name.draw(
            in: NSRect(x: 58, y: 27, width: 118, height: 18),
            withAttributes: titleAttributes
        )
        let hint = "拖入系统设置列表" as NSString
        let hintAttributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 11, weight: .medium),
            .foregroundColor: NSColor.secondaryLabelColor,
            .paragraphStyle: paragraph,
        ]
        hint.draw(
            in: NSRect(x: 58, y: 12, width: 118, height: 16),
            withAttributes: hintAttributes
        )

        NSGraphicsContext.restoreGraphicsState()

        let image = NSImage(size: logicalSize)
        image.addRepresentation(rep)
        return image
    }
}

struct ApplicationDragSource: View {
    @State private var hovering = false
    @State private var dragging = false

    var body: some View {
        let url = ApplicationBundleLink.current
        let tint = url == nil ? Color.secondary : .accentColor
        let outline = RoundedRectangle(cornerRadius: 12, style: .continuous)
        let active = hovering || dragging

        HStack(spacing: 12) {
            Group {
                if let url, let icon = ApplicationBundleLink.icon(for: url) {
                    Image(nsImage: icon)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                } else {
                    STBrandMark(size: 42)
                }
            }
            .frame(width: 44, height: 44)
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: url.map { ApplicationBundleLink.displayName(for: $0) } ?? "未找到应用程序")
                    .font(.system(size: 13, weight: .semibold))
                    .truncationMode(.middle)
                Text(url == nil ? "请从 .app 启动后再试" : (dragging ? "拖到权限列表后松开" : "按住应用图标，拖进右侧列表"))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            .lineLimit(1)

            Spacer(minLength: 4)

            VStack(spacing: 3) {
                Image(systemName: url == nil ? "exclamationmark.circle" : "hand.draw.fill")
                    .font(.system(size: 17, weight: .semibold))
                Text(url == nil ? "缺少" : "拖动")
                    .font(.system(size: 10, weight: .semibold))
            }
            .foregroundStyle(tint)
            .accessibilityHidden(true)
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity)
        .frame(height: 70)
        .background(
            (active ? tint.opacity(0.14) : tint.opacity(0.07)),
            in: outline
        )
        .overlay(
            outline.strokeBorder(
                tint.opacity(active ? 0.78 : 0.45),
                style: StrokeStyle(lineWidth: active ? 1.5 : 1, dash: dragging ? [] : [5, 3])
            )
        )
        .overlay {
            if let url {
                DragSurface(url: url, onHover: { hovering = $0 }, onDragging: { dragging = $0 })
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .scaleEffect(dragging ? 0.985 : 1)
        .animation(.easeOut(duration: 0.15), value: active)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            url == nil
                ? "未找到应用程序"
                : "\(AppVersion.product) 应用图标，按住拖入系统设置权限列表"
        )
        .accessibilityIdentifier("ApplicationDragSource")
    }
}

/// macOS 27.3+ lists no longer accept a dropped app. Show the same identity
/// card without a drag affordance, pointing at the list's "+" button instead.
struct ApplicationPickerHintCard: View {
    var body: some View {
        let url = ApplicationBundleLink.current
        let tint = url == nil ? Color.secondary : .accentColor
        let outline = RoundedRectangle(cornerRadius: 12, style: .continuous)

        HStack(spacing: 12) {
            Group {
                if let url, let icon = ApplicationBundleLink.icon(for: url) {
                    Image(nsImage: icon)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                } else {
                    STBrandMark(size: 42)
                }
            }
            .frame(width: 44, height: 44)
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: url.map { ApplicationBundleLink.displayName(for: $0) } ?? "未找到应用程序")
                    .font(.system(size: 13, weight: .semibold))
                    .truncationMode(.middle)
                Text(url == nil ? "请从 .app 启动后再试" : "在列表左下角点「＋」后选择它")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            .lineLimit(1)

            Spacer(minLength: 4)

            VStack(spacing: 3) {
                Image(systemName: url == nil ? "exclamationmark.circle" : "plus.circle.fill")
                    .font(.system(size: 18, weight: .semibold))
                Text("选择")
                    .font(.system(size: 10, weight: .semibold))
            }
            .foregroundStyle(tint)
            .accessibilityHidden(true)
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity)
        .frame(height: 70)
        .background(tint.opacity(0.07), in: outline)
        .overlay(outline.strokeBorder(tint.opacity(0.4), lineWidth: 1))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            url == nil
                ? "未找到应用程序"
                : "\(AppVersion.product) 应用图标，在列表左下角点加号后选择此应用"
        )
        .accessibilityIdentifier("ApplicationPickerHintCard")
    }
}

private struct DragSurface: NSViewRepresentable {
    let url: URL
    let onHover: (Bool) -> Void
    let onDragging: (Bool) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onHover: onHover, onDragging: onDragging)
    }

    func makeNSView(context: Context) -> DragView {
        let view = DragView()
        view.onHoverChange = { context.coordinator.onHover($0) }
        view.onDraggingChange = { context.coordinator.onDragging($0) }
        return view
    }

    func updateNSView(_ view: DragView, context: Context) {
        context.coordinator.onHover = onHover
        context.coordinator.onDragging = onDragging
        view.url = url
        view.toolTip = "按住此处，拖到「系统设置」的权限列表中，再打开应用旁的开关。\n\(url.path)"
    }

    final class Coordinator {
        var onHover: (Bool) -> Void
        var onDragging: (Bool) -> Void

        init(onHover: @escaping (Bool) -> Void, onDragging: @escaping (Bool) -> Void) {
            self.onHover = onHover
            self.onDragging = onDragging
        }
    }

    final class DragView: NSView, NSDraggingSource {
        var url: URL?
        var onHoverChange: ((Bool) -> Void)?
        var onDraggingChange: ((Bool) -> Void)?
        private var start: NSPoint?
        private var isDragging = false
        private var trackingArea: NSTrackingArea?

        // Keep System Settings in front when the drag starts in an inactive window.
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func shouldDelayWindowOrdering(for event: NSEvent) -> Bool { true }
        override var mouseDownCanMoveWindow: Bool { false }

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            if let trackingArea { removeTrackingArea(trackingArea) }
            let area = NSTrackingArea(
                rect: bounds,
                options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                owner: self,
                userInfo: nil
            )
            addTrackingArea(area)
            trackingArea = area
        }

        override func resetCursorRects() {
            addCursorRect(bounds, cursor: isDragging ? .closedHand : .openHand)
        }

        override func mouseEntered(with event: NSEvent) {
            onHoverChange?(true)
            if !isDragging { NSCursor.openHand.set() }
        }

        override func mouseExited(with event: NSEvent) {
            onHoverChange?(false)
            if !isDragging { NSCursor.arrow.set() }
        }

        override func mouseDown(with event: NSEvent) {
            NSApp.preventWindowOrdering()
            start = event.locationInWindow
            NSCursor.closedHand.set()
        }

        override func mouseUp(with event: NSEvent) {
            start = nil
            NSCursor.openHand.set()
        }

        override func mouseDragged(with event: NSEvent) {
            guard !isDragging else { return }
            let point = event.locationInWindow
            guard let origin = start, hypot(point.x - origin.x, point.y - origin.y) >= 4 else { return }
            start = nil
            guard let url, let item = ApplicationBundleLink.draggingItem(for: url) else { return }
            isDragging = true
            onDraggingChange?(true)
            window?.invalidateCursorRects(for: self)

            let cursor = convert(point, from: nil)
            let preview = ApplicationBundleLink.draggingImage(for: url)
            let size = preview?.size ?? CGSize(width: 44, height: 44)
            let frame = NSRect(
                x: cursor.x - size.width / 2,
                y: cursor.y - size.height / 2,
                width: size.width,
                height: size.height
            )
            item.setDraggingFrame(frame, contents: preview ?? NSWorkspace.shared.icon(forFile: url.path))
            let session = beginDraggingSession(with: [item], event: event, source: self)
            session.animatesToStartingPositionsOnCancelOrFail = true
            session.draggingFormation = .none
        }

        func draggingSession(
            _ session: NSDraggingSession,
            sourceOperationMaskFor context: NSDraggingContext
        ) -> NSDragOperation {
            ApplicationBundleLink.operations(for: context)
        }

        func draggingSession(
            _ session: NSDraggingSession,
            endedAt screenPoint: NSPoint,
            operation: NSDragOperation
        ) {
            isDragging = false
            onDraggingChange?(false)
            window?.invalidateCursorRects(for: self)
            NSCursor.arrow.set()
        }
    }
}