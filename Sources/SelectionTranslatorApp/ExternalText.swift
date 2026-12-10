import AppKit
import ApplicationServices
import Carbon.HIToolbox

/// AX indexes are UTF-16 offsets. Keep the original value private so that a
/// delayed completion can be invalidated even by edits outside its short prefix.
struct ExternalTextSnapshot: Equatable {
    static let limit = 32_768
    let range: NSRange
    private let value: String
    fileprivate var fullText: String { value }
    let text: String
    let prefix: String
    let atLineEnd: Bool

    init?(value: String, range: NSRange, allowCaret: Bool) {
        let length = value.utf16.count
        guard length <= Self.limit,
              range.location >= 0, range.location <= length,
              range.length >= 0, range.length <= length - range.location,
              allowCaret || range.length > 0,
              let selection = Range(range, in: value),
              // Some Foundation versions accept offsets inside a surrogate pair.
              selection.lowerBound.samePosition(in: value) != nil,
              selection.upperBound.samePosition(in: value) != nil else { return nil }
        self.range = range
        self.value = value
        text = String(value[selection])
        prefix = String(value[..<selection.lowerBound].suffix(400))
        atLineEnd = selection.upperBound == value.endIndex || value[selection.upperBound].isNewline
    }

    func matchesReplacement(_ replacement: String, in actual: String) -> Bool {
        let expected = (value as NSString).replacingCharacters(in: range, with: replacement)
        return actual.utf16.elementsEqual(expected.utf16)
    }

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.range == rhs.range && lhs.value.utf16.elementsEqual(rhs.value.utf16)
    }
}

/// Never reposition the user's selection, overwrite AXValue, or synthesize Paste.
@MainActor
struct ExternalText {
    private let pid: pid_t
    private let element: AXUIElement
    private let snapshot: ExternalTextSnapshot
    let appID: String
    let rect: CGRect?
    var text: String { snapshot.text }
    var prefix: String { snapshot.prefix }
    var atLineEnd: Bool { snapshot.atLineEnd }

    private static let terminals: Set<String> = [
        "com.mitchellh.ghostty", "dev.warp.Warp-Stable", "dev.warp.Warp", "org.alacritty",
        "net.kovidgoyal.kitty", "com.github.wez.wezterm", "co.zeit.hyper"
    ]

    static func capture(allowCaret: Bool) -> ExternalText? {
        guard let app = NSWorkspace.shared.frontmostApplication,
              let id = app.bundleIdentifier,
              !SelectionCaptureService.blockedBundleIDs.contains(id),
              !terminals.contains(id),
              let element = focusedEditor(in: app),
              let snapshot = read(element, allowCaret: allowCaret) else { return nil }
        return ExternalText(
            pid: app.processIdentifier, element: element, snapshot: snapshot,
            appID: id, rect: bounds(of: snapshot.range, in: element)
        )
    }

    static func matching(_ selection: CaptureResult) -> ExternalText? {
        guard selection.selectedText.count <= 8_000,
              let captured = capture(allowCaret: false), captured.appID == selection.bundleID,
              captured.text.utf16.elementsEqual(selection.selectedText.utf16) else { return nil }
        return captured
    }

    func stillCurrent() -> Bool {
        guard let app = NSWorkspace.shared.frontmostApplication,
              app.processIdentifier == pid, app.bundleIdentifier == appID,
              let focused = Self.focusedEditor(in: app), CFEqual(focused, element),
              Self.read(focused, allowCaret: true) == snapshot else { return false }
        return !IsSecureEventInputEnabled() && NSWorkspace.shared.frontmostApplication?.processIdentifier == pid
    }

    func replace(with replacement: String) -> Bool {
        guard !replacement.isEmpty, stillCurrent() else { return false }
        return AXUIElementSetAttributeValue(
            element, kAXSelectedTextAttribute as CFString, replacement as CFString
        ) == .success
    }

    func confirms(_ replacement: String) -> Bool {
        guard !IsSecureEventInputEnabled(),
              NSWorkspace.shared.frontmostApplication?.processIdentifier == pid,
              let current = Self.read(element, allowCaret: true) else { return false }
        return snapshot.matchesReplacement(replacement, in: current.fullText)
    }

