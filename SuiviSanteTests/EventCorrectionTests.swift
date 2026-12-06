import SwiftData
import XCTest
@testable import SuiviSante

@MainActor
final class EventCorrectionTests: XCTestCase {
    private var container: ModelContainer!
    private var context: ModelContext { container.mainContext }
    private let path = "CHIRURGIE/compte-rendu.pdf"
    private let now = PartialDate(year: 2026, month: 12, day: 6)!.sortDate

    override func setUp() async throws {
        container = try ModelContainer(for: Schema(SchemaModels.all),
                                       configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    }

    private func makeEvent(origin: String = HealthEvent.detectedOrigin, path: String? = nil,
                           year: Int? = 2005) throws -> HealthEvent {
        let e = HealthEvent(kind: .surgery, date: year.flatMap { PartialDate(year: $0) }, title: "Appendicectomie")
        e.origin = origin
        e.documentPath = path ?? self.path
        context.insert(e)
        try context.save()
        return e
    }

    private func extracted(year: Int) -> ExtractedDocument {
        var d = ExtractedDocument()
        d.kind = .letter
        d.events = [ExtractedEvent(kind: .surgery, date: PartialDate(year: year), title: "Appendicectomie")]
        return d
    }

    private func snapshot(path: String? = nil) -> ProposalMatcher.Existing {
        let q = AnalysisQueue()
        return q.existingSnapshot(context, catalog: nil, documentPath: path ?? self.path)
    }

    private func eventDrafts(_ p: [Proposal]) -> [(Proposal, EventDraft)] {
        p.compactMap { if case .event(let d) = $0.item { ($0, d) } else { nil } }
    }

    func testChangedDateProposesCorrection() throws {
        let old = try makeEvent()
        let p = ProposalMatcher.proposals(for: extracted(year: 2008), category: "CHIRURGIE", existing: snapshot(), now: now)
        let events = eventDrafts(p)
        XCTAssertEqual(events.count, 1)
        XCTAssertTrue(events[0].0.selected)
        XCTAssertEqual(events[0].1.replacesEventID, old.persistentModelID)
        XCTAssertEqual(events[0].1.previousDate, PartialDate(year: 2005))
    }

    func testApplyingCorrectionKeepsSingleEvent() throws {
        _ = try makeEvent()
        let p = ProposalMatcher.proposals(for: extracted(year: 2008), category: "CHIRURGIE", existing: snapshot(), now: now)
        let a = DocumentAnalysis(relativePath: path, fingerprint: "1", engine: .rules)
        a.proposals = p
        context.insert(a)
        try ProposalApplier.apply(a, in: context)
        let all = try context.fetch(FetchDescriptor<HealthEvent>())
        XCTAssertEqual(all.count, 1)
        XCTAssertEqual(all[0].partialDate, PartialDate(year: 2008))
        XCTAssertTrue(all[0].isDetected)
    }

    func testSameDateStillSkipped() throws {
        _ = try makeEvent()
        let p = ProposalMatcher.proposals(for: extracted(year: 2005), category: "CHIRURGIE", existing: snapshot(), now: now)
        XCTAssertTrue(eventDrafts(p).isEmpty)
    }

    func testMissingDateIsCompleted() throws {
        _ = try makeEvent(year: nil)
        let p = ProposalMatcher.proposals(for: extracted(year: 2008), category: "CHIRURGIE", existing: snapshot(), now: now)
        let events = eventDrafts(p)
        XCTAssertEqual(events.count, 1)
        XCTAssertNotNil(events[0].1.replacesEventID)
        XCTAssertNil(events[0].1.previousDate)
    }

    func testManualEventNeverReplaced() throws {
        _ = try makeEvent(origin: HealthEvent.manualOrigin)
        let p = ProposalMatcher.proposals(for: extracted(year: 2008), category: "CHIRURGIE", existing: snapshot(), now: now)
        let events = eventDrafts(p)
        XCTAssertEqual(events.count, 1)
        XCTAssertNil(events[0].1.replacesEventID)
    }

    func testEventOfAnotherDocumentNeverReplaced() throws {
        _ = try makeEvent(path: "CHIRURGIE/autre.pdf")
        let p = ProposalMatcher.proposals(for: extracted(year: 2008), category: "CHIRURGIE", existing: snapshot(), now: now)
        let events = eventDrafts(p)
        XCTAssertEqual(events.count, 1)
        XCTAssertNil(events[0].1.replacesEventID)
    }

    func testOldDraftJSONStillDecodes() throws {
        let json = #"{"kind":"surgery","title":"Appendicectomie","summary":"x"}"#
        let d = try JSONDecoder().decode(EventDraft.self, from: Data(json.utf8))
        XCTAssertNil(d.replacesEventID)
        XCTAssertNil(d.previousDate)
        XCTAssertEqual(d.title, "Appendicectomie")
    }

    func testDraftRoundTripKeepsReplacement() throws {
        let e = try makeEvent()
        let d = EventDraft(kind: .surgery, date: PartialDate(year: 2008), title: "A", summary: "",
                           practitionerRef: nil, replacesEventID: e.persistentModelID, previousDate: PartialDate(year: 2005))
        let back = try JSONDecoder().decode(EventDraft.self, from: JSONEncoder().encode(d))
        XCTAssertEqual(back.replacesEventID, e.persistentModelID)
        XCTAssertEqual(back.previousDate, PartialDate(year: 2005))
    }

    private func detected(_ title: String, year: Int) throws -> HealthEvent {
        let e = HealthEvent(kind: .consultation, date: PartialDate(year: year), title: title)
        e.origin = HealthEvent.detectedOrigin
        e.documentPath = path
        context.insert(e)
        try context.save()
        return e
    }

    private func two(_ x: Int, _ y: Int) -> ExtractedDocument {
        var d = ExtractedDocument()
        d.kind = .letter
        d.events = [ExtractedEvent(kind: .consultation, date: PartialDate(year: x), title: "Consultation de contrôle"),
                    ExtractedEvent(kind: .consultation, date: PartialDate(year: y), title: "Consultation pré-opératoire")]
        return d
    }

    func testOnlyTheChangedSiblingIsCorrected() throws {
        let x = try detected("Consultation de contrôle", year: 2001)
        let y = try detected("Consultation pré-opératoire", year: 2002)
        let p = ProposalMatcher.proposals(for: two(2001, 2003), category: "CHIRURGIE", existing: snapshot(), now: now)
        let events = eventDrafts(p)
        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(events[0].1.replacesEventID, y.persistentModelID)
        XCTAssertEqual(events[0].1.previousDate, PartialDate(year: 2002))
        let a = DocumentAnalysis(relativePath: path, fingerprint: "1", engine: .rules)
        a.proposals = p
        context.insert(a)
        try ProposalApplier.apply(a, in: context)
        XCTAssertEqual(x.partialDate, PartialDate(year: 2001))
        XCTAssertEqual(y.partialDate, PartialDate(year: 2003))
        XCTAssertEqual(try context.fetch(FetchDescriptor<HealthEvent>()).count, 2)
    }

    func testAmbiguousCandidatesGiveNewEvent() throws {
        _ = try detected("Consultation de contrôle", year: 2001)
        _ = try detected("Consultation de contrôle", year: 2002)
        var d = ExtractedDocument()
        d.kind = .letter
        d.events = [ExtractedEvent(kind: .consultation, date: PartialDate(year: 2007), title: "Consultation de contrôle")]
        let events = eventDrafts(ProposalMatcher.proposals(for: d, category: "CHIRURGIE", existing: snapshot(), now: now))
        XCTAssertEqual(events.count, 1)
        XCTAssertNil(events[0].1.replacesEventID)
    }

    func testEditingDetectedEventMakesItManual() throws {
        let e = try detected("Consultation de contrôle", year: 2001)
        e.applyEdit(kind: .consultation, title: "Consultation de contrôle", date: PartialDate(year: 2001))
        XCTAssertTrue(e.isDetected)
        e.applyEdit(kind: .consultation, title: "Consultation de contrôle", date: PartialDate(year: 2004))
        XCTAssertFalse(e.isDetected)
    }
}
