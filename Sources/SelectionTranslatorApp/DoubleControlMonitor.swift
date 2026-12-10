import AppKit
import ApplicationServices
import os.log

/// Pure timing state for a deliberate double tap of bare Control. Keeping it
/// separate from AppKit lets the interval and modifier rules stay testable.
struct DoubleControlTapDetector {
    var interval: TimeInterval = 0.40
    private var lastControlPress: TimeInterval?

    mutating func reset() {
        lastControlPress = nil
    }

    /// Returns true only on the second unmodified Control press within the
    /// interval. Releasing Control deliberately does not reset the first press.
    mutating func consume(
        timestamp: TimeInterval,
        isControlDown: Bool,
        hasOtherModifier: Bool
    ) -> Bool {
        guard isControlDown else { return false }
        guard !hasOtherModifier else {
            lastControlPress = nil
            return false
        }

        if let last = lastControlPress, timestamp - last <= interval {
            lastControlPress = nil
            return true
        }
        lastControlPress = timestamp
        return false
    }
}

/// Detects a deliberate double tap of the Control key. Bare Control is not
/// available as a Carbon hot key, so this listens to modifier changes while
/// the app is running and only fires on two quick, unmodified presses.
@MainActor
final class DoubleControlMonitor {
    private let log = Logger(subsystem: "com.meteor.SelectionTranslator", category: "double-control")

    var onTrigger: (() -> Void)?

    private var globalFlagsMonitor: Any?
    private var localFlagsMonitor: Any?
    private var globalKeyMonitor: Any?
    private var localKeyMonitor: Any?
    private var detector = DoubleControlTapDetector()

    func start() {
        guard globalFlagsMonitor == nil, localFlagsMonitor == nil else { return }
        guard Permissions.isAccessibilityTrusted(prompt: false) else {
            log.info("double Control not started: accessibility missing")
            return
        }

        globalFlagsMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.flagsChanged]
        ) { [weak self] event in
            Task { @MainActor in self?.handleFlags(event) }
        }
        localFlagsMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.flagsChanged]
        ) { [weak self] event in
            Task { @MainActor in self?.handleFlags(event) }
            return event
        }
        // A real shortcut such as Control-C must not leave the first Control
        // press armed for a later, unrelated tap.
        globalKeyMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.keyDown]
        ) { [weak self] _ in
            Task { @MainActor in self?.detector.reset() }
        }
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.keyDown]
        ) { [weak self] event in
            self?.detector.reset()
            return event
        }

        if globalFlagsMonitor == nil && localFlagsMonitor == nil {
            log.info("double Control monitor unavailable")
            stop()
            return
        }
        log.info("double Control monitor started")
    }

    func stop() {
        if let globalFlagsMonitor {
            NSEvent.removeMonitor(globalFlagsMonitor)
            self.globalFlagsMonitor = nil
        }
        if let localFlagsMonitor {
            NSEvent.removeMonitor(localFlagsMonitor)
            self.localFlagsMonitor = nil
        }
        if let globalKeyMonitor {
            NSEvent.removeMonitor(globalKeyMonitor)
            self.globalKeyMonitor = nil
        }
        if let localKeyMonitor {
            NSEvent.removeMonitor(localKeyMonitor)
            self.localKeyMonitor = nil
        }
        detector.reset()
        log.info("double Control monitor stopped")
    }

    func reset() {
        detector.reset()
    }

    private func handleFlags(_ event: NSEvent) {
        // Left and right Control. Other modifier keys are ignored.
        guard event.keyCode == 59 || event.keyCode == 62 else { return }

        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let isControlDown = flags.contains(.control)
        let hasOtherModifier = !flags.intersection([.command, .option, .shift]).isEmpty

        if detector.consume(
            timestamp: event.timestamp,
            isControlDown: isControlDown,
            hasOtherModifier: hasOtherModifier
        ) {
            onTrigger?()
        }
    }
}
