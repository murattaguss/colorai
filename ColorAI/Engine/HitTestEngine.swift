import CoreGraphics

/// Stateless geometry engine used to resolve a screen/canvas tap into the puzzle region
/// underneath it. Pure functions only, so it is trivially safe to call from any thread
/// (the canvas view calls it on the main actor during gesture handling).
public enum HitTestEngine {

    /// Ray-casting point-in-polygon test (even-odd rule). O(n) in the polygon's vertex
    /// count; called once per candidate region per tap, so callers should pre-filter with
    /// `boundingBox` before invoking this for large region sets.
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

    /// Axis-aligned bounding box of a polygon, used as a cheap rejection test before the
    /// full ray cast.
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

    /// Finds the topmost region (by array order, which the generator emits in ascending
    /// area order so small regions naturally win ties) whose polygon contains `point`.
    /// Bounding-box pre-check keeps this fast enough for 60 FPS tap handling even with
    /// several hundred regions on screen.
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
