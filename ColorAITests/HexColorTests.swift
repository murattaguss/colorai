import SwiftUI
import XCTest
@testable import ColorAI

final class HexColorTests: XCTestCase {
    func testValidSixDigitHexWithHash() {
        XCTAssertNotNil(Color(hex: "#FF0000"))
    }

    func testValidSixDigitHexWithoutHash() {
        XCTAssertNotNil(Color(hex: "00FF00"))
    }

    func testValidThreeDigitShorthandExpandsToMatchingSixDigitForm() {
        let shorthand = Color(hex: "#0F0")
        let expanded = Color(hex: "#00FF00")
        XCTAssertEqual(shorthand?.hexString, expanded?.hexString)
    }

    func testValidEightDigitHexWithAlphaIsAccepted() {
        XCTAssertNotNil(Color(hex: "#FF000080"))
    }

    func testInvalidHexWithNonHexCharactersReturnsNil() {
        XCTAssertNil(Color(hex: "#ZZZZZZ"))
    }

    func testInvalidHexWithWrongLengthReturnsNil() {
        XCTAssertNil(Color(hex: "#FF00"))
    }

    func testEmptyStringReturnsNil() {
        XCTAssertNil(Color(hex: ""))
    }

    func testRoundTripHexStringMatchesOriginalUppercased() {
        guard let color = Color(hex: "#3366CC") else {
            return XCTFail("expected a valid color")
        }
        XCTAssertEqual(color.hexString, "#3366CC")
    }

    func testWhitespaceIsTrimmedBeforeParsing() {
        XCTAssertNotNil(Color(hex: "  #123ABC  "))
    }

    func testLowercaseHexIsAccepted() {
        XCTAssertNotNil(Color(hex: "#abcdef"))
    }
}
