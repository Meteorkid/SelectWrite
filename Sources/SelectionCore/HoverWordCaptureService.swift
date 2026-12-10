import AppKit
import Carbon.HIToolbox
import ApplicationServices

/// Best-effort word lookup under the pointer.
///
/// There is no single Accessibility API that returns "the word at this screen
/// point" on macOS. Native text views expose `AXRangeForPosition`, WebKit and
/// Chromium expose text markers, and a few apps expose neither. The service
/// probes those two families and returns nil instead of guessing.
@MainActor
enum HoverWordCaptureService {
    private static let maximumRangeLength = 80
    private static let pointTolerance: CGFloat = 4

    static func capture(at cocoaPoint: CGPoint, maxContextLength: Int) -> CaptureResult? {
        guard !IsSecureEventInputEnabled() else { return nil }
        guard let app = NSWorkspace.shared.frontmostApplication,
              app.processIdentifier != ProcessInfo.processInfo.processIdentifier else {
            return nil
        }
        if let bundleID = app.bundleIdentifier,
           SelectionCaptureService.blockedBundleIDs.contains(bundleID) {
            return nil
        }

        AX.prepareAccessibility(for: app)

        let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
        let axPoint = SelectionHitTest.accessibilityPoint(
            fromCocoa: cocoaPoint,
            primaryScreenHeight: primaryHeight
        )
        guard let hit = AX.element(at: axPoint) else { return nil }

        for element in candidateElements(startingAt: hit, limit: 6) {
            if let word = wordUsingTextMarker(
                in: element,
                at: axPoint,
                cocoaPoint: cocoaPoint,
                primaryHeight: primaryHeight
            ) ?? wordUsingRange(
                in: element,
                at: axPoint,
                primaryHeight: primaryHeight
            ) ?? wordUsingTextLayout(
                in: element,
                at: axPoint,
                primaryHeight: primaryHeight
            ) {
                return CaptureResult(
                    selectedText: word.text,
                    context: context(
                        for: word.text,
                        in: element,
                        sourceRange: word.sourceRange,
                        maxLength: maxContextLength
                    ),
                    appName: app.localizedName ?? "Unknown",
                    bundleID: app.bundleIdentifier,
                    windowTitle: AX.windowTitle(of: element),
                    source: .accessibility,
                    selectionBounds: word.bounds
                )
            }
        }
        return nil
    }

    /// Position-based AX attributes live on the text element, not on a
    /// toolbar or scroll container. Walking up a few levels is enough for
    /// native text views and web areas, and avoids a deep tree walk on every
    /// pointer pause.
    private static func candidateElements(
        startingAt element: AXUIElement,
        limit: Int
    ) -> [AXUIElement] {
        var result: [AXUIElement] = []
        var current: AXUIElement? = element
        while let element = current, result.count < limit {
            result.append(element)
            current = AX.parent(of: element)
        }
        return result
    }

    private struct Word {
        let text: String
        let bounds: CGRect?
        /// Exact range in the element's `AXValue`, when the probe knows it.
        /// It keeps context extraction anchored to the word under the pointer
        /// even when the same word appears earlier in the document.
        let sourceRange: NSRange?
    }

    // MARK: - WebKit / Chromium text markers

    private static func wordUsingTextMarker(
        in element: AXUIElement,
        at axPoint: CGPoint,
        cocoaPoint: CGPoint,
        primaryHeight: CGFloat
    ) -> Word? {
        guard let marker = AX.textMarkerForPosition(element, point: axPoint) else {
            return nil
        }

        for attribute in [
            "AXLeftWordTextMarkerRangeForTextMarker",
            "AXRightWordTextMarkerRangeForTextMarker"
        ] {
            guard let markerRange = AX.textMarkerRange(
                element,
                attribute: attribute,
                marker: marker
            ), let word = word(
                from: markerRange,
                in: element,
                point: cocoaPoint,
                primaryHeight: primaryHeight
            ) else {
                continue
            }
            return word
        }

        // A few WebKit versions return only the previous/next word marker,
        // not a ready-made word range. Build the range from those two markers.
        guard let previous = AX.textMarkerRange(
            element,
            attribute: "AXPreviousWordStartTextMarkerForTextMarker",
            marker: marker
        ), let next = AX.textMarkerRange(
            element,
            attribute: "AXNextWordEndTextMarkerForTextMarker",
            marker: marker
        ), let range = AX.parameterizedValue(
            of: element,
            attribute: "AXTextMarkerRangeForUnorderedTextMarkers",
            parameter: [previous, next] as CFArray
        ) else {
            return nil
        }
        return word(
            from: range,
            in: element,
            point: cocoaPoint,
            primaryHeight: primaryHeight
        )
    }

