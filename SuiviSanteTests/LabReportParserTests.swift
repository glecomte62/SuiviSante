import XCTest
@testable import SuiviSante

/// Compte-rendu entièrement fictif reproduisant la mise en page du texte extrait par PDFKit.
private let sample = """
Laboratoire Exemple de Biologie
Agrément n° 00000000000
PREVISUALISATION
Patient
DUPONT, JEAN
Docteur Martin Alice
Nos références: XX 0000 0000 (0000000000)
Prélevé le 03/02/25 à 08:10 - Reçu le 03/02/25 à 08:15
Complet du 04/02/25 à 12:00
Page 1 / 2
Nom Résultat Unité Valeurs de référence Antériorités
BIOCHIMIE
Index d'hémolyse 1 1 (01/09/24)
Index H >= 1 :
- Interférence positive sur LDH.
Métabolisme glucidique
Glycémie 95 mg/dL 70 - 100 . 88 (01/09/24)
Critères OMS pour une glycémie à jeun (= au moins 8h de jeûne):
- Comprise entre 100 et 125 mg/dL: Hyperglycémie modérée.
Ionogramme et fonction rénale
Sodium 140 mmol/L 136 - 145 .
DFG 90 mL/min/1.73
m2 > 60 85 (01/09/24)
Bilan lipidique
Cholestérol total 230 mg/dL < 190 . 240 (01/09/24)
LDL calculé (Test-
155 mg/dL < 116 . 160 (01/09/24)
Formule)
Cibles thérapeutiques selon le risque: < 130 (modéré); < 100 (élevé) ou
HEMATOLOGIE
Globules blancs 6,50 103/mm3 3.5-11 . 6.10 (01/09/24)
SEROLOGIE
Facteur rhumatoïde 10 UI/ml <15 .
Ac-CCP <1.2 U/ml <5.3 .
Validé par VAL
"""

final class LabReportParserTests: XCTestCase {
    private var report: ParsedLabReport!

    override func setUp() { report = LabReportParser.parse(sample) }

    private func row(_ name: String) -> ParsedRow? { report.rows.first { $0.name == name } }

    private func date(_ d: Int, _ m: Int, _ y: Int) -> Date {
        Calendar(identifier: .gregorian).date(from: DateComponents(year: y, month: m, day: d))!
    }

    func testHeader() {
        XCTAssertEqual(report.date, date(3, 2, 2025))
        XCTAssertEqual(report.laboratory, "Laboratoire Exemple de Biologie")
    }

    func testRowCount() {
        XCTAssertEqual(report.rows.map(\.name), [
            "Glycémie", "Sodium", "DFG", "Cholestérol total", "LDL calculé (Test-Formule)",
            "Globules blancs", "Facteur rhumatoïde", "Ac-CCP",
        ])
    }

    func testSimpleRow() throws {
        let r = try XCTUnwrap(row("Glycémie"))
        XCTAssertEqual(r.value, 95)
        XCTAssertEqual(r.unit, "mg/dL")
        XCTAssertEqual(r.referenceText, "70 - 100")
        XCTAssertEqual(r.category, "Métabolisme glucidique")
        XCTAssertEqual(r.previous?.value, 88)
        XCTAssertEqual(r.previous?.date, date(1, 9, 2024))
    }

    func testRowWithoutPrevious() throws {
        let r = try XCTUnwrap(row("Sodium"))
        XCTAssertEqual(r.value, 140)
        XCTAssertNil(r.previous)
    }

    func testSplitUnit() throws {
        let r = try XCTUnwrap(row("DFG"))
        XCTAssertEqual(r.unit, "mL/min/1.73 m2")
        XCTAssertEqual(r.referenceText, "> 60")
        XCTAssertEqual(r.previous?.value, 85)
    }

    func testSplitName() throws {
        let r = try XCTUnwrap(row("LDL calculé (Test-Formule)"))
        XCTAssertEqual(r.value, 155)
        XCTAssertEqual(r.referenceText, "< 116")
        XCTAssertEqual(r.previous?.value, 160)
        XCTAssertEqual(r.category, "Bilan lipidique")
    }

    func testCommaAndCompactRanges() throws {
        let gb = try XCTUnwrap(row("Globules blancs"))
        XCTAssertEqual(gb.value, 6.5)
        XCTAssertEqual(gb.referenceText, "3.5-11")
        XCTAssertEqual(try XCTUnwrap(row("Facteur rhumatoïde")).referenceText, "<15")
        let ccp = try XCTUnwrap(row("Ac-CCP"))
        XCTAssertEqual(ccp.valueText, "<1.2")
        XCTAssertEqual(ccp.value, 1.2)
        XCTAssertEqual(ccp.unit, "U/ml")
        XCTAssertEqual(ccp.referenceText, "<5.3")
    }

    func testEmptyText() {
        let r = LabReportParser.parse("")
        XCTAssertNil(r.date)
        XCTAssertTrue(r.rows.isEmpty)
    }
}
