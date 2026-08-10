import CoreGraphics
import Foundation

/// The zero-cost, on-device photo-to-puzzle pipeline: downscale, bilateral smoothing,
/// LAB k-means color quantization, morphological cleanup, connected-component region
/// extraction, boundary tracing, Douglas-Peucker simplification, and pole-of-
/// inaccessibility label placement. No network access and no paid API calls are made
/// anywhere in this type — it is safe to run unconditionally, which is what lets the app
/// default to a zero-operational-cost architecture instead of gating every generation
/// behind a metered backend call.
public actor ImageQuantizationEngine {
    public struct Configuration: Sendable {
        public var maxDimension: Int
        public var colorCount: Int
        public var minRegionAreaFraction: Double
        public var polygonSimplificationEpsilon: Double
        public var smoothingRadius: Int
        public var smoothingIterations: Int

        public init(
            maxDimension: Int = 768,
            colorCount: Int = 12,
            minRegionAreaFraction: Double = 0.00035,
            polygonSimplificationEpsilon: Double = 1.25,
            smoothingRadius: Int = 2,
            smoothingIterations: Int = 2
        ) {
            self.maxDimension = maxDimension
            self.colorCount = colorCount
            self.minRegionAreaFraction = minRegionAreaFraction
            self.polygonSimplificationEpsilon = polygonSimplificationEpsilon
            self.smoothingRadius = smoothingRadius
            self.smoothingIterations = smoothingIterations
        }

        public static let standard = Configuration()

        /// Fewer, larger regions — friendlier for a first-time or younger player.
        public static let relaxed = Configuration(maxDimension: 640, colorCount: 8, minRegionAreaFraction: 0.0009, polygonSimplificationEpsilon: 1.75)

        /// More, smaller regions — higher fidelity to the source photo for experienced players.
        public static let detailed = Configuration(maxDimension: 960, colorCount: 18, minRegionAreaFraction: 0.00018, polygonSimplificationEpsilon: 0.9)
    }

    public enum QuantizationError: Error, LocalizedError, Sendable {
        case invalidImage
        case emptyResult

        public var errorDescription: String? {
            switch self {
            case .invalidImage:
                return "The selected photo could not be read for processing."
            case .emptyResult:
                return "No paintable regions could be generated from this photo. Try a photo with more distinct color areas."
            }
        }
    }

    private let configuration: Configuration

    public init(configuration: Configuration = .standard) {
        self.configuration = configuration
    }

    public func generatePuzzle(from cgImage: CGImage) async throws -> PuzzleDTO {
        guard let sourceBuffer = RGBAPixelBuffer(cgImage: cgImage, maxDimension: configuration.maxDimension) else {
            throw QuantizationError.invalidImage
        }

        let smoothed = BilateralSmoother.smooth(
            sourceBuffer,
            radius: configuration.smoothingRadius,
            iterations: configuration.smoothingIterations
        )

        let labPixels = ColorSpaceConversion.labPixels(from: smoothed)
        let (rawAssignments, centroids) = KMeansQuantizer.quantize(labPixels: labPixels, k: configuration.colorCount)

        let opened = MorphologyFilter.open(
            colorIndices: rawAssignments,
            width: smoothed.width,
            height: smoothed.height,
            colorCount: centroids.count
        )

        var components = ComponentLabeler.label(colorIndices: opened, width: smoothed.width, height: smoothed.height)

        let totalPixels = smoothed.width * smoothed.height
        let minPixels = max(24, Int(Double(totalPixels) * configuration.minRegionAreaFraction))

        let mergedColorIndices = RegionMerger.mergeSmallComponents(
            components: components,
            colorIndices: opened,
            width: smoothed.width,
            height: smoothed.height,
            minPixels: minPixels
        )
        components = ComponentLabeler.label(colorIndices: mergedColorIndices, width: smoothed.width, height: smoothed.height)

        var regions: [RegionDTO] = []
        regions.reserveCapacity(components.componentColorIndex.count)

        for componentId in 0..<components.componentColorIndex.count {
            guard components.componentPixelCount[componentId] >= minPixels else { continue }

            let mask = ComponentMask(components: components, componentId: componentId)
            guard let rawContour = ContourTracer.trace(mask: mask) else { continue }

            let simplified = PolygonSimplifier.simplify(points: rawContour, epsilon: configuration.polygonSimplificationEpsilon)
            guard simplified.count >= 4 else { continue } // 3 vertices + closing point

            let area = PolygonSimplifier.area(of: simplified)
            guard area > 0 else { continue }

            let labelPoint = PoleOfInaccessibility.find(mask: mask)

            regions.append(
                RegionDTO(
                    id: regions.count,
                    colorIndex: components.componentColorIndex[componentId],
                    polygon: simplified.map { PointDTO(cgPoint: $0) },
                    labelPosition: PointDTO(cgPoint: labelPoint),
                    area: area
                )
            )
        }

        guard !regions.isEmpty else { throw QuantizationError.emptyResult }

        // Smallest-area-first: HitTestEngine walks this array in order, so smaller
        // (often nested/foreground) regions win a tap over the larger region behind them.
        regions.sort { $0.area < $1.area }
        regions = regions.enumerated().map { index, region in
            RegionDTO(id: index, colorIndex: region.colorIndex, polygon: region.polygon, labelPosition: region.labelPosition, area: region.area)
        }

        let palette = centroids.enumerated().map { index, lab in
            ColorPaletteDTO(index: index, hexCode: ColorSpaceConversion.hexString(from: lab))
        }

        return PuzzleDTO(width: smoothed.width, height: smoothed.height, palette: palette, regions: regions)
    }
}