    /// Keep the event tap fast. Use only the original AX element, never
    /// traverse the application tree inside the keyboard callback.
    func insertSuggestion(_ suffix: String) -> Bool {
        guard text.isEmpty, !suffix.isEmpty, !IsSecureEventInputEnabled(),
              NSWorkspace.shared.frontmostApplication?.processIdentifier == pid,
              AXUIElementSetMessagingTimeout(element, 0.035) == .success else { return false }
        defer { AXUIElementSetMessagingTimeout(element, AX.messagingTimeout) }
        guard Self.read(element, allowCaret: true) == snapshot, !IsSecureEventInputEnabled(),
              NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else { return false }
        return AXUIElementSetAttributeValue(
            element, kAXSelectedTextAttribute as CFString, suffix as CFString
        ) == .success
    }

    private static func focusedEditor(in app: NSRunningApplication) -> AXUIElement? {
        guard app.processIdentifier != ProcessInfo.processInfo.processIdentifier,
              !IsSecureEventInputEnabled(), AXIsProcessTrusted(),
              let editor = AX.focusedElement()
        else { return nil }

        var owner: pid_t = 0
        var writable = DarwinBoolean(false)
        guard AXUIElementGetPid(editor, &owner) == .success, owner == app.processIdentifier,
              let role: String = AX.copy(editor, kAXRoleAttribute),
              role == kAXTextFieldRole || role == kAXTextAreaRole,
              !AX.isSecureTextField(editor),
              AXUIElementIsAttributeSettable(editor, kAXSelectedTextAttribute as CFString, &writable) == .success,
              writable.boolValue else { return nil }
        if let count: Int = AX.copy(editor, kAXNumberOfCharactersAttribute),
           count > ExternalTextSnapshot.limit { return nil }
        return editor
    }

    private static func read(_ editor: AXUIElement, allowCaret: Bool) -> ExternalTextSnapshot? {
        // Read range and value in a single request. AX.selectedRange's fallback
        // finds the first matching text, which is unsafe for repeated phrases.
        let names = [kAXSelectedTextRangeAttribute, kAXValueAttribute, kAXSelectedTextAttribute,
                     kAXSelectedTextRangesAttribute, kAXFocusedAttribute, kAXSubroleAttribute]
        var result: CFArray?
        guard AXUIElementCopyMultipleAttributeValues(editor, names as CFArray, [], &result) == .success,
              let values = result as? [AnyObject], values.count == names.count,
              (values[5] as? String) != kAXSecureTextFieldSubrole,
              let range = AX.range(from: values[0]),
              let value = values[1] as? String,
              (values[4] as? Bool) == true,
              let snapshot = ExternalTextSnapshot(
                  value: value, range: NSRange(location: range.location, length: range.length),
                  allowCaret: allowCaret
              ) else { return nil }
        if let selected = values[2] as? String, !selected.utf16.elementsEqual(snapshot.text.utf16) {
            return nil
        }
        if let ranges = values[3] as? [AnyObject], !ranges.isEmpty {
            guard ranges.count == 1, let only = AX.range(from: ranges[0]),
                  only.location == range.location, only.length == range.length else { return nil }
        }
        return snapshot
    }

    private static func bounds(of range: NSRange, in editor: AXUIElement) -> CGRect? {
        // A valid insertion point can be zero pixels wide, unlike a selection.
        var query = CFRange(location: range.location, length: range.length)
        var rect = CGRect.zero
        guard let parameter = AXValueCreate(.cfRange, &query),
              let raw = AX.parameterizedValue(
                  of: editor, attribute: kAXBoundsForRangeParameterizedAttribute, parameter: parameter
              ), CFGetTypeID(raw) == AXValueGetTypeID(),
              AXValueGetValue(raw as! AXValue, .cgRect, &rect),
              rect.height > 0, rect.width >= 0, rect.maxX.isFinite, rect.maxY.isFinite,
              let primary = NSScreen.screens.first else { return nil }
        rect.size.width = max(1, rect.width)
        return SelectionHitTest.cocoaRect(fromAccessibility: rect, primaryScreenHeight: primary.frame.height)
    }
}
