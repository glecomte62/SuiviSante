import XCTest
@testable import SuiviSante

private final class Counter: @unchecked Sendable {
    private let lock = NSLock(); private var n = 0
    func next() -> Int { lock.lock(); defer { lock.unlock() }; n += 1; return n }
}

private struct FakeModel: DocumentUnderstanding {
    var fail = false
    var cancel = false
    var failOnCall: Int?
    let calls = Counter()
    func extract(chunk: String, fileName: String, category: String) async throws -> ExtractedDocument {
        let n = calls.next()
        if cancel { throw CancellationError() }
        if failOnCall == n { throw NSError(domain: "fake", code: 2) }
        if fail { throw NSError(domain: "fake", code: 1) }
        var d = ExtractedDocument()
        d.events = [ExtractedEvent(kind: .surgery, date: PartialDate(year: 2005), title: "Appendicectomie")]
        d.summary = "Résumé fictif."
        return d
    }
}

final class DocumentAnalyzerTests: XCTestCase {
    private let text = "Docteur Jean Fictif\nCher confrère,\nLiège, le 03/03/2024\nAntécédents : appendicectomie en 2005."

    func testWithoutModelUsesRules() async throws {
        let out = try await DocumentAnalyzer(model: nil).analyze(text: text, fileName: "a.pdf", category: "GENERALISTE")
        XCTAssertEqual(out.engine, .rules)
        XCTAssertEqual(out.document.author?.name, "Jean Fictif")
    }

    func testModelCombinedWithRules() async throws {
        let out = try await DocumentAnalyzer(model: FakeModel()).analyze(text: text, fileName: "a.pdf", category: "GENERALISTE")
        XCTAssertEqual(out.engine, .apple)
        XCTAssertEqual(out.document.author?.name, "Jean Fictif")
        XCTAssertEqual(out.document.summary, "Résumé fictif.")
        XCTAssertTrue(out.document.events.contains { $0.kind == .surgery })
        XCTAssertTrue(out.document.events.contains { $0.kind == .consultation })
    }

    func testModelFailureFallsBack() async throws {
        let out = try await DocumentAnalyzer(model: FakeModel(fail: true)).analyze(text: text, fileName: "a.pdf", category: "X")
        XCTAssertEqual(out.engine, .rules)
        XCTAssertEqual(out.document.author?.name, "Jean Fictif")
    }

    func testRealAppleModel() async throws {
        try XCTSkipUnless(AppleModelAnalyzer.isAvailable, "Modèle d'Apple indisponible")
        let out = try await DocumentAnalyzer(model: AppleModelAnalyzer()).analyze(text: text, fileName: "a.pdf", category: "GENERALISTE")
        XCTAssertEqual(out.engine, .apple)
        XCTAssertTrue(out.document.events.contains { $0.date?.year == 2005 }, "\(out.document.events)")
    }

    func testCancellationPropagates() async {
        do {
            _ = try await DocumentAnalyzer(model: FakeModel(cancel: true)).analyze(text: text, fileName: "a.pdf", category: "X")
            XCTFail("CancellationError attendue")
        } catch { XCTAssertTrue(error is CancellationError) }
    }

    func testPartialFailureKeepsOtherChunks() async throws {
        let para = String(repeating: "Texte fictif sans intérêt. ", count: 100)   // ~2700 caractères
        let long = (0..<6).map { _ in para }.joined(separator: "\n\n")
        XCTAssertGreaterThanOrEqual(TextChunker.chunks(long).count, 3)
        let out = try await DocumentAnalyzer(model: FakeModel(failOnCall: 2)).analyze(text: long, fileName: "a.pdf", category: "X")
        XCTAssertEqual(out.engine, .rules)
        XCTAssertEqual(out.failedChunks, 1)
        XCTAssertTrue(out.document.events.contains { $0.kind == .surgery })
        XCTAssertEqual(out.document.summary, "Résumé fictif.")
    }

    func testFailedChunksZeroWhenAllGood() async throws {
        let a = try await DocumentAnalyzer(model: nil).analyze(text: text, fileName: "a.pdf", category: "X")
        XCTAssertEqual(a.failedChunks, 0)
        let b = try await DocumentAnalyzer(model: FakeModel()).analyze(text: text, fileName: "a.pdf", category: "X")
        XCTAssertEqual(b.failedChunks, 0)
    }

    func testGroundedDropsUnknownYears() {
        var d = ExtractedDocument()
        d.date = PartialDate(year: 1999)
        d.events = [ExtractedEvent(kind: .surgery, date: PartialDate(year: 2005), title: "A"),
                    ExtractedEvent(kind: .exam, date: PartialDate(year: 1987), title: "B")]
        d.followUps = [ExtractedFollowUp(reason: "C", date: PartialDate(year: 2031), afterDays: nil)]
        let g = AppleModelAnalyzer.grounded(d, in: "Opéré en 2005, contrôle le 12/04/2030.")
        XCTAssertNil(g.date)
        XCTAssertEqual(g.events.count, 2)
        XCTAssertEqual(g.events[0].date?.year, 2005)
        XCTAssertNil(g.events[1].date)
        XCTAssertEqual(g.followUps.count, 1)
        XCTAssertNil(g.followUps[0].date)
    }

    func testConvertCleansEmptyValues() {
        let g = GenDocument(
            kind: "Courrier", date: GenDate(year: 0, month: nil, day: nil),
            author: GenPractitioner(name: " \n ", specialty: "", address: "", phone: "", email: ""),
            otherPractitioners: [GenPractitioner(name: "\n", specialty: "", address: "", phone: "", email: "")],
            events: [GenEvent(kind: "Autre", date: nil, title: "Néant", detail: ""),
                     GenEvent(kind: "Opération", date: nil, title: "Appendicectomie", detail: "")],
            allergies: ["Néant", "  ", "Pénicilline"], medications: [], followUps: [], summary: "")
        let d = AppleModelAnalyzer.convert(g)
        XCTAssertNil(d.date)
        XCTAssertNil(d.author)
        XCTAssertTrue(d.otherPractitioners.isEmpty)
        XCTAssertEqual(d.events.map(\.title), ["Appendicectomie"])
        XCTAssertEqual(d.allergies, ["Pénicilline"])
    }
}
