import SwiftData
import XCTest
@testable import SuiviSante

@MainActor
final class ProposalApplierTests: XCTestCase {
    private var container: ModelContainer!
    private var context: ModelContext { container.mainContext }

    override func setUp() async throws {
        container = try ModelContainer(for: Schema(SchemaModels.all),
                                       configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    }

    private func analysis(_ items: [Proposal.Item], selected: Bool = true) -> DocumentAnalysis {
        let a = DocumentAnalysis(relativePath: "GENERALISTE/doc.pdf", fingerprint: "1", engine: .apple)
        a.proposals = items.map { Proposal(selected: selected, item: $0) }
        var doc = ExtractedDocument(); doc.date = PartialDate(year: 2024, month: 3, day: 1)
        a.extracted = doc
        context.insert(a)
        return a
    }

    func testNewPractitionerReusedByAllItems() throws {
        let start = PartialDate(year: 2024, month: 3, day: 1)!.sortDate
        let a = analysis([
            .practitioner(PractitionerDraft(ref: "author", name: "Jeanne Fictive", specialty: "Cardiologue")),
            .event(EventDraft(kind: .consultation, date: PartialDate(year: 2024, month: 3, day: 1), title: "Consultation",
                              summary: "Résumé", practitionerRef: "author")),
            .treatment(TreatmentDraft(name: "Fictif 5 mg", start: start, durationDays: 30, practitionerRef: "author")),
            .reminder(ReminderDraft(title: "Contrôle", due: start, practitionerRef: "author")),
            .appointment(AppointmentDraft(reason: "Écho", date: start, practitionerRef: "author")),
        ])
        try ProposalApplier.apply(a, in: context)
        let ps = try context.fetch(FetchDescriptor<Practitioner>())
        XCTAssertEqual(ps.count, 1)
        let e = try context.fetch(FetchDescriptor<HealthEvent>()).first!
        XCTAssertEqual(e.practitioner, ps[0])
        XCTAssertEqual(e.documentPath, "GENERALISTE/doc.pdf")
        XCTAssertTrue(e.isDetected)
        let t = try context.fetch(FetchDescriptor<Treatment>()).first!
        XCTAssertEqual(t.prescriber, ps[0])
        XCTAssertEqual(t.end, PartialDate.calendar.date(byAdding: .day, value: 30, to: start))
        XCTAssertEqual(t.documentPath, "GENERALISTE/doc.pdf")
        XCTAssertEqual(try context.fetch(FetchDescriptor<Reminder>()).first?.practitioner, ps[0])
        XCTAssertEqual(try context.fetch(FetchDescriptor<Appointment>()).first?.practitioner, ps[0])
        let info = try context.fetch(FetchDescriptor<DocumentInfo>()).first!
        XCTAssertEqual(info.practitioner, ps[0])
        XCTAssertEqual(info.date, start)
        XCTAssertEqual(a.state, .validated)
    }

    func testExistingPractitionerCompletedAndUnselectedSkipped() throws {
        let existing = Practitioner(name: "Jeanne Fictive", specialty: "Cardiologue")
        context.insert(existing)
        try context.save()
        let a = analysis([
            .practitioner(PractitionerDraft(ref: "author", existingID: existing.persistentModelID, existingName: existing.name,
                                            name: existing.name, phone: "04 000 00 00")),
        ])
        var props = a.proposals
        props.append(Proposal(selected: false, item: .event(EventDraft(kind: .exam, date: nil, title: "Ignoré",
                                                                       summary: "", practitionerRef: "author"))))
        a.proposals = props
        try ProposalApplier.apply(a, in: context)
        XCTAssertEqual(existing.phone, "04 000 00 00")
        XCTAssertEqual(existing.specialty, "Cardiologue")
        XCTAssertEqual(try context.fetch(FetchDescriptor<Practitioner>()).count, 1)
        XCTAssertEqual(try context.fetch(FetchDescriptor<HealthEvent>()).count, 0)
    }

    func testUnselectedPractitionerStillLinksWhenExisting() throws {
        let existing = Practitioner(name: "Jeanne Fictive")
        context.insert(existing)
        try context.save()
        let a = analysis([])
        a.proposals = [
            Proposal(selected: false, item: .practitioner(PractitionerDraft(ref: "author", existingID: existing.persistentModelID,
                                                                            existingName: existing.name, name: existing.name))),
            Proposal(item: .event(EventDraft(kind: .consultation, date: nil, title: "C", summary: "", practitionerRef: "author"))),
        ]
        try ProposalApplier.apply(a, in: context)
        XCTAssertEqual(try context.fetch(FetchDescriptor<HealthEvent>()).first?.practitioner, existing)
    }

    func testSameNewPractitionerInTwoAnalysesCreatedOnce() throws {
        for (name, phone) in [("Jeanne Fictive", ""), ("FICTIVE Jeanne", "0102030405")] {
            let a = analysis([
                .practitioner(PractitionerDraft(ref: "author", name: name, phone: phone)),
                .event(EventDraft(kind: .consultation, date: nil, title: "C", summary: "", practitionerRef: "author")),
            ])
            try ProposalApplier.apply(a, in: context)
        }
        let ps = try context.fetch(FetchDescriptor<Practitioner>())
        XCTAssertEqual(ps.count, 1)
        XCTAssertEqual(ps[0].phone, "0102030405")
        let events = try context.fetch(FetchDescriptor<HealthEvent>())
        XCTAssertEqual(events.count, 2)
        XCTAssertTrue(events.allSatisfy { $0.practitioner == ps[0] })
    }

    func testNewPractitionerAmbiguousStillCreated() throws {
        context.insert(Practitioner(name: "Jeanne Marie Fictive"))
        context.insert(Practitioner(name: "Jeanne Anne Fictive"))
        try context.save()
        let a = analysis([.practitioner(PractitionerDraft(ref: "author", name: "Dr Jeanne Fictive"))])
        try ProposalApplier.apply(a, in: context)
        XCTAssertEqual(try context.fetch(FetchDescriptor<Practitioner>()).count, 3)
    }

    func testDeletedExistingPractitionerDoesNotCrashAndIsRecreated() throws {
        let gone = Practitioner(name: "Jeanne Fictive", specialty: "Cardiologue")
        context.insert(gone)
        try context.save()
        let id = gone.persistentModelID
        context.delete(gone)
        try context.save()
        let a = analysis([
            .practitioner(PractitionerDraft(ref: "author", existingID: id, existingName: "Jeanne Fictive", name: "Jeanne Fictive")),
            .event(EventDraft(kind: .consultation, date: nil, title: "C", summary: "", practitionerRef: "author")),
        ])
        try ProposalApplier.apply(a, in: context)
        let ps = try context.fetch(FetchDescriptor<Practitioner>())
        XCTAssertEqual(ps.count, 1)
        XCTAssertEqual(try context.fetch(FetchDescriptor<HealthEvent>()).first?.practitioner, ps[0])
    }

    func testDeletedIDLinksByNameToAnotherPractitioner() throws {
        let gone = Practitioner(name: "Paul Fictif")
        let other = Practitioner(name: "Jeanne Fictive")
        context.insert(gone); context.insert(other)
        try context.save()
        let id = gone.persistentModelID
        context.delete(gone)
        try context.save()
        let a = analysis([
            .practitioner(PractitionerDraft(ref: "author", existingID: id, existingName: "Jeanne Fictive", name: "Jeanne Fictive")),
            .event(EventDraft(kind: .consultation, date: nil, title: "C", summary: "", practitionerRef: "author")),
        ])
        try ProposalApplier.apply(a, in: context)
        XCTAssertEqual(try context.fetch(FetchDescriptor<Practitioner>()).count, 1)
        XCTAssertEqual(try context.fetch(FetchDescriptor<HealthEvent>()).first?.practitioner, other)
    }

    func testZeroDurationEndsOnStart() throws {
        let start = PartialDate(year: 2024, month: 3, day: 1)!.sortDate
        let a = analysis([.treatment(TreatmentDraft(name: "Ancien", start: start, durationDays: 0))])
        try ProposalApplier.apply(a, in: context)
        let t = try context.fetch(FetchDescriptor<Treatment>()).first!
        XCTAssertEqual(t.end, start)
        XCTAssertFalse(t.isOngoing)
    }

    func testApplyTwiceCreatesOneEvent() throws {
        let a = analysis([.event(EventDraft(kind: .exam, date: nil, title: "E", summary: "", practitionerRef: nil))])
        try ProposalApplier.apply(a, in: context)
        try ProposalApplier.apply(a, in: context)
        XCTAssertEqual(try context.fetch(FetchDescriptor<HealthEvent>()).count, 1)
    }

    func testUnambiguousNameFallbackLinks() throws {
        let gone = Practitioner(name: "Zoe Fictive")
        let jean = Practitioner(name: "Jean Fictif"), paul = Practitioner(name: "Paul Fictif")
        context.insert(gone); context.insert(jean); context.insert(paul)
        try context.save()
        let id = gone.persistentModelID
        context.delete(gone)
        try context.save()
        let a = analysis([
            .practitioner(PractitionerDraft(ref: "author", existingID: id, existingName: "J. Fictif", name: "J. Fictif")),
            .event(EventDraft(kind: .consultation, date: nil, title: "C", summary: "", practitionerRef: "author")),
        ])
        try ProposalApplier.apply(a, in: context)
        XCTAssertEqual(try context.fetch(FetchDescriptor<Practitioner>()).count, 2)
        XCTAssertEqual(try context.fetch(FetchDescriptor<HealthEvent>()).first?.practitioner, jean)
    }

    func testAmbiguousNameFallbackCreatesNew() throws {
        let gone = Practitioner(name: "Zoe Fictive")
        let a1 = Practitioner(name: "Jean Paul Fictif"), a2 = Practitioner(name: "Jean Pierre Fictif")
        context.insert(gone); context.insert(a1); context.insert(a2)
        try context.save()
        let id = gone.persistentModelID
        context.delete(gone)
        try context.save()
        let a = analysis([
            .practitioner(PractitionerDraft(ref: "author", existingID: id, existingName: "Jean Fictif", name: "Jean Fictif")),
            .event(EventDraft(kind: .consultation, date: nil, title: "C", summary: "", practitionerRef: "author")),
        ])
        try ProposalApplier.apply(a, in: context)
        XCTAssertEqual(try context.fetch(FetchDescriptor<Practitioner>()).count, 3)
        let p = try context.fetch(FetchDescriptor<HealthEvent>()).first?.practitioner
        XCTAssertEqual(p?.name, "Jean Fictif")
    }

    func testUnselectedExistingAuthorSetsDocumentPractitioner() throws {
        let existing = Practitioner(name: "Jeanne Fictive")
        context.insert(existing)
        try context.save()
        let a = analysis([])
        a.proposals = [Proposal(selected: false, item: .practitioner(PractitionerDraft(
            ref: "author", existingID: existing.persistentModelID, existingName: existing.name, name: existing.name)))]
        try ProposalApplier.apply(a, in: context)
        XCTAssertEqual(try context.fetch(FetchDescriptor<DocumentInfo>()).first?.practitioner, existing)
    }
}
