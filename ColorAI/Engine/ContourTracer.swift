import CoreGraphics

/// Traces the outer boundary of a ComponentMask along pixel edges, so neighboring regions share
/// the same edges with no gaps.
enum ContourTracer {
    private struct Corner: Hashable {
        var x: Int
        var y: Int
    }

    /// Returns nil for an empty mask. If the region has a hole, only the outer boundary is
    /// returned; the hole is a separate region with its own contour.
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
