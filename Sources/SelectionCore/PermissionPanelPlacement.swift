import CoreGraphics

/// Placement for the floating permission helper.
///
/// The helper has to stay beside System Settings without covering the
/// permission switch the user is looking for. Keeping this calculation pure
/// makes the multi-display and narrow-window cases testable.
enum PermissionPanelPlacement {
    static func origin(
        panelSize: CGSize,
        settingsFrame: CGRect?,
        visibleFrame: CGRect,
        gap: CGFloat = 12,
        margin: CGFloat = 12
    ) -> CGPoint {
        let width = panelSize.width
        let height = panelSize.height
        let minX = visibleFrame.minX + margin
        let maxX = visibleFrame.maxX - width - margin
        let minY = visibleFrame.minY + margin
        let maxY = visibleFrame.maxY - height - margin

        // A display can be smaller than the helper in unusual arrangements.
        // Fall back to the visible origin instead of producing an inverted range.
        guard maxX >= minX, maxY >= minY else {
            return CGPoint(x: visibleFrame.minX, y: visibleFrame.minY)
        }

        guard let settingsFrame, settingsFrame.width > 0, settingsFrame.height > 0 else {
            // Before System Settings finishes opening, stay at the top-right
            // corner where the helper is least likely to be covered later.
            return CGPoint(x: maxX, y: maxY)
        }

        let right = settingsFrame.maxX + gap
        let left = settingsFrame.minX - width - gap
        let x: CGFloat
        if right <= maxX {
            x = right
        } else if left >= minX {
            x = left
        } else {
            // Very wide settings window: keep the helper on screen at the
            // nearest edge rather than dropping it.
            x = right < minX ? minX : maxX
        }

        // Align the top edges, then clamp the helper inside the display.
        let preferredY = settingsFrame.maxY - height
        let y = min(max(preferredY, minY), maxY)
        return CGPoint(x: min(max(x, minX), maxX), y: y)
    }

    /// Convert Quartz window bounds (origin at the primary display's top-left)
    /// into Cocoa screen coordinates (origin at the primary display's bottom-left).
    static func cocoaRect(fromQuartz rect: CGRect, primaryScreenHeight: CGFloat) -> CGRect {
        CGRect(
            x: rect.minX,
            y: primaryScreenHeight - rect.maxY,
            width: rect.width,
            height: rect.height
        )
    }
}