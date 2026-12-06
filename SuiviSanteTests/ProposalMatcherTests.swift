import XCTest
@testable import SuiviSante

final class ProposalMatcherTests: XCTestCase {
    private let now = PartialDate(year: 2026, month: 12, day: 6)!.sortDate

    private func doc() -> ExtractedDocument {
        var d = ExtractedDocument()
        d.kind = .letter
        d.date = PartialDate(year: 2024, month: 3, day: 1)
        d.author = ExtractedPractitioner(name: "Jeanne Fictive", specialty: "Cardiologue", phone: "04 000 00 00")
        d.events = [ExtractedEvent(kind: .consultation, date: d.date, title: "Consultation de cardiologie"),
                    ExtractedEvent(kind: .surgery, date: PartialDate(year: 2005), title: "Appendicectomie")]
        d.allergies = ["Pénicilline"]
        d.medications = [ExtractedMedication(name: "Médicament Fictif 5 mg", dosage: "5 mg", posology: "1 par jour", duration: "3 mois")]
        d.followUps = [ExtractedFollowUp(reason: "Contrôle", date: nil, afterDays: 180),
                       ExtractedFollowUp(reason: "Échographie", date: PartialDate(year: 2024, month: 4, day: 2), afterDays: nil)]
        d.summary = "Suivi cardiologique."
        return d
    }

    func testNewPractitionerAndAllProposals() {
        let p = ProposalMatcher.proposals(for: doc(), category: "GENERALISTE", existing: .init(), now: now)
        let practitioners = p.compactMap { if case .practitioner(let d) = $0.item { d } else { nil } }
        XCTAssertEqual(practitioners.count, 1)
        XCTAssertTrue(practitioners[0].isNew)
        XCTAssertEqual(practitioners[0].ref, "author")
        let events = p.compactMap { if case .event(let d) = $0.item { d } else { nil } }
        XCTAssertEqual(events.map(\.kind), [.consultation, .surgery, .allergy])
        XCTAssertEqual(events[0].summary, "Suivi cardiologique.")
        XCTAssertEqual(events[0].practitionerRef, "author")
        XCTAssertNil(events[1].practitionerRef, "un antécédent cité n'est pas attribué à l'auteur")
        let treatments = p.compactMap { if case .treatment(let d) = $0.item { d } else { nil } }
        XCTAssertEqual(treatments.first?.durationDays, 90)
        XCTAssertEqual(treatments.first?.start, PartialDate(year: 2024, month: 3, day: 1)!.sortDate)
        let reminders = p.compactMap { if case .reminder(let d) = $0.item { d } else { nil } }
        XCTAssertEqual(reminders.first?.due, Calendar.current.date(byAdding: .day, value: 180, to: PartialDate(year: 2024, month: 3, day: 1)!.sortDate))
        let appointments = p.compactMap { if case .appointment(let d) = $0.item { d } else { nil } }
        XCTAssertEqual(Calendar.current.component(.hour, from: appointments.first!.date), 9)
    }

    func testExistingPractitionerOnlyEmptyFields() {
        var ctx = ProposalMatcher.Existing()
        ctx.practitioners = [.init(id: nil, name: "Dr FICTIVE Jeanne", specialty: "Cardiologue", address: "", phone: "", email: "")]
        let p = ProposalMatcher.proposals(for: doc(), category: "X", existing: ctx, now: now)
        guard case .practitioner(let d) = p.first(where: { if case .practitioner = $0.item { true } else { false } })!.item
        else { return XCTFail() }
        XCTAssertEqual(d.existingName, "Dr FICTIVE Jeanne")
        XCTAssertEqual(d.phone, "04 000 00 00")
        XCTAssertEqual(d.specialty, "", "champ déjà rempli : pas de proposition")
    }

    func testExistingPractitionerNothingToComplete() {
        var ctx = ProposalMatcher.Existing()
        ctx.practitioners = [.init(id: nil, name: "Jeanne Fictive", specialty: "Cardiologue", address: "", phone: "04", email: "")]
        let p = ProposalMatcher.proposals(for: doc(), category: "X", existing: ctx, now: now)
        // La fiche existe : une proposition « praticien » est quand même produite (sans champ à compléter)
        // pour que les événements puissent y être reliés ; elle est non cochée.
        let d = p.first { if case .practitioner = $0.item { true } else { false } }!
        XCTAssertFalse(d.selected)
    }

    func testDuplicatesSkipped() {
        var ctx = ProposalMatcher.Existing()
        ctx.events = [.init(kind: .surgery, date: PartialDate(year: 2005, month: 6), title: "appendicectomie")]
        ctx.allergies = ["penicilline"]
        ctx.ongoingTreatments = ["medicament fictif 5 mg"]
        let p = ProposalMatcher.proposals(for: doc(), category: "X", existing: ctx, now: now)
        let events = p.compactMap { if case .event(let d) = $0.item { d } else { nil } }
        XCTAssertEqual(events.map(\.kind), [.consultation])
        XCTAssertFalse(p.contains { if case .treatment = $0.item { true } else { false } })
    }

    func testLabCategoryOnlyEventAndPractitioner() {
        let p = ProposalMatcher.proposals(for: doc(), category: "PRISE DE SANG", existing: .init(), now: now)
        XCTAssertFalse(p.contains { if case .treatment = $0.item { true } else if case .reminder = $0.item { true } else { false } })
        let events = p.compactMap { if case .event(let d) = $0.item { d } else { nil } }
        XCTAssertEqual(events.map(\.kind), [.exam])
    }

    func testDurationParsing() {
        XCTAssertEqual(ProposalMatcher.days(in: "10 jours"), 10)
        XCTAssertEqual(ProposalMatcher.days(in: "2 semaines"), 14)
        XCTAssertEqual(ProposalMatcher.days(in: "3 mois"), 90)
        XCTAssertNil(ProposalMatcher.days(in: "à vie"))
    }

    func testEmptyNamesSkipped() {
        var d = doc()
        d.events.append(ExtractedEvent(kind: .exam, date: d.date, title: "  "))
        d.allergies.append("")
        d.medications.append(ExtractedMedication(name: " "))
        let p = ProposalMatcher.proposals(for: d, category: "X", existing: .init(), now: now)
        XCTAssertEqual(p.count, ProposalMatcher.proposals(for: doc(), category: "X", existing: .init(), now: now).count)
    }
}
