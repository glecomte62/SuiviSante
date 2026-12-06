import XCTest
@testable import SuiviSante

final class PartialDateTests: XCTestCase {
    func testPrecisionAndDisplay() {
        XCTAssertEqual(PartialDate(year: 2005)!.display, "2005")
        XCTAssertEqual(PartialDate(year: 2019, month: 3)!.display, "mars 2019")
        XCTAssertEqual(PartialDate(year: 2019, month: 3, day: 12)!.display, "12 mars 2019")
        XCTAssertEqual(PartialDate(year: 2019, month: 3, day: 12)!.precision, .day)
        XCTAssertNil(PartialDate(year: 1700))
        XCTAssertNil(PartialDate(year: 2019, month: 13))
        XCTAssertNil(PartialDate(year: 2019, month: 2, day: 30))
    }

    func testDayWithoutMonthIsDropped() {
        XCTAssertEqual(PartialDate(year: 2019, month: nil, day: 4)!.precision, .year)
    }

    func testOrderingAndMatching() {
        let y = PartialDate(year: 2019)!, m = PartialDate(year: 2019, month: 3)!, d = PartialDate(year: 2019, month: 3, day: 12)!
        XCTAssertTrue(PartialDate(year: 2005)! < y)
        XCTAssertTrue(y.matches(d))
        XCTAssertTrue(m.matches(d))
        XCTAssertFalse(PartialDate(year: 2019, month: 4)!.matches(d))
    }

    func testParseText() {
        let text = "Liège, le 12/03/2019. Antécédents : appendicectomie en 2005, fracture en mars 2011, revu le 1er février 2020."
        XCTAssertEqual(PartialDate.all(in: text), [
            PartialDate(year: 2019, month: 3, day: 12)!, PartialDate(year: 2005)!,
            PartialDate(year: 2011, month: 3)!, PartialDate(year: 2020, month: 2, day: 1)!,
        ])
        XCTAssertEqual(PartialDate.first(in: "Bruxelles, 4 août 2023"), PartialDate(year: 2023, month: 8, day: 4))
        XCTAssertNil(PartialDate.first(in: "Aucune date ici, code 12345."))
    }

    func testFromFileName() {
        XCTAssertEqual(PartialDate.fromFileName("CR 2021-06-15 consultation.pdf"), PartialDate(year: 2021, month: 6, day: 15))
        XCTAssertEqual(PartialDate.fromFileName("scan_15-06-2021.pdf"), PartialDate(year: 2021, month: 6, day: 15))
        XCTAssertEqual(PartialDate.fromFileName("IMG20210615.jpg"), PartialDate(year: 2021, month: 6, day: 15))
        XCTAssertNil(PartialDate.fromFileName("ordonnance.pdf"))
    }

    func testDateConversion() {
        let d = PartialDate(year: 2019, month: 3, day: 12)!
        XCTAssertEqual(PartialDate(date: d.sortDate), d)
        XCTAssertNotNil(d.exactDate)
        XCTAssertNil(PartialDate(year: 2019)!.exactDate)
    }

    func testRobustness() {
        XCTAssertEqual(PartialDate.all(in: "Le 31/02/2019"), [])
        XCTAssertEqual(PartialDate.all(in: "le 12 mars 2019"), [PartialDate(year: 2019, month: 3, day: 12)!])
        XCTAssertEqual(PartialDate.first(in: "Examen du 2019-03-12"), PartialDate(year: 2019, month: 3, day: 12))
        XCTAssertEqual(PartialDate.first(in: "AOÛT 2020"), PartialDate(year: 2020, month: 8))
        XCTAssertEqual(PartialDate.all(in: "en ２０１９ et ２０１９年 12/０３/2019"), [])
        XCTAssertEqual(PartialDate.fromFileName("scan_２０２１-０６-１５.pdf"), nil)
    }

    func testDecodingValidates() throws {
        let bad = Data(#"{"year":2019,"month":13}"#.utf8)
        XCTAssertThrowsError(try JSONDecoder().decode(PartialDate.self, from: bad))
        let dayOnly = Data(#"{"year":2019,"day":4}"#.utf8)
        XCTAssertThrowsError(try JSONDecoder().decode(PartialDate.self, from: dayOnly))
        let d = PartialDate(year: 2019, month: 3, day: 12)!
        XCTAssertEqual(try JSONDecoder().decode(PartialDate.self, from: JSONEncoder().encode(d)), d)
    }
}
