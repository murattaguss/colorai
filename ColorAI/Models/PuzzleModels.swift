import Foundation
import SwiftUI

/// A single 2D point on the puzzle's coordinate plane, expressed in image pixel space.
public struct PointDTO: Codable, Sendable, Hashable {
    public let x: Double
    public let y: Double

    public var cgPoint: CGPoint { CGPoint(x: x, y: y) }

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    public init(cgPoint: CGPoint) {
        self.x = Double(cgPoint.x)
        self.y = Double(cgPoint.y)
    }
}

/// A single fillable region of the puzzle: a closed polygon that must be painted with
/// the color identified by `colorIndex`.
public struct RegionDTO: Codable, Identifiable, Sendable, Hashable {
    public let id: Int
    public let colorIndex: Int
    public let polygon: [PointDTO]
    public let labelPosition: PointDTO
    public let area: Double

    enum CodingKeys: String, CodingKey {
        case id
        case colorIndex = "color_index"
        case polygon
        case labelPosition = "label_position"
        case area
    }

    public init(id: Int, colorIndex: Int, polygon: [PointDTO], labelPosition: PointDTO, area: Double) {
        self.id = id
        self.colorIndex = colorIndex
        self.polygon = polygon
        self.labelPosition = labelPosition
        self.area = area
    }

    /// Cached CGPoint polygon, computed once per access site by the caller for hot paths.
    public var cgPolygon: [CGPoint] {
        polygon.map(\.cgPoint)
    }
}

/// One swatch of the puzzle's overall palette. `index` is the stable identity referenced
/// by every `RegionDTO.colorIndex` and by the palette selector UI.
public struct ColorPaletteDTO: Codable, Identifiable, Sendable, Hashable {
    public let index: Int
    public let hexCode: String

    enum CodingKeys: String, CodingKey {
        case index
        case hexCode = "hex_code"
    }

    public init(index: Int, hexCode: String) {
        self.index = index
        self.hexCode = hexCode
    }

    public var id: Int { index }

    public var color: Color {
        Color(hex: hexCode) ?? .gray
    }
}

/// The full generated puzzle: a rasterized canvas size, its color palette, and every
/// region that must be colored to complete the artwork.
public struct PuzzleDTO: Codable, Sendable, Hashable {
    public let width: Int
    public let height: Int
    public let palette: [ColorPaletteDTO]
    public let regions: [RegionDTO]

    public init(width: Int, height: Int, palette: [ColorPaletteDTO], regions: [RegionDTO]) {
        self.width = width
        self.height = height
        self.palette = palette
        self.regions = regions
    }

    public var size: CGSize { CGSize(width: width, height: height) }

    /// Regions grouped by color index, precomputed for O(1) palette-progress lookups.
    public func regions(forColorIndex colorIndex: Int) -> [RegionDTO] {
        regions.filter { $0.colorIndex == colorIndex }
    }

    public var totalArea: Double {
        regions.reduce(0) { $0 + $1.area }
    }
}
