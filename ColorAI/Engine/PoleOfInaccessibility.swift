import CoreGraphics

/// Finds the "pole of inaccessibility" — the point deepest inside a shape, i.e. the
/// center of its largest inscribed circle — so a region's number label always lands
/// fully inside the shape, including inside narrow concave regions where a bounding-box
/// or centroid placement would land outside the polygon entirely.
///
/// Implemented with a two-pass chamfer distance transform (3/4 integer weights, the
/// classic Rosenfeld-Pfaltz/Borgefors approximation of true Euclidean distance-to-
/// boundary). This mirrors `cv2.distanceTransform` from the reference OpenCV pipeline
/// closely enough for label placement, at a fraction of the implementation cost of an
/// exact Euclidean transform.
enum PoleOfInaccessibility {
    static func find(mask: ComponentMask) -> CGPoint {
        guard mask.width > 0, mask.height > 0 else {
            return CGPoint(x: mask.originX, y: mask.originY)
        }

        let width = mask.width
        let height = mask.height
        let orthogonalCost: Int32 = 3
        let diagonalCost: Int32 = 4
        let infinity = Int32.max / 4

        var distance = [Int32](repeating: infinity, count: width * height)
        for y in 0..<height {
            for x in 0..<width where mask.contains(x: x, y: y) {
                if !mask.contains(x: x - 1, y: y) || !mask.contains(x: x + 1, y: y)
                    || !mask.contains(x: x, y: y - 1) || !mask.contains(x: x, y: y + 1) {
                    distance[y * width + x] = 0
                }
            }
        }

        for y in 0..<height {
            for x in 0..<width {
                guard mask.contains(x: x, y: y) else { continue }
                let index = y * width + x
                var best = distance[index]
                best = min(best, neighborDistance(distance, width, height, x - 1, y, orthogonalCost))
                best = min(best, neighborDistance(distance, width, height, x, y - 1, orthogonalCost))
                best = min(best, neighborDistance(distance, width, height, x - 1, y - 1, diagonalCost))
                best = min(best, neighborDistance(distance, width, height, x + 1, y - 1, diagonalCost))
                distance[index] = best
            }
        }

        for y in stride(from: height - 1, through: 0, by: -1) {
            for x in stride(from: width - 1, through: 0, by: -1) {
                guard mask.contains(x: x, y: y) else { continue }
                let index = y * width + x
                var best = distance[index]
                best = min(best, neighborDistance(distance, width, height, x + 1, y, orthogonalCost))
                best = min(best, neighborDistance(distance, width, height, x, y + 1, orthogonalCost))
                best = min(best, neighborDistance(distance, width, height, x + 1, y + 1, diagonalCost))
                best = min(best, neighborDistance(distance, width, height, x - 1, y + 1, diagonalCost))
                distance[index] = best
            }
        }

        var bestIndex = -1
        var bestValue: Int32 = -1
        for y in 0..<height {
            for x in 0..<width where mask.contains(x: x, y: y) {
                let value = distance[y * width + x]
                if value > bestValue {
                    bestValue = value
                    bestIndex = y * width + x
                }
            }
        }

        guard bestIndex >= 0 else {
            return CGPoint(x: mask.originX, y: mask.originY)
        }

        let bestX = bestIndex % width
        let bestY = bestIndex / width
        return CGPoint(x: mask.originX + bestX, y: mask.originY + bestY)
    }

    @inline(__always)
    private static func neighborDistance(_ distance: [Int32], _ width: Int, _ height: Int, _ x: Int, _ y: Int, _ cost: Int32) -> Int32 {
        guard x >= 0, x < width, y >= 0, y < height else { return Int32.max / 4 }
        let value = distance[y * width + x]
        guard value < Int32.max / 8 else { return Int32.max / 4 }
        return value + cost
    }
}
