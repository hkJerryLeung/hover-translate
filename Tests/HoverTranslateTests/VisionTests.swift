import CoreGraphics
import CoreText
import XCTest
@testable import HoverTranslate

final class VisionTests: XCTestCase {
    func testVisionFindsRepeatedTextInTwoDifferentPlaces() async throws {
        // Exercise the platform OCR on a generated fixture, without capturing a screen.
        let width = 900, height = 160
        let context = try XCTUnwrap(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let text = NSAttributedString(string: "HELLO HELLO", attributes: [
            .init(kCTFontAttributeName as String): CTFontCreateWithName("Helvetica-Bold" as CFString, 92, nil),
            .init(kCTForegroundColorAttributeName as String): CGColor(gray: 0, alpha: 1)
        ])
        context.textPosition = CGPoint(x: 70, y: 48)
        CTLineDraw(CTLineCreateWithAttributedString(text), context)
        let image = try XCTUnwrap(context.makeImage())
        let words = try await TextRecognizer().recognizeWords(in: image)
            .filter { $0.word.uppercased() == "HELLO" }
            .sorted { $0.boundingBox.minX < $1.boundingBox.minX }
        XCTAssertEqual(words.count, 2)
        let first = try XCTUnwrap(words.first)
        let second = try XCTUnwrap(words.last)
        XCTAssertLessThan(first.boundingBox.midX, second.boundingBox.midX)
    }

    func testVisionReadsTraditionalChineseBetweenEnglishControls() async throws {
        let context = try XCTUnwrap(CGContext(
            data: nil, width: 800, height: 240, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.setFillColor(CGColor(gray: 0.14, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 800, height: 240))
        for (word, y, name) in [("Transform", 174.0, "HelveticaNeue"),
                                ("關鍵影格", 120.0, "PingFangTC-Regular"),
                                ("Opacity", 66.0, "HelveticaNeue")] {
            let font = CTFontCreateWithName(name as CFString, 24, nil)
            let text = NSAttributedString(string: word, attributes: [
                .init(kCTFontAttributeName as String): font,
                .init(kCTForegroundColorAttributeName as String): CGColor(gray: 0.93, alpha: 1)
            ])
            let line = CTLineCreateWithAttributedString(text)
            let width = CTLineGetTypographicBounds(line, nil, nil, nil)
            context.textPosition = CGPoint(x: 400 - width / 2, y: y - CTFontGetCapHeight(font) * 0.48)
            CTLineDraw(line, context)
        }
        let image = try XCTUnwrap(context.makeImage())
        let words = try await TextRecognizer().recognizeWords(in: image)
        let screen = CGRect(x: 0, y: 0, width: 400, height: 120)
        let center = CGPoint(x: 200, y: 60)
        let region = try XCTUnwrap(CaptureRegion(around: center, size: screen.size, screen: screen, display: screen.size))
        let closest = try XCTUnwrap(region.closestWord(in: words))
        XCTAssertEqual(closest.word, "關鍵影格")
        XCTAssertTrue(region.globalRect(closest.boundingBox).contains(center))
    }
}
