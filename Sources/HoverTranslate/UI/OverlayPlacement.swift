import CoreGraphics

/// Coordinates are AppKit points in the visible frame of the pointer's screen.
struct OverlayPlacement {
    let area: CGRect
    let anchor: CGPoint
    private let gap: CGFloat = 12

    init?(near point: CGPoint, visibleFrame: CGRect) {
        guard point.x.isFinite, point.y.isFinite, !visibleFrame.isEmpty, !visibleFrame.isInfinite,
              [visibleFrame.minX, visibleFrame.minY, visibleFrame.maxX, visibleFrame.maxY].allSatisfy(\.isFinite)
        else { return nil }

        let margin = min(8, min(visibleFrame.width, visibleFrame.height) / 12)
        area = visibleFrame.insetBy(dx: margin, dy: margin)
        anchor = point
    }

    var maxWidth: CGFloat { min(area.width, 420) }

    func frame(fitting size: CGSize) -> CGRect {
        let width = min(ceil(size.width), maxWidth)
        let heightLimit = min(360, area.height)
        var height = min(ceil(size.height), heightLimit)
        let right = anchor.x + gap
        let left = anchor.x - gap - width
        let x = min(area.maxX - width, max(area.minX, right + width <= area.maxX ? right : left))

        // Keep the same side when a loading label grows into a paragraph.
        let above = area.maxY - anchor.y - gap
        let below = anchor.y - gap - area.minY
        if x <= anchor.x && anchor.x < x + width {
            let room = max(above, below)
            if room > 0 { height = min(height, room) }
        }
        let preferred = above >= heightLimit || above >= below
            ? anchor.y + gap
            : anchor.y - gap - height
        let y = min(area.maxY - height, max(area.minY, preferred))
        return CGRect(x: x, y: y, width: width, height: height)
    }
}