    private static func word(
        from markerRange: CFTypeRef,
        in element: AXUIElement,
        point: CGPoint,
        primaryHeight: CGFloat
    ) -> Word? {
        guard let raw = AX.textMarkerString(markerRange, in: element),
              let text = normalizedWord(raw) else {
            return nil
        }

        guard let axBounds = AX.textMarkerBounds(markerRange, in: element) else {
            return nil
        }
        let bounds = SelectionHitTest.cocoaRect(
            fromAccessibility: axBounds,
            primaryScreenHeight: primaryHeight
        )
        guard bounds.insetBy(dx: -pointTolerance, dy: -pointTolerance).contains(point) else {
            return nil
        }
        return Word(text: text, bounds: bounds, sourceRange: nil)
    }

    // MARK: - Native text views

    private static func wordUsingRange(
        in element: AXUIElement,
        at axPoint: CGPoint,
        primaryHeight: CGFloat
    ) -> Word? {
        guard let range = AX.rangeForPosition(element, point: axPoint),
              range.location >= 0,
              range.location != NSNotFound,
              range.length >= 0,
              range.length <= maximumRangeLength,
              let fullText = AX.fullText(of: element),
              !fullText.isEmpty else {
            return nil
        }

        let nsText = fullText as NSString
        guard nsText.length > 0 else { return nil }
        let anchor = min(range.location, nsText.length - 1)
        guard let wordRange = WordBoundary.range(at: anchor, in: fullText) else {
            return nil
        }
        let text = nsText.substring(with: wordRange)
        guard let word = normalizedWord(text) else { return nil }

        guard let axBounds = AX.bounds(for: CFRange(
            location: wordRange.location,
            length: wordRange.length
        ), in: element) else {
            // Chrome reports a successful zero-length AXRangeForPosition for
            // every point in a paragraph. With no bounds to verify it, that
            // would turn the first word of the paragraph into a false hit.
            return range.length == 0 ? nil : Word(text: word, bounds: nil, sourceRange: wordRange)
        }
        guard axBounds.insetBy(dx: -pointTolerance, dy: -pointTolerance).contains(axPoint) else {
            return nil
        }
        return Word(
            text: word,
            bounds: SelectionHitTest.cocoaRect(
                fromAccessibility: axBounds,
                primaryScreenHeight: primaryHeight
            ),
            sourceRange: wordRange
        )
    }

    // MARK: - Text hygiene

    private static func normalizedWord(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(
            in: .whitespacesAndNewlines.union(.punctuationCharacters)
        )
        guard !trimmed.isEmpty,
              trimmed.count <= WordBoundary.maximumWordLength,
              !trimmed.contains("\n"),
              !trimmed.contains("\r"),
              !trimmed.contains(" "),
              trimmed.rangeOfCharacter(from: .alphanumerics) != nil else {
            return nil
        }
        return trimmed
    }


    /// Chromium and Preview do not implement `AXRangeForPosition`, but they
    /// do return bounds for an arbitrary character range. Enumerating words
    /// and testing their bounds costs a few AX calls on a normal paragraph and
    /// avoids clicking or changing the selection to find the word.
    private static func wordUsingTextLayout(
        in element: AXUIElement,
        at axPoint: CGPoint,
        primaryHeight: CGFloat
    ) -> Word? {
        guard let text = AX.fullText(of: element),
              !text.isEmpty,
              (text as NSString).length <= 20_000 else {
            return nil
        }

        let nsText = text as NSString
        let deadline = Date().addingTimeInterval(0.20)
        var inspected = 0
        var result: Word?

        nsText.enumerateSubstrings(
            in: NSRange(location: 0, length: nsText.length),
            options: [.byWords, .substringNotRequired]
        ) { _, range, _, stop in
            inspected += 1
            if inspected > 400 || Date() > deadline {
                stop.pointee = true
                return
            }
            let axBounds = AX.bounds(
                for: CFRange(location: range.location, length: range.length),
                in: element
            )
            guard let axBounds else { return }
            guard axBounds.insetBy(dx: -pointTolerance, dy: -pointTolerance).contains(axPoint) else {
                return
            }
            let raw = nsText.substring(with: range)
            guard let word = normalizedWord(raw) else { return }
            result = Word(
                text: word,
                bounds: SelectionHitTest.cocoaRect(
                    fromAccessibility: axBounds,
                    primaryScreenHeight: primaryHeight
                ),
                sourceRange: range
            )
            stop.pointee = true
        }

        return result
    }

    private static func context(
        for word: String,
        in element: AXUIElement,
        sourceRange: NSRange?,
        maxLength: Int
    ) -> String {
        guard maxLength > 0 else { return "" }

        var text = AX.fullText(of: element)
        if text == nil,
           let range = AX.parameterizedValue(
               of: element,
               attribute: "AXTextMarkerRangeForUIElement",
               parameter: element
           ) {
            text = AX.textMarkerString(range, in: element)
        }
        guard let text else { return "" }
        let range: NSRange
        if let sourceRange,
           sourceRange.location != NSNotFound,
           NSMaxRange(sourceRange) <= (text as NSString).length {
            range = sourceRange
        } else {
            range = (text as NSString).range(of: word)
        }
        guard range.location != NSNotFound else { return "" }
        return ContextExtractor.substring(
            text,
            around: CFRange(location: range.location, length: range.length),
            maxLength: maxLength
        )
    }
}
