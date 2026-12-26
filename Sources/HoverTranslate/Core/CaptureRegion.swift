import CoreGraphics

/// ScreenCaptureKit measures from the top left of a display. Vision and AppKit
/// measure from the bottom left, but only AppKit uses global screen coordinates.
struct CaptureRegion {
    let sourceRect: CGRect
    let cursor: CGPoint
    private let frame: CGRect

    init?(around point: CGPoint, size: CGSize, screen: CGRect, display: CGSize) {
        guard screen.contains(point), !screen.isEmpty,
              size.width > 0, size.height > 0, display.width > 0, display.height > 0 else {
            return nil
        }
        let width = min(size.width, screen.width)
        let height = min(size.height, screen.height)
        let x = max(screen.minX, min(point.x - width / 2, screen.maxX - width))
        let y = max(screen.minY, min(point.y - height / 2, screen.maxY - height))
        frame = CGRect(x: x, y: y, width: width, height: height)
        cursor = CGPoint(x: (point.x - x) / width, y: (point.y - y) / height)

        let scaleX = display.width / screen.width
        let scaleY = display.height / screen.height
        sourceRect = CGRect(
            x: (x - screen.minX) * scaleX,
            y: (screen.maxY - frame.maxY) * scaleY,
            width: width * scaleX,
            height: height * scaleY
        )
    }

    /// ScreenCaptureKit accepts a source in display points and output in pixels.
    /// Preserve Retina detail with at most two pixels per AppKit point.
    func outputPixels(scale: CGFloat) -> CGSize {
        let native = scale.isFinite && scale >= 1 ? scale : 1
        let factor = min(native, 2 * frame.width / sourceRect.width, 2 * frame.height / sourceRect.height)
        return CGSize(width: max(1, (sourceRect.width * factor).rounded()),
                      height: max(1, (sourceRect.height * factor).rounded()))
    }

    func globalRect(_ box: CGRect) -> CGRect {
        CGRect(x: frame.minX + box.minX * frame.width,
               y: frame.minY + box.minY * frame.height,
               width: box.width * frame.width,
               height: box.height * frame.height)
    }

    func closestWord(in words: [TextRecognizer.RecognizedWord]) -> TextRecognizer.RecognizedWord? {
        // Measure the distance to a word's edges in screen points. A cursor
        // inside a long word should win even when another midpoint is nearer.
        func distance(_ box: CGRect) -> CGFloat {
            let dx = max(0, box.minX - cursor.x, cursor.x - box.maxX) * frame.width
            let dy = max(0, box.minY - cursor.y, cursor.y - box.maxY) * frame.height
            return dx * dx + dy * dy
        }
        return words.min { distance($0.boundingBox) < distance($1.boundingBox) }
    }
}
