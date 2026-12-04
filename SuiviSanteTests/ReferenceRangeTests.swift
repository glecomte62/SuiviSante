import XCTest
@testable import SuiviSante

final class ReferenceRangeTests: XCTestCase {
    func testParse() {
        XCTAssertEqual(ReferenceRange.parse("70 - 100"), ReferenceRange(low: 70, high: 100))
        XCTAssertEqual(ReferenceRange.parse("3.5-11"), ReferenceRange(low: 3.5, high: 11))
        XCTAssertEqual(ReferenceRange.parse("0,70 - 1,30"), ReferenceRange(low: 0.7, high: 1.3))
        XCTAssertEqual(ReferenceRange.parse("< 190"), ReferenceRange(low: nil, high: 190))
        XCTAssertEqual(ReferenceRange.parse("<15"), ReferenceRange(low: nil, high: 15))
        XCTAssertEqual(ReferenceRange.parse("<= 5"), ReferenceRange(low: nil, high: 5))
        XCTAssertEqual(ReferenceRange.parse("> 40"), ReferenceRange(low: 40, high: nil))
        XCTAssertEqual(ReferenceRange.parse(">=1"), ReferenceRange(low: 1, high: nil))
        XCTAssertNil(ReferenceRange.parse("abc"))
        XCTAssertNil(ReferenceRange.parse(""))
    }

    func testStatus() {
        let r = ReferenceRange(low: 70, high: 100)
        XCTAssertEqual(r.status(of: 101), .high)
        XCTAssertEqual(r.status(of: 69), .low)
        XCTAssertEqual(r.status(of: 100), .normal)
        XCTAssertEqual(ReferenceRange(low: 40, high: nil).status(of: 39), .low)
        XCTAssertEqual(ReferenceRange(low: nil, high: 5).status(of: 12.3), .high)
    }
}
