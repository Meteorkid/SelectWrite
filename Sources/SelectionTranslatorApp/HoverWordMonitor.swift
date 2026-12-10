import AppKit
import ApplicationServices
import CoreGraphics
import os.log

/// Hold-Control dwell gesture for standalone word lookup.
///
/// The monitor only tracks pointer pauses; it never clicks, copies, or changes
/// the selection. A short dwell keeps ordinary Control shortcuts from opening
/// a lookup every time the pointer crosses a word.
@MainActor
final class HoverWordMonitor {
    private let log = Logger(subsystem: "com.meteor.SelectionTranslator", category: "hover-word")
    private let dwellNanoseconds: UInt64 = 450_000_000

    var onWord: ((CaptureResult, NSPoint) -> Void)?
    var onMouseDown: (() -> Void)?
    var maxContextLength: Int = 1_600
    /// The floating icon lives above the page. Do not treat a pointer moving
    /// toward it as a new lookup target.
    var isPointBlocked: ((NSPoint) -> Bool)?

    private var mouseMonitor: Any?
    private var flagsMonitor: Any?
    private var pendingTask: Task<Void, Never>?
    private var pendingPoint: NSPoint?
    private var isRunning = false

    func start() {
        guard !isRunning else { return }
        guard Permissions.isAccessibilityTrusted(prompt: false) else {
            log.info("hover word not started: accessibility missing")
            return
        }

        guard let mouseMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.mouseMoved, .leftMouseDown],
            handler: { [weak self] event in
                Task { @MainActor in
                    guard let self else { return }
                    if event.type == .leftMouseDown {
                        self.cancel()
                        self.onMouseDown?()
                    } else {
                        self.handleMouseMoved(event)
                    }
                }
            }
        ) else {
            log.info("hover word monitor unavailable")
            return
        }
        self.mouseMonitor = mouseMonitor

        flagsMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.flagsChanged],
            handler: { [weak self] event in
                Task { @MainActor in self?.handleFlagsChanged(event) }
            }
        )
        isRunning = true
        log.info("hover word monitor started")
    }

    func stop() {
        if let mouseMonitor {
            NSEvent.removeMonitor(mouseMonitor)
            self.mouseMonitor = nil
        }
        if let flagsMonitor {
            NSEvent.removeMonitor(flagsMonitor)
            self.flagsMonitor = nil
        }
        cancel()
        isRunning = false
        log.info("hover word monitor stopped")
    }

    func cancel() {
        pendingTask?.cancel()
        pendingTask = nil
        pendingPoint = nil
    }

    private func handleMouseMoved(_ event: NSEvent) {
        guard isRunning else { return }
        guard Self.isControlPressed,
              NSEvent.pressedMouseButtons == 0 else {
            cancel()
            return
        }
        schedule(at: NSEvent.mouseLocation)
    }

    private func handleFlagsChanged(_ event: NSEvent) {
        guard isRunning else { return }
        if Self.isControlPressed {
            schedule(at: NSEvent.mouseLocation)
        } else {
            cancel()
        }
    }

    private func schedule(at point: NSPoint) {
        if isPointBlocked?(point) == true {
            cancel()
            return
        }
        if let pendingPoint,
           hypot(point.x - pendingPoint.x, point.y - pendingPoint.y) < 1.5 {
            return
        }

        pendingTask?.cancel()
        pendingPoint = point
        let dwell = dwellNanoseconds
        pendingTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: dwell)
            guard !Task.isCancelled, let self, self.isRunning else { return }
            guard Self.isControlPressed,
                  NSEvent.pressedMouseButtons == 0 else {
                return
            }
            let current = NSEvent.mouseLocation
            guard hypot(current.x - point.x, current.y - point.y) <= 3 else {
                return
            }
            guard self.isPointBlocked?(current) != true else { return }
            self.capture(at: current)
        }
    }

    private func capture(at point: NSPoint) {
        guard let capture = HoverWordCaptureService.capture(
            at: point,
            maxContextLength: maxContextLength
        ) else {
            return
        }
        guard !capture.selectedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return
        }

        log.info("hover word captured app=\(capture.appName, privacy: .public) len=\(capture.selectedText.count, privacy: .public)")
        onWord?(capture, point)
    }

    private static var isControlPressed: Bool {
        CGEventSource.flagsState(.combinedSessionState).contains(.maskControl)
    }
}
