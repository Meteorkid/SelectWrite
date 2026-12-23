import CoreGraphics

/// Pure placement math for the floating translation panel.
///
/// The panel should sit next to the selected text, not next to wherever the
/// mouse happened to be when a keyboard shortcut fired. Keeping this logic
/// independent of AppKit makes the edge cases (top/bottom of a display,
/// multi-monitor visible frames) testable.
enum PanelPlacement {
    static func origin(
        for size: CGSize,
        anchor: CGRect?,
        fallback: CGPoint,
        visibleFrame: CGRect,
        gap: CGFloat = 12,
        margin: CGFloat = 8
    ) -> CGPoint {
        let minX = visibleFrame.minX + margin
        let maxX = visibleFrame.maxX - size.width - margin
        let minY = visibleFrame.minY + margin
        let maxY = visibleFrame.maxY - size.height - margin

        // A display can be smaller than the panel in unusual arrangements.
        // Clamp to the visible origin instead of producing an inverted range.
        guard maxX >= minX, maxY >= minY else {
            return CGPoint(x: visibleFrame.minX, y: visibleFrame.minY)
        }

        if let anchor, anchor.width > 0, anchor.height > 0 {
            let x = min(max(anchor.minX, minX), maxX)
            let below = anchor.minY - size.height - gap
            if below >= minY {
                return CGPoint(x: x, y: min(below, maxY))
            }

            let above = anchor.maxY + gap
            if above <= maxY {
                return CGPoint(x: x, y: max(above, minY))
            }

            // The selection is taller than the available space (for example a
            // whole-page AX element). Keep the panel on screen rather than
            // letting it jump to an arbitrary corner.
            return CGPoint(x: x, y: min(max(below, minY), maxY))
        }

        let x = min(max(fallback.x + 16, minX), maxX)
        let y = min(max(fallback.y - size.height - 16, minY), maxY)
        return CGPoint(x: x, y: y)
    }

    /// Placement for the small floating translate button. Unlike the full
    /// translation panel, the button is centred under the selection word and
    /// uses a tighter margin so it can hug the text.
    static func iconOrigin(
        for size: CGSize,
        anchor: CGRect?,
        fallback: CGPoint,
        visibleFrame: CGRect,
        gap: CGFloat = 10,
        margin: CGFloat = 6
    ) -> CGPoint {
        let minX = visibleFrame.minX + margin
        let maxX = visibleFrame.maxX - size.width - margin
        let minY = visibleFrame.minY + margin
        let maxY = visibleFrame.maxY - size.height - margin

        guard maxX >= minX, maxY >= minY else {
            return CGPoint(x: visibleFrame.minX, y: visibleFrame.minY)
        }

        if let anchor, anchor.width > 1, anchor.height > 1 {
            let centered = anchor.midX - size.width / 2
            let x = min(max(centered, minX), maxX)
            let below = anchor.minY - size.height - gap
            if below >= minY {
                return CGPoint(x: x, y: min(below, maxY))
            }

            let above = anchor.maxY + gap
            if above <= maxY {
                return CGPoint(x: x, y: max(above, minY))
            }

            // A very tall selection leaves no room on either side. Pick the
            // side with more space instead of always pinning to the bottom.
            let roomBelow = anchor.minY - visibleFrame.minY
            let roomAbove = visibleFrame.maxY - anchor.maxY
            return CGPoint(x: x, y: roomBelow >= roomAbove ? minY : maxY)
        }

        let x = min(max(fallback.x + 12, minX), maxX)
        let y = min(max(fallback.y - size.height - 10, minY), maxY)
        return CGPoint(x: x, y: y)
    }
}
