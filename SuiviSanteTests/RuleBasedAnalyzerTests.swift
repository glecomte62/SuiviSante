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

    func testGastroCategorySpecialty() {
        let text = "Dr. Anne Modèle\nORDONNANCE\nParacétamol 1 g, 3 fois par jour."
        let doc = RuleBasedAnalyzer.analyze(text: text, fileName: "ordo 2022-01-05.pdf", category: "GASTROLOGIE")
        XCTAssertEqual(doc.author?.specialty, "Gastro-entérologue")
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

    private func run(_ text: String, category: String = "DIVERS") -> ExtractedDocument {
        RuleBasedAnalyzer.analyze(text: text, fileName: "x.pdf", category: category)
    }

    func testPhoneValidation() {
        XCTAssertNil(run("Dr Paul Exemple\nBruxelles le 05/03/2024").author?.phone.nilIfEmpty)
        XCTAssertNil(run("Dr Paul Exemple\nIBAN BE68 5390 0754 7034").author?.phone.nilIfEmpty)
        XCTAssertNil(run("Dr Paul Exemple\nBCE 0123.456.789").author?.phone.nilIfEmpty)
        XCTAssertEqual(run("Dr Paul Exemple\nTél 0475 12 34 56").author?.phone, "0475 12 34 56")
        XCTAssertEqual(run("Dr Paul Exemple\nFax 02 123 45 67\nTél 02 765 43 21").author?.phone, "02 765 43 21")
    }

    func testAuthorSelection() {
        XCTAssertEqual(run("Cher Docteur Paul Exemple,\nbla\nDocteur Anne Modèle").author?.name, "Anne Modèle")
        XCTAssertEqual(run("Prof. Dr Jeanne Fictive").author?.name, "Jeanne Fictive")
        XCTAssertEqual(run("Dr J. Exemple").author?.name, "J. Exemple")
        XCTAssertEqual(run("Dr Marie de Fictif").author?.name, "Marie de Fictif")
        XCTAssertEqual(run("Dr Paul Exemple Cardiologue").author?.name, "Paul Exemple")
        XCTAssertEqual(run("DOCTEUR PAUL EXEMPLE").author?.name, "PAUL EXEMPLE")
        XCTAssertEqual(run("Adressé par le Dr Luc Autre\nDr Anne Modèle").author?.name, "Anne Modèle")
    }

    func testKeywordsWholeWordsAndTiers() {
        XCTAssertNotEqual(run("Le patient confirme son rendez-vous.").kind, .examResult)
        XCTAssertNotEqual(run("Service des urgences\nCompte rendu de consultation").kind, .emergency)
        let long = "Consultation de suivi. " + String(repeating: "Texte neutre. ", count: 40) + "hospitalisation en 2019"
        XCTAssertEqual(run(long).kind, .consultationReport)
    }

    func testCategoryBeatsWeakKeywords() {
        XCTAssertEqual(run("Consultation aux urgences", category: "URGENCES").kind, .emergency)
    }

    func testSpecialtyNearAuthor() {
        let doc = run("Dr Paul Exemple, cardiologue", category: "DERMATOLOGUE")
        XCTAssertEqual(doc.author?.specialty, "Cardiologue")
    }

    func testBirthDateIgnored() {
        let doc = run("Patient né le 12/03/1960\nBruxelles, le 05/04/2024")
        XCTAssertEqual(doc.date, PartialDate(year: 2024, month: 4, day: 5))
    }

    func testWrittenByIsNotRecipient() {
        XCTAssertEqual(run("Compte rendu rédigé par le Dr Anne Modèle").author?.name, "Anne Modèle")
        XCTAssertEqual(run("Adressé par le Dr Luc Autre\r\nDr Anne Modèle").author?.name, "Anne Modèle")
    }

    func testPhoneRejectsEmbeddedDate() {
        XCTAssertNil(run("Dr Paul Exemple\nLe 05/03/2024 14:30").author?.phone.nilIfEmpty)
        XCTAssertNil(run("Dr Paul Exemple\nLe 05/03/24 14:30").author?.phone.nilIfEmpty)
        XCTAssertEqual(run("Dr Paul Exemple\nTél 02.12.34.56.78").author?.phone, "02.12.34.56.78")
    }

    func testSpecialtyInsideNameLine() {
        XCTAssertEqual(run("Dr Paul Exemple Cardiologue").author?.specialty, "Cardiologue")
    }

    func testBirthFilterIsPrecise() {
        XCTAssertEqual(run("il ne le tolère pas, le 05/04/2024").date, PartialDate(year: 2024, month: 4, day: 5))
        XCTAssertEqual(run("Née le 01/01/1980\nDDN 02/02/1980\nLe 05/04/2024").date,
                       PartialDate(year: 2024, month: 4, day: 5))
    }

    func testProfessorWithoutDoctorAndCategories() {
        XCTAssertEqual(run("Professeur Jeanne Fictive").author?.name, "Jeanne Fictive")
        XCTAssertEqual(run("Prof. Luc Fictif").author?.name, "Luc Fictif")
        XCTAssertEqual(run("Dr Paul Exemple", category: "ORTHODONTIE").author?.specialty, "Orthodontiste")
        XCTAssertEqual(run("Dr Paul Exemple", category: "ORTHOPHONISTE").author?.specialty, "Orthophoniste")
        XCTAssertEqual(run("Dr Paul Exemple", category: "ORL").author?.specialty, "ORL")
        XCTAssertEqual(run("Dr Paul Exemple", category: "WORLD").author?.specialty, "")
        XCTAssertEqual(run("Dr Paul Exemple médecin").author?.name, "Paul Exemple")
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
