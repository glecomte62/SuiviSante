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
        let allTreatments = p.filter { if case .treatment = $0.item { true } else { false } }
        XCTAssertFalse(allTreatments[0].selected, "traitement de 3 mois terminé en 2024")
        let reminders = p.compactMap { if case .reminder(let d) = $0.item { d } else { nil } }
        XCTAssertEqual(reminders.first?.due, Calendar.current.date(byAdding: .day, value: 180, to: PartialDate(year: 2024, month: 3, day: 1)!.sortDate))
        let appointments = p.compactMap { if case .appointment(let d) = $0.item { d } else { nil } }
        XCTAssertEqual(Calendar.current.component(.hour, from: appointments.first!.date), 9)
        XCTAssertFalse(p.filter { if case .reminder = $0.item { true } else { false } }[0].selected)
        XCTAssertFalse(p.filter { if case .appointment = $0.item { true } else { false } }[0].selected)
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

    private func prescription(_ date: PartialDate, duration: String = "") -> ExtractedDocument {
        var d = ExtractedDocument()
        d.date = date
        d.medications = [ExtractedMedication(name: "Médicament Fictif", duration: duration)]
        return d
    }

    private func treatmentProposal(_ d: ExtractedDocument) -> (Proposal, TreatmentDraft)? {
        let p = ProposalMatcher.proposals(for: d, category: "X", existing: .init(), now: now)
        for x in p { if case .treatment(let t) = x.item { return (x, t) } }
        return nil
    }

    func testOldTreatments() {
        let (p1, t1) = treatmentProposal(prescription(PartialDate(year: 2012, month: 5, day: 4)!))!
        XCTAssertFalse(p1.selected)
        XCTAssertEqual(t1.durationDays, 0)
        let (p2, t2) = treatmentProposal(prescription(PartialDate(year: 2012, month: 5, day: 4)!, duration: "10 jours"))!
        XCTAssertFalse(p2.selected)
        XCTAssertEqual(t2.durationDays, 10)
        let (p3, t3) = treatmentProposal(prescription(PartialDate(year: 2026, month: 12, day: 1)!))!
        XCTAssertTrue(p3.selected)
        XCTAssertNil(t3.durationDays)
    }

    func testOldFollowUpUnselected() {
        var d = ExtractedDocument()
        d.date = PartialDate(year: 2015, month: 1, day: 10)
        d.followUps = [ExtractedFollowUp(reason: "Contrôle", date: nil, afterDays: 90)]
        let p = ProposalMatcher.proposals(for: d, category: "X", existing: .init(), now: now)
        XCTAssertEqual(p.count, 1)
        XCTAssertFalse(p[0].selected)
    }

    func testInternalDuplicates() {
        var d = doc()
        d.allergies = ["Pénicilline", "penicilline"]
        d.medications = [ExtractedMedication(name: "Médicament Fictif"), ExtractedMedication(name: "médicament fictif")]
        d.followUps = [ExtractedFollowUp(reason: "Contrôle", date: nil, afterDays: 30),
                       ExtractedFollowUp(reason: "controle", date: nil, afterDays: 30)]
        d.events.append(d.events[0])
        let p = ProposalMatcher.proposals(for: d, category: "X", existing: .init(), now: now)
        let events = p.compactMap { if case .event(let e) = $0.item { e } else { nil } }
        XCTAssertEqual(events.filter { $0.kind == .allergy }.count, 1)
        XCTAssertEqual(events.filter { $0.kind == .consultation }.count, 1)
        XCTAssertEqual(p.filter { if case .treatment = $0.item { true } else { false } }.count, 1)
        XCTAssertEqual(p.filter { if case .reminder = $0.item { true } else { false } }.count, 1)
    }

    func testLimitedFolderOnlyIdenticalDateBlocks() {
        var d = ExtractedDocument()
        d.date = PartialDate(year: 2024, month: 5, day: 2)
        var ctx = ProposalMatcher.Existing()
        ctx.events = [.init(kind: .vaccination, date: PartialDate(year: 2024, month: 9, day: 1), title: "Vaccination")]
        var p = ProposalMatcher.proposals(for: d, category: "VACCINS", existing: ctx, now: now)
        XCTAssertEqual(p.count, 1)
        ctx.events = [.init(kind: .vaccination, date: d.date, title: "Vaccination")]
        p = ProposalMatcher.proposals(for: d, category: "VACCINS", existing: ctx, now: now)
        XCTAssertTrue(p.isEmpty)
    }

    func testPractitionerChoiceDeterministic() {
        for order in [[0, 1], [1, 0]] {
            let all: [ProposalMatcher.PractitionerSnapshot] = [
                .init(id: nil, name: "Jeanne Marie Fictive", specialty: "", address: "", phone: "", email: ""),
                .init(id: nil, name: "Dr Jeanne Fictive", specialty: "", address: "", phone: "", email: "")]
            var ctx = ProposalMatcher.Existing()
            ctx.practitioners = order.map { all[$0] }
            let p = ProposalMatcher.proposals(for: doc(), category: "X", existing: ctx, now: now)
            guard case .practitioner(let d) = p[0].item else { return XCTFail() }
            XCTAssertEqual(d.existingName, "Dr Jeanne Fictive", "égalité exacte de clé préférée")
        }
        for order in [[0, 1], [1, 0]] {
            let all: [ProposalMatcher.PractitionerSnapshot] = [
                .init(id: nil, name: "Jeanne Zoe Fictive", specialty: "", address: "", phone: "", email: ""),
                .init(id: nil, name: "Jeanne Alice Fictive", specialty: "", address: "", phone: "", email: "")]
            var ctx = ProposalMatcher.Existing()
            ctx.practitioners = order.map { all[$0] }
            let p = ProposalMatcher.proposals(for: doc(), category: "X", existing: ctx, now: now)
            guard case .practitioner(let d) = p[0].item else { return XCTFail() }
            XCTAssertEqual(d.existingName, "Jeanne Alice Fictive")
        }
    }

    func testYearDuration() {
        XCTAssertEqual(ProposalMatcher.days(in: "pendant 1 an"), 365)
        XCTAssertEqual(ProposalMatcher.days(in: "2 ans"), 730)
        XCTAssertNil(ProposalMatcher.days(in: "5000 jours"))
    }

    func testRematchPractitioners() {
        let draft = PractitionerDraft(ref: "author", name: "Dr Jeanne Fictive", specialty: "Cardiologue", phone: "0102030405")
        let ps = [Proposal(item: .practitioner(draft)),
                  Proposal(item: .event(EventDraft(kind: .consultation, date: nil, title: "C", summary: "", practitionerRef: "author")))]
        let one = [ProposalMatcher.PractitionerSnapshot(id: nil, name: "Jeanne Fictive", specialty: "Cardiologue",
                                                        address: "", phone: "", email: "")]
        let out = ProposalMatcher.rematchPractitioners(ps, existing: one)
        guard case .practitioner(let d) = out[0].item else { return XCTFail() }
        XCTAssertEqual(d.existingName, "Jeanne Fictive")
        XCTAssertEqual(d.specialty, "")
        XCTAssertEqual(d.phone, "0102030405")
        XCTAssertTrue(out[0].selected)
        XCTAssertEqual(out[1].item, ps[1].item)

        var full = one; full[0].phone = "0999"
        let out2 = ProposalMatcher.rematchPractitioners(ps, existing: full)
        XCTAssertFalse(out2[0].selected, "rien à compléter")

        let two = one + [.init(id: nil, name: "Jeanne Anne Fictive", specialty: "", address: "", phone: "", email: "")]
        XCTAssertEqual(ProposalMatcher.rematchPractitioners(ps, existing: two)[0].item, ps[0].item)
        XCTAssertEqual(ProposalMatcher.rematchPractitioners(ps, existing: [])[0].item, ps[0].item)
    }

    func testExistingReminderAppointmentAndDocumentTreatmentAreNotReproposed() {
        var ctx = ProposalMatcher.Existing()
        let cal = PartialDate.calendar
        let docDate = PartialDate(year: 2024, month: 3, day: 1)!.sortDate
        ctx.reminders = [.init(text: "contrôle", date: cal.date(byAdding: .day, value: 180, to: docDate)!)]
        ctx.appointments = [.init(text: "ÉCHOGRAPHIE", date: PartialDate(year: 2024, month: 4, day: 2)!.sortDate)]
        ctx.documentTreatments = ["médicament fictif 5 mg"]
        let p = ProposalMatcher.proposals(for: doc(), category: "GENERALISTE", existing: ctx, now: now)
        XCTAssertFalse(p.contains { if case .reminder = $0.item { true } else { false } })
        XCTAssertFalse(p.contains { if case .appointment = $0.item { true } else { false } })
        XCTAssertFalse(p.contains { if case .treatment = $0.item { true } else { false } })
    }

    func testLabFolderNilDatesDoNotBlock() {
        var d = ExtractedDocument()
        d.date = nil
        var ctx = ProposalMatcher.Existing()
        ctx.events = [.init(kind: .exam, date: nil, title: "Prise de sang")]
        let p = ProposalMatcher.proposals(for: d, category: "ANALYSES SANG", existing: ctx, now: now)
        XCTAssertEqual(p.filter { if case .event = $0.item { true } else { false } }.count, 1)
        ctx.events = [.init(kind: .exam, date: PartialDate(year: 2024, month: 3, day: 1), title: "Prise de sang")]
        d.date = PartialDate(year: 2024, month: 3, day: 1)
        let q = ProposalMatcher.proposals(for: d, category: "ANALYSES SANG", existing: ctx, now: now)
        XCTAssertTrue(q.filter { if case .event = $0.item { true } else { false } }.isEmpty)
    }
}
