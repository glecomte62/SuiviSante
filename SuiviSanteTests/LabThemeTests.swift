import XCTest
@testable import SuiviSante

final class LabThemeTests: XCTestCase {
    private func themes(_ name: String) -> [String] { LabTheme.themes(forMarkerKey: TextNormalizer.key(name)).map(\.id) }

    func testMembership() {
        XCTAssertEqual(themes("LDL-Chol. calculé (Formule)"), ["lipides"])
        XCTAssertEqual(themes("HDL-Cholestérol"), ["lipides"])
        XCTAssertEqual(themes("CRP"), ["inflammation"])
        XCTAssertEqual(themes("TSH"), ["thyroide"])
        XCTAssertEqual(themes("Débit filt. glom. (EKFC)"), ["reins"])
        XCTAssertEqual(themes("Gamma-GT"), ["foie"])
        XCTAssertEqual(themes("Hémoglobine glyquée"), ["glycemie"])
        XCTAssertTrue(themes("Hémoglobine").contains("fer"))
        XCTAssertTrue(themes("Vitamine B12").contains("vitamines"))
        XCTAssertTrue(themes("Plaquettes").contains("numeration"))
        XCTAssertEqual(themes("Facteur inconnu"), [])
    }
}

final class TrendEvaluatorTests: XCTestCase {
    func testHighBoundOnly() {
        let r = ReferenceRange(low: nil, high: 116)
        XCTAssertEqual(TrendEvaluator.direction(first: 169, last: 154, range: r), .improving)
        XCTAssertEqual(TrendEvaluator.direction(first: 150, last: 170, range: r), .worsening)
    }

    func testLowBoundOnly() {
        let r = ReferenceRange(low: 40, high: nil)
        XCTAssertEqual(TrendEvaluator.direction(first: 40, last: 50, range: r), .improving)
        XCTAssertEqual(TrendEvaluator.direction(first: 50, last: 40, range: r), .worsening)
    }

    func testInterval() {
        let r = ReferenceRange(low: 65, high: 175)
        XCTAssertEqual(TrendEvaluator.direction(first: 97, last: 45, range: r), .worsening)
        XCTAssertEqual(TrendEvaluator.direction(first: 45, last: 97, range: r), .improving)
        XCTAssertEqual(TrendEvaluator.direction(first: 100, last: 101, range: r), .stable)
        // Variation restée dans les normes : pas une dégradation.
        XCTAssertEqual(TrendEvaluator.direction(first: 80, last: 150, range: r), .stable)
        XCTAssertEqual(TrendEvaluator.direction(first: 150, last: 200, range: r), .worsening)
    }

    func testNoRange() {
        XCTAssertEqual(TrendEvaluator.direction(first: 1, last: 2, range: nil), .changed)
    }
}
