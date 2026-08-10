import CoreGraphics

/// Ramer-Douglas-Peucker polygon simplification (the Swift equivalent of
/// `cv2.approxPolyDP`), plus the shoelace-formula area helper used throughout the
/// pipeline for region sizing and sort order.
enum PolygonSimplifier {
    /// Reduces a dense pixel-boundary trace to a small set of vertices that stays within
    /// `epsilon` pixels of the original outline. Implemented iteratively (explicit stack,
    /// not recursion) because raw traces from large regions can carry thousands of
    /// points and a naive recursive implementation could overflow the call stack on a
    /// pathological (near-straight, staircase-shaped) boundary.
    static func simplify(points: [CGPoint], epsilon: Double) -> [CGPoint] {
        guard points.count > 2, epsilon > 0 else { return points }

        let isClosed = points.first == points.last
        var working = points
        if isClosed { working.removeLast() }
        guard working.count > 2 else { return points }

        var keep = [Bool](repeating: false, count: working.count)
        keep[0] = true
        keep[working.count - 1] = true

        var stack: [(Int, Int)] = [(0, working.count - 1)]
        while let (lo, hi) = stack.popLast() {
            guard hi > lo + 1 else { continue }

            var maxDistance = 0.0
            var maxIndex = lo
            let start = working[lo]
            let end = working[hi]

            for i in (lo + 1)..<hi {
                let distance = perpendicularDistance(working[i], lineStart: start, lineEnd: end)
                if distance > maxDistance {
                    maxDistance = distance
                    maxIndex = i
                }
            }

            if maxDistance > epsilon {
                keep[maxIndex] = true
                stack.append((lo, maxIndex))
                stack.append((maxIndex, hi))
            }
        }

        var result = working.indices.filter { keep[$0] }.map { working[$0] }
        if isClosed, let first = result.first {
            result.append(first)
        }
        return result
    }

    private static func perpendicularDistance(_ point: CGPoint, lineStart: CGPoint, lineEnd: CGPoint) -> Double {
        let dx = Double(lineEnd.x - lineStart.x)
        let dy = Double(lineEnd.y - lineStart.y)
        let lengthSquared = dx * dx + dy * dy

        guard lengthSquared > 0 else {
            let ddx = Double(point.x - lineStart.x)
            let ddy = Double(point.y - lineStart.y)
            return (ddx * ddx + ddy * ddy).squareRoot()
        }

        let t = (Double(point.x - lineStart.x) * dx + Double(point.y - lineStart.y) * dy) / lengthSquared
        let clampedT = min(max(t, 0), 1)
        let projX = Double(lineStart.x) + clampedT * dx
        let projY = Double(lineStart.y) + clampedT * dy
        let ddx = Double(point.x) - projX
        let ddy = Double(point.y) - projY
        return (ddx * ddx + ddy * ddy).squareRoot()
    }

    /// Shoelace formula. Treats the polygon as an implicitly closed ring, which matches
    /// every polygon this pipeline produces (contour tracing always yields a loop).
    static func area(of polygon: [CGPoint]) -> Double {
        guard polygon.count > 2 else { return 0 }
        var sum = 0.0
        for i in 0..<polygon.count {
            let current = polygon[i]
            let next = polygon[(i + 1) % polygon.count]
            sum += Double(current.x) * Double(next.y) - Double(next.x) * Double(current.y)
        }
        return abs(sum) / 2.0
    }
}
