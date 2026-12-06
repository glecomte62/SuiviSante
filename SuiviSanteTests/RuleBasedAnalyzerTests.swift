import XCTest
@testable import SuiviSante

final class RuleBasedAnalyzerTests: XCTestCase {
    func testSurgeryReport() {
        let text = """
        Clinique Imaginaire — Service de chirurgie
        Docteur Paul Exemple, chirurgien
        Tél. : 04 123 45 67 — p.exemple@example.org
        COMPTE RENDU OPÉRATOIRE
        Liège, le 12/03/2019
        Intervention : cholécystectomie par cœlioscopie.
        """
        let doc = RuleBasedAnalyzer.analyze(text: text, fileName: "cr.pdf", category: "ORTHOPEDIE")
        XCTAssertEqual(doc.kind, .surgeryReport)
        XCTAssertEqual(doc.date, PartialDate(year: 2019, month: 3, day: 12))
        XCTAssertEqual(doc.author?.name, "Paul Exemple")
        XCTAssertEqual(doc.author?.phone, "04 123 45 67")
        XCTAssertEqual(doc.author?.email, "p.exemple@example.org")
        XCTAssertEqual(doc.events.count, 1)
        XCTAssertEqual(doc.events.first?.kind, .surgery)
        XCTAssertEqual(doc.events.first?.date, doc.date)
    }

    func testPrescriptionUsesCategorySpecialtyAndFileDate() {
        let text = "Dr. Anne Modèle\nORDONNANCE\nParacétamol 1 g, 3 fois par jour."
        let doc = RuleBasedAnalyzer.analyze(text: text, fileName: "ordo 2022-01-05.pdf", category: "DERMATOLOGUE")
        XCTAssertEqual(doc.kind, .prescription)
        XCTAssertEqual(doc.author?.name, "Anne Modèle")
        XCTAssertEqual(doc.author?.specialty, "Dermatologue")
        XCTAssertEqual(doc.date, PartialDate(year: 2022, month: 1, day: 5))
    }

    func testCategoryHints() {
        XCTAssertEqual(RuleBasedAnalyzer.analyze(text: "Passage le 01/02/2020", fileName: "x.pdf", category: "URGENCES").kind, .emergency)
        let vac = RuleBasedAnalyzer.analyze(text: "Certificat le 01/02/2020", fileName: "x.pdf", category: "VACCINATIONS")
        XCTAssertEqual(vac.events.first?.kind, .vaccination)
    }

    func testNoDateNoAuthor() {
        let doc = RuleBasedAnalyzer.analyze(text: "Texte sans information.", fileName: "note.pdf", category: "DIVERS")
        XCTAssertNil(doc.date)
        XCTAssertNil(doc.author)
        XCTAssertEqual(doc.events.first?.kind, .other)
        XCTAssertNil(doc.events.first?.date)
    }
}
