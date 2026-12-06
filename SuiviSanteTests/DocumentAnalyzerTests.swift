import XCTest
@testable import SuiviSante

private struct FakeModel: DocumentUnderstanding {
    var fail = false
    func extract(chunk: String, fileName: String, category: String) async throws -> ExtractedDocument {
        if fail { throw NSError(domain: "fake", code: 1) }
        var d = ExtractedDocument()
        d.events = [ExtractedEvent(kind: .surgery, date: PartialDate(year: 2005), title: "Appendicectomie")]
        d.summary = "Résumé fictif."
        return d
    }
}

final class DocumentAnalyzerTests: XCTestCase {
    private let text = "Docteur Jean Fictif\nCher confrère,\nLiège, le 03/03/2024\nAntécédents : appendicectomie en 2005."

    func testWithoutModelUsesRules() async {
        let out = await DocumentAnalyzer(model: nil).analyze(text: text, fileName: "a.pdf", category: "GENERALISTE")
        XCTAssertEqual(out.engine, .rules)
        XCTAssertEqual(out.document.author?.name, "Jean Fictif")
    }

    func testModelCombinedWithRules() async {
        let out = await DocumentAnalyzer(model: FakeModel()).analyze(text: text, fileName: "a.pdf", category: "GENERALISTE")
        XCTAssertEqual(out.engine, .apple)
        XCTAssertEqual(out.document.author?.name, "Jean Fictif")
        XCTAssertEqual(out.document.summary, "Résumé fictif.")
        XCTAssertTrue(out.document.events.contains { $0.kind == .surgery })
        XCTAssertTrue(out.document.events.contains { $0.kind == .consultation })
    }

    func testModelFailureFallsBack() async {
        let out = await DocumentAnalyzer(model: FakeModel(fail: true)).analyze(text: text, fileName: "a.pdf", category: "X")
        XCTAssertEqual(out.engine, .rules)
        XCTAssertEqual(out.document.author?.name, "Jean Fictif")
    }

    func testRealAppleModel() async throws {
        try XCTSkipUnless(AppleModelAnalyzer.isAvailable, "Modèle d'Apple indisponible")
        let out = await DocumentAnalyzer(model: AppleModelAnalyzer()).analyze(text: text, fileName: "a.pdf", category: "GENERALISTE")
        XCTAssertEqual(out.engine, .apple)
        XCTAssertTrue(out.document.events.contains { $0.date?.year == 2005 }, "\(out.document.events)")
    }
}
