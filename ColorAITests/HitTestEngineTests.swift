import CoreGraphics
import XCTest
@testable import ColorAI

final class HitTestEngineTests: XCTestCase {
    private let square: [CGPoint] = [
        CGPoint(x: 0, y: 0),
        CGPoint(x: 10, y: 0),
        CGPoint(x: 10, y: 10),
        CGPoint(x: 0, y: 10)
    ]

    func testPointInsideSquareIsContained() {
        XCTAssertTrue(HitTestEngine.contains(point: CGPoint(x: 5, y: 5), polygon: square))
    }

    func testPointOutsideSquareIsNotContained() {
        XCTAssertFalse(HitTestEngine.contains(point: CGPoint(x: 15, y: 5), polygon: square))
    }

    func testPointOutsideOnNegativeAxisIsNotContained() {
        XCTAssertFalse(HitTestEngine.contains(point: CGPoint(x: -5, y: -5), polygon: square))
    }

    func testPointInsideConcavePolygonNotchIsExcluded() {
        // "C"-shaped concave polygon: a point in the notch must be excluded even though
        // it falls inside the shape's bounding box.
        let concave: [CGPoint] = [
            CGPoint(x: 0, y: 0),
            CGPoint(x: 10, y: 0),
            CGPoint(x: 10, y: 4),
            CGPoint(x: 4, y: 4),
            CGPoint(x: 4, y: 6),
            CGPoint(x: 10, y: 6),
            CGPoint(x: 10, y: 10),
            CGPoint(x: 0, y: 10)
        ]
        XCTAssertFalse(HitTestEngine.contains(point: CGPoint(x: 7, y: 5), polygon: concave))
        XCTAssertTrue(HitTestEngine.contains(point: CGPoint(x: 7, y: 2), polygon: concave))
    }

    func testDegeneratePolygonWithFewerThanThreePointsIsNeverContained() {
        let line = [CGPoint(x: 0, y: 0), CGPoint(x: 1, y: 1)]
        XCTAssertFalse(HitTestEngine.contains(point: CGPoint(x: 1, y: 1), polygon: line))
    }

    func testBoundingBoxComputesCorrectExtents() {
        let box = HitTestEngine.boundingBox(of: square)
        XCTAssertEqual(box, CGRect(x: 0, y: 0, width: 10, height: 10))
    }

    func testBoundingBoxOfEmptyPolygonIsZero() {
        XCTAssertEqual(HitTestEngine.boundingBox(of: []), .zero)
    }

    func testFirstRegionReturnsFirstMatchingRegionInArrayOrder() {
        struct StubRegion { let id: Int; let polygon: [CGPoint] }
        let overlapping = [
            StubRegion(id: 0, polygon: [CGPoint(x: 0, y: 0), CGPoint(x: 10, y: 0), CGPoint(x: 10, y: 10), CGPoint(x: 0, y: 10)]),
            StubRegion(id: 1, polygon: [CGPoint(x: 2, y: 2), CGPoint(x: 6, y: 2), CGPoint(x: 6, y: 6), CGPoint(x: 2, y: 6)])
        ]
        let hit = HitTestEngine.firstRegion(at: CGPoint(x: 4, y: 4), in: overlapping) { $0.polygon }
        XCTAssertEqual(hit?.id, 0)
    }

    func testFirstRegionReturnsNilWhenNoRegionContainsPoint() {
        struct StubRegion { let id: Int; let polygon: [CGPoint] }
        let regions = [StubRegion(id: 0, polygon: square)]
        let hit = HitTestEngine.firstRegion(at: CGPoint(x: 50, y: 50), in: regions) { $0.polygon }
        XCTAssertNil(hit)
    }
}
