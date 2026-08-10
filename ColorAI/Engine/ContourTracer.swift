import CoreGraphics

/// Traces the outer boundary of a `ComponentMask` as a closed polygon of pixel-grid
/// corners (crack/edge tracing, not center-point Moore tracing — this keeps adjacent
/// regions' outlines aligned to shared pixel edges with no visible gaps or overlaps).
enum ContourTracer {
    private struct Corner: Hashable {
        var x: Int
        var y: Int
    }

    /// Returns `nil` if the mask has no boundary edges (an empty mask). If the shape has
    /// a hole (an annulus, e.g. a donut-shaped region), the inner loop is discarded and
    /// only the outer boundary — the one enclosing the largest area — is returned; the
    /// hole's own interior is a separate, differently colored component with its own
    /// contour, so it still renders correctly on top.
    static func trace(mask: ComponentMask) -> [CGPoint]? {
        guard mask.width > 0, mask.height > 0 else { return nil }

        var nextCorner: [Corner: Corner] = [:]
        nextCorner.reserveCapacity(mask.width * mask.height / 2 + 4)

        for y in 0..<mask.height {
            for x in 0..<mask.width where mask.contains(x: x, y: y) {
                if !mask.contains(x: x, y: y - 1) {
                    nextCorner[Corner(x: x, y: y)] = Corner(x: x + 1, y: y)
                }
                if !mask.contains(x: x + 1, y: y) {
                    nextCorner[Corner(x: x + 1, y: y)] = Corner(x: x + 1, y: y + 1)
                }
                if !mask.contains(x: x, y: y + 1) {
                    nextCorner[Corner(x: x + 1, y: y + 1)] = Corner(x: x, y: y + 1)
                }
                if !mask.contains(x: x - 1, y: y) {
                    nextCorner[Corner(x: x, y: y + 1)] = Corner(x: x, y: y)
                }
            }
        }
        guard !nextCorner.isEmpty else { return nil }

        var visited: Set<Corner> = []
        visited.reserveCapacity(nextCorner.count)
        var bestLoop: [CGPoint] = []
        var bestArea = 0.0

        for startCorner in nextCorner.keys {
            guard !visited.contains(startCorner) else { continue }

            var loop: [CGPoint] = []
            var current = startCorner
            var steps = 0
            let maxSteps = nextCorner.count + 1

            while true {
                visited.insert(current)
                loop.append(CGPoint(x: mask.originX + current.x, y: mask.originY + current.y))
                guard let next = nextCorner[current] else { break }
                steps += 1
                if next == startCorner || steps > maxSteps { break }
                current = next
            }

            guard loop.count >= 3 else { continue }
            let loopArea = PolygonSimplifier.area(of: loop)
            if loopArea > bestArea {
                bestArea = loopArea
                bestLoop = loop
            }
        }

        guard bestLoop.count >= 3 else { return nil }
        bestLoop.append(bestLoop[0])
        return bestLoop
    }
}
