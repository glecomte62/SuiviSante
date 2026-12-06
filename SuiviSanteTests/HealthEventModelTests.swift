import SwiftData
import XCTest
@testable import SuiviSante

@MainActor
final class HealthEventModelTests: XCTestCase {
    func testHealthEventDateAndKind() throws {
        let container = try ModelContainer(for: Schema(SchemaModels.all),
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let e = HealthEvent(kind: .surgery, date: PartialDate(year: 2005), title: "Appendicectomie")
        container.mainContext.insert(e)
        XCTAssertEqual(e.kind, .surgery)
        XCTAssertEqual(e.partialDate, PartialDate(year: 2005))
        e.partialDate = PartialDate(year: 2019, month: 3, day: 12)
        XCTAssertEqual(e.day, 12)
        e.partialDate = nil
        XCTAssertNil(e.year)
    }

    func testAnalysisStoresProposals() throws {
        let a = DocumentAnalysis(relativePath: "X/doc.pdf", fingerprint: "1-2", engine: .apple)
        let draft = EventDraft(kind: .exam, date: PartialDate(year: 2020), title: "IRM", summary: "", practitionerRef: nil)
        a.proposals = [Proposal(item: .event(draft))]
        XCTAssertEqual(a.proposals.count, 1)
        XCTAssertEqual(a.state, .pending)
        guard case .event(let back) = a.proposals[0].item else { return XCTFail() }
        XCTAssertEqual(back.title, "IRM")
        var doc = ExtractedDocument(); doc.summary = "Résumé"
        a.extracted = doc
        XCTAssertEqual(a.extracted?.summary, "Résumé")
    }

    func testDraftsDecodeTolerantly() throws {
        let json = #"{"ref":"p1","name":"Dr Test"}"#.data(using: .utf8)!
        let d = try JSONDecoder().decode(PractitionerDraft.self, from: json)
        XCTAssertEqual(d.name, "Dr Test")
        XCTAssertEqual(d.specialty, "")
        XCTAssertTrue(d.isNew)
        let t = try JSONDecoder().decode(TreatmentDraft.self, from: #"{"name":"X","start":0}"#.data(using: .utf8)!)
        XCTAssertEqual(t.dosage, "")
        let p = Proposal(item: .practitioner(d))
        let back = try JSONDecoder().decode(Proposal.self, from: JSONEncoder().encode(p))
        XCTAssertEqual(back, p)
    }
}
