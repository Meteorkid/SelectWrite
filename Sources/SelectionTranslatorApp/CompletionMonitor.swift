import AppKit
import Carbon.HIToolbox

/// Plain Tab is reserved for non-composing keyboard layouts. Unknown input
/// sources use the same explicit shortcut as an input method.
enum CompletionKey {
    case tab, optionTab

    var label: String { self == .tab ? "Tab" : "⌥Tab" }

    func accepts(flags: CGEventFlags, repeating: Bool) -> Bool {
        let modifiers = flags.intersection([.maskAlternate, .maskCommand, .maskControl, .maskShift, .maskSecondaryFn])
        return !repeating && modifiers == (self == .tab ? [] : .maskAlternate)
    }

    @MainActor
    static var current: CompletionKey {
        guard let source = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue(),
              let type = TISGetInputSourceProperty(source, kTISPropertyInputSourceType),
              CFEqual(Unmanaged<CFString>.fromOpaque(type).takeUnretainedValue(), kTISTypeKeyboardLayout)
        else { return .optionTab }
        return .tab
    }
}

@MainActor
final class CompletionMonitor: NSObject {
    var canSuggest: (String) -> Bool = { _ in false }
    var suggest: (String) async -> String? = { _ in nil }

    private struct Suggestion {
        let target: ExternalText
        let suffix: String
        let shortcut: CompletionKey
    }

    private var tap: CFMachPort?
    private var request: Task<Void, Never>?
    private var suggestion: Suggestion?
    private var panel: NSPanel?

    func configure(enabled: Bool) {
        dismiss()
        let center = NSWorkspace.shared.notificationCenter
        guard enabled else {
            center.removeObserver(self)
            if let tap { CFMachPortInvalidate(tap) }
            tap = nil
            return
        }
        guard tap == nil, AXIsProcessTrusted() else { return }
        let events: [CGEventType] = [.keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown, .scrollWheel]
        let mask = events.reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
        guard let port = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .tailAppendEventTap, options: .defaultTap,
            eventsOfInterest: mask,
            callback: { _, type, event, context in
                guard let context else { return Unmanaged.passUnretained(event) }
                // This source is only installed on the main run loop.
                let handled = MainActor.assumeIsolated {
                    Unmanaged<CompletionMonitor>.fromOpaque(context).takeUnretainedValue()
                        .handle(type: type, event: event)
                }
                return handled ? nil : Unmanaged.passUnretained(event)
            }, userInfo: Unmanaged.passUnretained(self).toOpaque()
        ), let source = CFMachPortCreateRunLoopSource(nil, port, 0) else { return }
        tap = port
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        for name in [NSWorkspace.didActivateApplicationNotification, NSWorkspace.activeSpaceDidChangeNotification,
                     NSWorkspace.sessionDidResignActiveNotification, NSWorkspace.screensDidSleepNotification] {
            center.addObserver(self, selector: #selector(workspaceChanged(_:)), name: name, object: nil)
        }
    }

    deinit {
        request?.cancel()
        if let tap { CFMachPortInvalidate(tap) }
    }

    @objc private func workspaceChanged(_ notification: Notification) {
        dismiss()
        if notification.name == NSWorkspace.didActivateApplicationNotification,
           let app = NSWorkspace.shared.frontmostApplication, let id = app.bundleIdentifier, canSuggest(id) {
            SelectionCaptureService.prepareAccessibility(for: app)
        }
    }

    private func dismiss() {
        request?.cancel()
        request = nil
        suggestion = nil
        panel?.orderOut(nil)
        panel = nil
    }

    private func handle(type: CGEventType, event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            dismiss()
            if type == .tapDisabledByTimeout, let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return false
        }
        guard type == .keyDown, !IsSecureEventInputEnabled() else {
            if request != nil { dismiss() }
            return false
        }
        // No characters are extracted from key events. Only the actual AX
        // editor contents after a typing pause can trigger model input.
        let code = Int(event.getIntegerValueField(.keyboardEventKeycode))
        if code == kVK_Tab {
            defer { dismiss() }
            guard let item = suggestion, panel?.isVisible == true,
                  item.shortcut.accepts(flags: event.flags, repeating: event.getIntegerValueField(.keyboardEventAutorepeat) != 0),
                  item.shortcut == CompletionKey.current, canSuggest(item.target.appID)
            else { return false }
            return item.target.insertSuggestion(item.suffix)
        }
        dismiss()
        guard code <= kVK_ANSI_Grave, code != kVK_Return,
              event.flags.intersection([.maskCommand, .maskControl, .maskAlternate, .maskSecondaryFn]).isEmpty,
              let appID = NSWorkspace.shared.frontmostApplication?.bundleIdentifier,
              canSuggest(appID) else { return false }

        request = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(650)) } catch { return }
            guard let self, !Task.isCancelled, self.canSuggest(appID),
                  NSWorkspace.shared.frontmostApplication?.bundleIdentifier == appID,
                  let target = ExternalText.capture(allowCaret: true), target.appID == appID,
                  target.text.isEmpty, target.atLineEnd, let caret = target.rect,
                  target.prefix.trimmingCharacters(in: .whitespacesAndNewlines).count >= 4,
                  target.stillCurrent() else { return }
            let shortcut = CompletionKey.current
            guard let suffix = await self.suggest(target.prefix), !Task.isCancelled,
                  Self.validSuffix(suffix), self.canSuggest(appID), target.stillCurrent(),
                  shortcut == CompletionKey.current,
                  let screen = NSScreen.screens.first(where: { $0.visibleFrame.intersects(caret) })
            else { return }
            self.suggestion = Suggestion(target: target, suffix: suffix, shortcut: shortcut)
            self.show(suffix, shortcut: shortcut, caret: caret, screen: screen)
            do { try await Task.sleep(for: .seconds(6)) } catch { return }
            if !Task.isCancelled { self.dismiss() }
        }
        return false
    }

    nonisolated static func validSuffix(_ text: String) -> Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && text.count <= 160
            && text.rangeOfCharacter(from: CharacterSet.controlCharacters.union(.newlines)) == nil
    }

    private func show(_ suffix: String, shortcut: CompletionKey, caret: CGRect, screen: NSScreen) {
        let frame = screen.visibleFrame.insetBy(dx: 6, dy: 6)
        let label = NSTextField(wrappingLabelWithString: "\(shortcut.label)  ·  \(suffix)")
        label.font = .systemFont(ofSize: 13)
        label.textColor = .secondaryLabelColor
        label.lineBreakMode = .byCharWrapping
        label.preferredMaxLayoutWidth = min(430, frame.width - 24)
        label.frame = CGRect(origin: CGPoint(x: 10, y: 6), size: label.fittingSize)
        let size = CGSize(width: label.frame.width + 20, height: label.frame.height + 12)
        let x = min(max(caret.minX, frame.minX), frame.maxX - size.width)
        let below = caret.minY - size.height - 5
        let y = below >= frame.minY ? below : min(frame.maxY - size.height, caret.maxY + 5)
        let panel = NSPanel(contentRect: CGRect(origin: CGPoint(x: x, y: y), size: size),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .floating
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        panel.sharingType = .none
        panel.contentView?.addSubview(label)
        panel.orderFrontRegardless()
        self.panel = panel
    }
}
