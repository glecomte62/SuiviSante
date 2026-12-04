import XCTest
@testable import SuiviSante

final class TextNormalizerTests: XCTestCase {
    func testKey() {
        XCTAssertEqual(TextNormalizer.key("  Cholestérol  Total "), "cholesterol total")
        XCTAssertEqual(TextNormalizer.key("GOT/AST"), "got ast")
        XCTAssertEqual(TextNormalizer.key("Potassium (Sérum)"), "potassium serum")
        XCTAssertEqual(TextNormalizer.key("HDL-Cholestérol"), "hdl cholesterol")
    }

    func testNumberParsing() {
        XCTAssertEqual(NumberParsing.double("<1,2"), 1.2)
        XCTAssertEqual(NumberParsing.double("4.8"), 4.8)
        XCTAssertEqual(NumberParsing.double("> 60"), 60)
        XCTAssertNil(NumberParsing.double("abc"))
    }
}
