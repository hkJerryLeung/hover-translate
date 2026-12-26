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
}
