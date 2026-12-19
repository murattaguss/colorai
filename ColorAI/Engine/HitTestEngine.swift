import CoreGraphics

/// Finds which region a tap hits. Only pure functions, no state.
public enum HitTestEngine {

    /// Point-in-polygon test with ray casting (even-odd rule).
    public static func contains(point: CGPoint, polygon: [CGPoint]) -> Bool {
        guard polygon.count > 2 else { return false }
        var isInside = false
        var j = polygon.count - 1

        for i in 0..<polygon.count {
            let pi = polygon[i]
            let pj = polygon[j]

            if (pi.y > point.y) != (pj.y > point.y) &&
                (point.x < (pj.x - pi.x) * (point.y - pi.y) / (pj.y - pi.y) + pi.x) {
                isInside.toggle()
            }
            j = i
        }
        return isInside
    }

    /// Bounding box, used as a quick check before the ray cast.
    public static func boundingBox(of polygon: [CGPoint]) -> CGRect {
        guard var minX = polygon.first?.x else { return .zero }
        var maxX = minX
        var minY = polygon.first!.y
        var maxY = minY

        for point in polygon {
            minX = min(minX, point.x)
            maxX = max(maxX, point.x)
            minY = min(minY, point.y)
            maxY = max(maxY, point.y)
        }
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    /// Returns the first region that contains the point. Regions are sorted by area, so smaller
    /// ones win.
    public static func firstRegion<Region>(
        at point: CGPoint,
        in regions: [Region],
        polygon: (Region) -> [CGPoint]
    ) -> Region? {
        for region in regions {
            let poly = polygon(region)
            let box = boundingBox(of: poly)
            guard box.insetBy(dx: -0.5, dy: -0.5).contains(point) else { continue }
            if contains(point: point, polygon: poly) {
                return region
            }
        }
        return nil
    }
}
