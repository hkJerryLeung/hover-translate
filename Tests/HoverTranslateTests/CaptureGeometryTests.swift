import XCTest
@testable import HoverTranslate

final class CaptureGeometryTests: XCTestCase {
    private let screen = CGRect(x: -1920, y: 170, width: 1920, height: 1080)
    private let size = CGSize(width: 400, height: 120)

    func testClampedRegionKeepsTrueCursorNearEveryCorner() throws {
        let display = CGSize(width: 3840, height: 2160)
        for (point, expected, cursor) in [
            (CGPoint(x: -1910, y: 1244), CGRect(x: 0, y: 0, width: 800, height: 240), CGPoint(x: 0.025, y: 0.95)),
            (CGPoint(x: -10, y: 1244), CGRect(x: 3040, y: 0, width: 800, height: 240), CGPoint(x: 0.975, y: 0.95)),
            (CGPoint(x: -1910, y: 176), CGRect(x: 0, y: 1920, width: 800, height: 240), CGPoint(x: 0.025, y: 0.05)),
            (CGPoint(x: -10, y: 176), CGRect(x: 3040, y: 1920, width: 800, height: 240), CGPoint(x: 0.975, y: 0.05)),
            (CGPoint(x: -960, y: 710), CGRect(x: 1520, y: 960, width: 800, height: 240), CGPoint(x: 0.5, y: 0.5))
        ] {
            let region = try XCTUnwrap(CaptureRegion(around: point, size: size, screen: screen, display: display))
            XCTAssertEqual(region.sourceRect, expected)
            XCTAssertEqual(region.cursor.x, cursor.x, accuracy: 0.0001)
            XCTAssertEqual(region.cursor.y, cursor.y, accuracy: 0.0001)
            let global = region.globalRect(CGRect(origin: region.cursor, size: .zero))
            XCTAssertEqual(global.origin.x, point.x, accuracy: 0.001)
            XCTAssertEqual(global.origin.y, point.y, accuracy: 0.001)
        }
    }

    func testSmallDisplayAndInvalidOrOutOfBoundsInput() throws {
        let tiny = CGRect(x: 10, y: -70, width: 200, height: 70)
        let region = try XCTUnwrap(CaptureRegion(around: CGPoint(x: 25, y: -35), size: size, screen: tiny, display: tiny.size))
        XCTAssertEqual(region.sourceRect, CGRect(origin: .zero, size: tiny.size))
        XCTAssertEqual(region.globalRect(CGRect(x: 0, y: 0, width: 1, height: 1)), tiny)
        XCTAssertNil(CaptureRegion(around: .zero, size: size, screen: tiny, display: tiny.size))
        XCTAssertNil(CaptureRegion(around: CGPoint(x: 25, y: -35), size: .zero, screen: tiny, display: tiny.size))
        XCTAssertNil(CaptureRegion(around: CGPoint(x: 25, y: -35), size: size, screen: tiny, display: .zero))
    }

    func testRepeatedWordsReferToTheirOwnSourceRanges() {
        let text = "  zoom\tzoom ✂️  zoom\n鏡頭 鏡頭 "
        let parts = TextRecognizer.wordRanges(in: text)
        XCTAssertEqual(parts.map { String(text[$0]) }, ["zoom", "zoom", "✂️", "zoom", "鏡頭", "鏡頭"])
        XCTAssertEqual(parts.map { text.distance(from: text.startIndex, to: $0.lowerBound) }, [2, 7, 12, 15, 20, 23])
    }

    func testChoosesTheBoxUnderCursorInsteadOfImageCentre() throws {
        let region = try XCTUnwrap(CaptureRegion(around: CGPoint(x: -1910, y: 1244), size: size, screen: screen, display: screen.size))
        let words: [TextRecognizer.RecognizedWord] = [
            .init(word: "middle", confidence: 1, boundingBox: CGRect(x: 0.4, y: 0.4, width: 0.2, height: 0.2)),
            .init(word: "neighbour", confidence: 1, boundingBox: CGRect(x: 0, y: 0.75, width: 0.06, height: 0.12)),
            .init(word: "under-cursor", confidence: 1, boundingBox: CGRect(x: 0, y: 0.9, width: 0.35, height: 0.1))
        ]
        XCTAssertEqual(region.closestWord(in: words)?.word, "under-cursor")
        XCTAssertNil(region.closestWord(in: []))
    }

    func testRetinaAddsDetailWithoutChangingTheSampledAreaOrDoublingTwice() throws {
        let point = CGPoint(x: -91, y: 1190)
        let region = try XCTUnwrap(CaptureRegion(around: point, size: size, screen: screen, display: screen.size))
        XCTAssertEqual(region.outputPixels(scale: 1), size)
        XCTAssertEqual(region.outputPixels(scale: 1.5), CGSize(width: 600, height: 180))
        XCTAssertEqual(region.outputPixels(scale: 2), CGSize(width: 800, height: 240))
        XCTAssertEqual(region.outputPixels(scale: 4), CGSize(width: 800, height: 240))
        XCTAssertEqual(region.outputPixels(scale: .nan), size)
        XCTAssertEqual(region.outputPixels(scale: 0), size)
        let scaled = try XCTUnwrap(CaptureRegion(around: point, size: size, screen: screen,
                                                display: CGSize(width: 3840, height: 2160)))
        XCTAssertEqual(scaled.outputPixels(scale: 2), CGSize(width: 800, height: 240))
        XCTAssertEqual(region.cursor, scaled.cursor)
        let box = CGRect(x: 0.3, y: 0.5, width: 0.17, height: 0.2)
        XCTAssertEqual(region.globalRect(box), scaled.globalRect(box))
    }
}
