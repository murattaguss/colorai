import XCTest
@testable import ColorAI

final class PuzzleSerializationTests: XCTestCase {
    private let sampleJSON = """
    {
        "width": 100,
        "height": 200,
        "palette": [
            { "index": 0, "hex_code": "#FF0000" },
            { "index": 1, "hex_code": "#00FF00" }
        ],
        "regions": [
            {
                "id": 0,
                "color_index": 0,
                "polygon": [ { "x": 0, "y": 0 }, { "x": 10, "y": 0 }, { "x": 10, "y": 10 }, { "x": 0, "y": 10 } ],
                "label_position": { "x": 5, "y": 5 },
                "area": 100.0
            }
        ]
    }
    """.data(using: .utf8)!

    func testDecodesSnakeCaseKeysIntoCamelCaseProperties() throws {
        let puzzle = try JSONDecoder().decode(PuzzleDTO.self, from: sampleJSON)
        XCTAssertEqual(puzzle.width, 100)
        XCTAssertEqual(puzzle.height, 200)
        XCTAssertEqual(puzzle.palette.count, 2)
        XCTAssertEqual(puzzle.regions.count, 1)
        XCTAssertEqual(puzzle.regions[0].colorIndex, 0)
        XCTAssertEqual(puzzle.regions[0].labelPosition.x, 5)
        XCTAssertEqual(puzzle.regions[0].area, 100.0)
    }

    func testEncodeThenDecodeRoundTripsExactly() throws {
        let original = try JSONDecoder().decode(PuzzleDTO.self, from: sampleJSON)
        let encoded = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(PuzzleDTO.self, from: encoded)
        XCTAssertEqual(original, decoded)
    }

    func testMalformedJSONThrows() {
        let malformed = "{ not valid json".data(using: .utf8)!
        XCTAssertThrowsError(try JSONDecoder().decode(PuzzleDTO.self, from: malformed))
    }

    func testMissingRequiredFieldThrows() {
        let missingWidth = """
        { "height": 10, "palette": [], "regions": [] }
        """.data(using: .utf8)!
        XCTAssertThrowsError(try JSONDecoder().decode(PuzzleDTO.self, from: missingWidth))
    }

    func testColorPaletteDTOIdentityMatchesIndex() throws {
        let puzzle = try JSONDecoder().decode(PuzzleDTO.self, from: sampleJSON)
        XCTAssertEqual(puzzle.palette[1].id, puzzle.palette[1].index)
    }

    func testRegionsForColorIndexFiltersCorrectly() throws {
        let puzzle = try JSONDecoder().decode(PuzzleDTO.self, from: sampleJSON)
        XCTAssertEqual(puzzle.regions(forColorIndex: 0).count, 1)
        XCTAssertEqual(puzzle.regions(forColorIndex: 1).count, 0)
    }

    func testTotalAreaSumsAllRegions() throws {
        let puzzle = try JSONDecoder().decode(PuzzleDTO.self, from: sampleJSON)
        XCTAssertEqual(puzzle.totalArea, 100.0)
    }

    func testCGPointConversionPreservesCoordinates() {
        let point = PointDTO(x: 3.5, y: 7.25)
        XCTAssertEqual(point.cgPoint.x, 3.5)
        XCTAssertEqual(point.cgPoint.y, 7.25)
    }
}
