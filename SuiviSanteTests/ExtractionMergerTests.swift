import XCTest
@testable import SuiviSante

final class ExtractionMergerTests: XCTestCase {
    func testChunker() {
        let para = String(repeating: "a", count: 400)
        let text = Array(repeating: para, count: 10).joined(separator: "\n\n")
        let chunks = TextChunker.chunks(text, maxCharacters: 1000)
        XCTAssertTrue(chunks.allSatisfy { $0.count <= 1000 })
        XCTAssertEqual(chunks.joined().filter { $0 == "a" }.count, 4000)
        XCTAssertEqual(TextChunker.chunks(String(repeating: "b", count: 2500), maxCharacters: 1000).count, 3)
        XCTAssertEqual(TextChunker.chunks("   ", maxCharacters: 1000), [])
    }

    func testMergeChunks() {
        var a = ExtractedDocument()
        a.kind = .letter
        a.date = PartialDate(year: 2024, month: 3, day: 1)
        a.author = ExtractedPractitioner(name: "Jeanne Fictive")
        a.events = [ExtractedEvent(kind: .surgery, date: PartialDate(year: 2005), title: "Appendicectomie")]
        a.allergies = ["Pénicilline"]
        a.summary = "Courrier de suivi."
        var b = ExtractedDocument()
        b.events = [ExtractedEvent(kind: .surgery, date: PartialDate(year: 2005), title: "appendicectomie"),
                    ExtractedEvent(kind: .diagnosis, date: nil, title: "Hypertension")]
        b.allergies = ["penicilline", "Latex"]
        b.medications = [ExtractedMedication(name: "Amlor 5 mg")]
        let m = ExtractionMerger.mergeChunks([a, b])
        XCTAssertEqual(m.kind, .letter)
        XCTAssertEqual(m.author?.name, "Jeanne Fictive")
        XCTAssertEqual(m.events.map(\.title), ["Appendicectomie", "Hypertension"])
        XCTAssertEqual(m.allergies, ["Pénicilline", "Latex"])
        XCTAssertEqual(m.medications.count, 1)
        XCTAssertEqual(m.summary, "Courrier de suivi.")
    }

    func testCombineModelWithRules() {
        var model = ExtractedDocument()
        model.events = [ExtractedEvent(kind: .surgery, date: PartialDate(year: 2005), title: "Appendicectomie")]
        model.summary = "Résumé."
        var rules = ExtractedDocument()
        rules.kind = .letter
        rules.date = PartialDate(year: 2024, month: 3, day: 1)
        rules.author = ExtractedPractitioner(name: "Jean Fictif", phone: "04 000 00 00")
        rules.events = [ExtractedEvent(kind: .consultation, date: rules.date, title: "Consultation")]
        let c = ExtractionMerger.combine(model: model, rules: rules)
        XCTAssertEqual(c.kind, .letter)
        XCTAssertEqual(c.date, rules.date)
        XCTAssertEqual(c.author?.name, "Jean Fictif")
        XCTAssertEqual(c.summary, "Résumé.")
        // L'événement du document (règles) est ajouté car le modèle n'en a pas pour cette date.
        XCTAssertEqual(Set(c.events.map(\.kind)), [.surgery, .consultation])
    }

    func testCombineFillsEmptyAuthorFields() {
        var model = ExtractedDocument()
        model.author = ExtractedPractitioner(name: "Dr Jean Fictif", specialty: "Cardiologue")
        var rules = ExtractedDocument()
        rules.author = ExtractedPractitioner(name: "Jean Fictif", phone: "04 000 00 00")
        let c = ExtractionMerger.combine(model: model, rules: rules)
        XCTAssertEqual(c.author?.specialty, "Cardiologue")
        XCTAssertEqual(c.author?.phone, "04 000 00 00")
    }

    func testIgnoresEmptyNamesAndTitles() {
        var a = ExtractedDocument()
        a.author = ExtractedPractitioner(name: "")
        a.otherPractitioners = [ExtractedPractitioner(name: "Dr")]
        a.events = [ExtractedEvent(kind: .exam, date: nil, title: ""),
                    ExtractedEvent(kind: .exam, date: nil, title: "Échographie")]
        var b = ExtractedDocument()
        b.author = ExtractedPractitioner(name: "Jeanne Fictive")
        let m = ExtractionMerger.mergeChunks([a, b])
        XCTAssertEqual(m.author?.name, "Jeanne Fictive")
        XCTAssertTrue(m.otherPractitioners.isEmpty)
        XCTAssertEqual(m.events.map(\.title), ["Échographie"])
        // Un titre vide ne doit pas fusionner avec tout.
        XCTAssertFalse(ExtractionMerger.sameEvent(a.events[0], a.events[1]))

        var model = ExtractedDocument()
        model.author = ExtractedPractitioner(name: "")
        model.events = [ExtractedEvent(kind: .exam, date: nil, title: "")]
        var rules = ExtractedDocument()
        rules.author = ExtractedPractitioner(name: "Jean Fictif")
        let c = ExtractionMerger.combine(model: model, rules: rules)
        XCTAssertEqual(c.author?.name, "Jean Fictif")
        XCTAssertTrue(c.events.isEmpty)
    }
}
