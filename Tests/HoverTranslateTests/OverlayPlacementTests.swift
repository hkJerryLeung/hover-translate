import XCTest
@testable import HoverTranslate

final class OverlayPlacementTests: XCTestCase {
    func testVisibleAtCornersAndAcrossTheMenuBarDockAndScreenSeams() throws {
        let screens = [
            CGRect(x: 0, y: 41, width: 1512, height: 909),
            CGRect(x: -1920, y: 170, width: 1850, height: 1024),
            CGRect(x: -63, y: -900, width: 1300, height: 869),
            CGRect(x: 247, y: 1050, width: 3840, height: 2056),
            CGRect(x: 1000, y: -314, width: 280, height: 210),
            CGRect(x: 233, y: 681, width: 160, height: 90)
        ]
        // Include points in the menu bar or Dock on the chosen display.
        for screen in screens {
            for x in [-5, 0, 6, 70, screen.width / 2, screen.width - 10, screen.width, screen.width + 1] {
                for y in [-30, 0, 3, 24, screen.height / 2, screen.height - 22, screen.height, screen.height + 12] {
                    let point = CGPoint(x: screen.minX + x, y: screen.minY + y)
                    let placement = try XCTUnwrap(OverlayPlacement(near: point, visibleFrame: screen))
                    for input in [CGSize(width: 174, height: 64), CGSize(width: 400, height: 101),
                                  CGSize(width: 410, height: 4032), CGSize(width: 1400, height: 775.7)] {
                        let frame = placement.frame(fitting: input)
                        XCTAssertTrue(screen.contains(frame), "\(frame) outside \(screen) at \(point)")
                        XCTAssertFalse(frame.isEmpty)
                        XCTAssertFalse(frame.contains(point), "\(frame) covers \(point)")
                        XCTAssertLessThanOrEqual(frame.width, 420)
                        XCTAssertLessThanOrEqual(frame.height, 360)
                    }
                }
            }
        }
    }

    func testExpandingNearTopLeftStaysBelowPointer() throws {
        let frame = CGRect(x: -1920, y: 1080, width: 1920, height: 1024)
        let point = CGPoint(x: frame.minX + 43, y: frame.maxY - 100)
        let placement = try XCTUnwrap(OverlayPlacement(near: point, visibleFrame: frame))
        let loading = placement.frame(fitting: CGSize(width: 190, height: 74))
        let result = placement.frame(fitting: CGSize(width: 420, height: 500))
        XCTAssertLessThan(loading.maxY, point.y)
        XCTAssertEqual(loading.maxY, result.maxY)
        XCTAssertEqual(loading.minX, result.minX)
    }

    func testRejectsMissingOrInvalidDisplay() {
        XCTAssertNil(OverlayPlacement(near: .zero, visibleFrame: .zero))
        XCTAssertNil(OverlayPlacement(near: .zero, visibleFrame: .infinite))
        XCTAssertNil(OverlayPlacement(near: .zero, visibleFrame: .null))
        XCTAssertNil(OverlayPlacement(near: CGPoint(x: CGFloat.nan, y: 0), visibleFrame: CGRect(x: 0, y: 0, width: 300, height: 200)))
    }
}
