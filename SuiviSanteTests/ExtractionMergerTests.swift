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

    // MARK: - Revue : événements, dates, initiales, découpage

    private func ev(_ k: HealthEventKind, _ d: PartialDate?, _ title: String, _ detail: String = "") -> ExtractedEvent {
        ExtractedEvent(kind: k, date: d, title: title, detail: detail)
    }

    func testSameEventWholeTokens() {
        let d = PartialDate(year: 2024, month: 3, day: 1)
        XCTAssertFalse(ExtractionMerger.sameEvent(ev(.exam, d, "IRM genou droit"), ev(.exam, d, "IRM genou gauche")))
        XCTAssertTrue(ExtractionMerger.sameEvent(ev(.exam, d, "IRM"), ev(.exam, d, "IRM du genou")))
        XCTAssertFalse(ExtractionMerger.sameEvent(ev(.consultation, PartialDate(year: 2023), "Consultation"),
                                                  ev(.consultation, PartialDate(year: 2024), "Consultation de suivi")))
        // Pas de sous-chaîne : « irm » n'est pas dans « firmware »
        XCTAssertFalse(ExtractionMerger.sameEvent(ev(.exam, d, "IRM"), ev(.exam, d, "Confirmation")))
        XCTAssertFalse(ExtractionMerger.sameEvent(ev(.exam, nil, "IRM"), ev(.exam, d, "IRM")))
        XCTAssertTrue(ExtractionMerger.sameEvent(ev(.exam, nil, "IRM"), ev(.exam, d, "IRM"), allowNilDate: true))
    }

    func testMergeChunksKeepsPreciseDateAndLongerDetail() {
        var a = ExtractedDocument()
        a.events = [ev(.exam, PartialDate(year: 2024, month: 3, day: 1), "IRM du genou", "court")]
        var b = ExtractedDocument()
        b.events = [ev(.exam, nil, "IRM du genou", "détail plus long")]
        var m = ExtractionMerger.mergeChunks([a, b])
        XCTAssertEqual(m.events.count, 1)
        XCTAssertEqual(m.events[0].date, PartialDate(year: 2024, month: 3, day: 1))
        XCTAssertEqual(m.events[0].detail, "détail plus long")
        m = ExtractionMerger.mergeChunks([b, a])
        XCTAssertEqual(m.events.count, 1)
        XCTAssertEqual(m.events[0].date, PartialDate(year: 2024, month: 3, day: 1))
    }

    func testCombineUpgradesDateOfDuplicate() {
        var model = ExtractedDocument()
        model.events = [ev(.consultation, PartialDate(year: 2024), "Consultation")]
        var rules = ExtractedDocument()
        rules.events = [ev(.consultation, PartialDate(year: 2024, month: 3, day: 1), "Consultation")]
        var c = ExtractionMerger.combine(model: model, rules: rules)
        XCTAssertEqual(c.events.count, 1)
        XCTAssertEqual(c.events[0].date, PartialDate(year: 2024, month: 3, day: 1))

        model.events = [ev(.consultation, nil, "Consultation")]
        c = ExtractionMerger.combine(model: model, rules: rules)
        XCTAssertEqual(c.events.count, 1)
        XCTAssertEqual(c.events[0].date, PartialDate(year: 2024, month: 3, day: 1))
    }

    func testPractitionerKeyAndInitials() {
        XCTAssertTrue(ExtractionMerger.samePractitioner("J. Martin", "Jean Martin"))
        XCTAssertFalse(ExtractionMerger.samePractitioner("Martin", "Jean Martin"))
        XCTAssertTrue(ExtractionMerger.samePractitioner("Dr Jean Martin", "Martin Jean"))
        XCTAssertTrue(ExtractionMerger.practitionerKey("Jean M. Dupont").contains("m"))
        XCTAssertFalse(ExtractionMerger.practitionerKey("Dr Docteure Jean Martin").contains("dr"))
        XCTAssertFalse(ExtractionMerger.samePractitioner("Paul Martin", "Jean Martin"))
    }

    func testCombineKeepsLongerNameAndRemovesAuthorFromOthers() {
        var model = ExtractedDocument()
        model.author = ExtractedPractitioner(name: "Jean Martin")
        model.otherPractitioners = [ExtractedPractitioner(name: "Dr J. Martin"), ExtractedPractitioner(name: "Paul Fictif")]
        var rules = ExtractedDocument()
        rules.author = ExtractedPractitioner(name: "J. Martin")
        let c = ExtractionMerger.combine(model: model, rules: rules)
        XCTAssertEqual(c.author?.name, "Jean Martin")
        XCTAssertEqual(c.otherPractitioners.map(\.name), ["Paul Fictif"])

        var a = ExtractedDocument()
        a.author = ExtractedPractitioner(name: "Jean Martin")
        var b = ExtractedDocument()
        b.otherPractitioners = [ExtractedPractitioner(name: "J. Martin"), ExtractedPractitioner(name: "Paul Fictif")]
        XCTAssertEqual(ExtractionMerger.mergeChunks([a, b]).otherPractitioners.map(\.name), ["Paul Fictif"])
    }

    func testChunkerLinesAndCRLF() {
        let line = String(repeating: "x", count: 79) + "."
        let text = Array(repeating: line, count: 187).joined(separator: "\n")
        let chunks = TextChunker.chunks(text, maxCharacters: 1000)
        XCTAssertTrue(chunks.allSatisfy { $0.count <= 1000 })
        XCTAssertTrue(chunks.allSatisfy { $0.hasSuffix(line) && $0.hasPrefix(line) })
        XCTAssertEqual(chunks.joined().filter { $0 == "x" }.count, 187 * 79)
        XCTAssertEqual(TextChunker.chunks(text.replacingOccurrences(of: "\n", with: "\r\n"), maxCharacters: 1000), chunks)
        XCTAssertEqual(TextChunker.defaultMax, 4500)
    }

    func testChunkerSplitsSentencesThenWords() {
        let sentence = String(repeating: "mot ", count: 20) + "fin."
        let text = Array(repeating: sentence, count: 10).joined(separator: " ")
        let chunks = TextChunker.chunks(text, maxCharacters: 200)
        XCTAssertTrue(chunks.allSatisfy { $0.count <= 200 && $0.hasSuffix("fin.") })
    }

    func testMedicationsAndFollowUpsDedup() {
        var a = ExtractedDocument()
        a.medications = [ExtractedMedication(name: "Amlor", dosage: "5 mg")]
        a.followUps = [ExtractedFollowUp(reason: "Contrôle", date: PartialDate(year: 2025, month: 1, day: 10), afterDays: nil)]
        var b = ExtractedDocument()
        b.medications = [ExtractedMedication(name: "Amlor", dosage: "10 mg"), ExtractedMedication(name: "amlor", dosage: "5 mg")]
        b.followUps = [ExtractedFollowUp(reason: "controle", date: nil, afterDays: 30),
                       ExtractedFollowUp(reason: "Contrôle", date: PartialDate(year: 2026), afterDays: nil)]
        let m = ExtractionMerger.mergeChunks([a, b])
        XCTAssertEqual(m.medications.count, 2)
        XCTAssertEqual(m.followUps.count, 2)
    }
}
