import Foundation
import SwiftData

/// Transforme une extraction en propositions, en tenant compte de ce qui existe déjà. Logique pure :
/// la base est passée sous forme d'instantanés (`Existing`).
enum ProposalMatcher {
    struct PractitionerSnapshot {
        var id: PersistentIdentifier?
        var name, specialty, address, phone, email: String
    }

    struct EventSnapshot {
        var kind: HealthEventKind
        var date: PartialDate?
        var title: String
    }

    struct Existing {
        var practitioners: [PractitionerSnapshot] = []
        var events: [EventSnapshot] = []
        var allergies: [String] = []
        var ongoingTreatments: [String] = []
        var catalog: MedicineCatalog?
    }

    private static func blank(_ s: String) -> Bool { TextNormalizer.key(s).isEmpty }

    static func proposals(for doc: ExtractedDocument, category: String, existing: Existing,
                          now: Date = Date()) -> [Proposal] {
        let catKey = TextNormalizer.key(category)
        let limited = CategoryStyle.isLabFolder(category) || catKey.contains("vaccin")
        let docDate = doc.date?.exactDate ?? doc.date?.sortDate ?? now
        var out: [Proposal] = []

        // Praticien auteur
        var authorRef: PractitionerRef?
        if let a = doc.author, !ExtractionMerger.practitionerKey(a.name).isEmpty {
            authorRef = "author"
            out.append(practitionerProposal(a, ref: "author", existing: existing.practitioners))
        }

        // Événements
        var events = doc.events.filter { !blank($0.title) }
        if limited {
            let kind: HealthEventKind = catKey.contains("vaccin") ? .vaccination : .exam
            let title = catKey.contains("vaccin") ? "Vaccination" : "Prise de sang"
            events = [ExtractedEvent(kind: kind, date: doc.date, title: title)]
        }
        for e in events {
            guard !existing.events.contains(where: { matchesExisting(e, $0) }) else { continue }
            // Événement du document lui-même (même date) : résumé et auteur ; antécédent cité : ni l'un ni l'autre.
            let isDocumentEvent = limited || (doc.date != nil && e.date == doc.date)
            let draft = EventDraft(kind: e.kind, date: e.date, title: e.title,
                                   summary: isDocumentEvent ? doc.summary : e.detail,
                                   practitionerRef: isDocumentEvent ? authorRef : nil)
            out.append(Proposal(item: .event(draft)))
        }
        if limited { return out }

        // Allergies
        let knownAllergies = Set(existing.allergies.map(TextNormalizer.key))
        for a in doc.allergies where !blank(a) && !knownAllergies.contains(TextNormalizer.key(a)) {
            out.append(Proposal(item: .event(EventDraft(kind: .allergy, date: nil, title: a, summary: "",
                                                        practitionerRef: nil))))
        }

        // Traitements
        let ongoing = Set(existing.ongoingTreatments.map(TextNormalizer.key))
        for m in doc.medications where !blank(m.name) && !ongoing.contains(TextNormalizer.key(m.name)) {
            let entry = existing.catalog?.exactMatch(name: m.name) ?? fallbackEntry(m.name, in: existing.catalog)
            var t = TreatmentDraft(name: entry?.name ?? m.name, start: docDate)
            t.dosage = m.dosage.isEmpty ? (entry?.dosageText ?? "") : m.dosage
            t.frequency = m.posology
            t.durationDays = days(in: m.duration)
            t.medicineCode = entry?.code
            t.activeSubstances = entry?.substances.map(\.name).joined(separator: ", ") ?? ""
            t.practitionerRef = authorRef
            out.append(Proposal(item: .treatment(t)))
        }

        // Suivis
        for f in doc.followUps where !blank(f.reason) {
            if let exact = f.date?.exactDate {
                let at = Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: exact) ?? exact
                out.append(Proposal(item: .appointment(AppointmentDraft(reason: f.reason, date: at, practitionerRef: authorRef))))
            } else if let n = f.afterDays, let due = Calendar.current.date(byAdding: .day, value: n, to: docDate) {
                out.append(Proposal(item: .reminder(ReminderDraft(title: f.reason, due: due, practitionerRef: authorRef))))
            } else if let d = f.date {
                out.append(Proposal(item: .reminder(ReminderDraft(title: f.reason, due: d.sortDate, practitionerRef: authorRef))))
            }
        }
        return out
    }

    /// Recherche approchée, acceptée seulement si le nom trouvé commence par le premier mot du médicament.
    private static func fallbackEntry(_ name: String, in catalog: MedicineCatalog?) -> MedicineEntry? {
        guard let catalog, let first = TextNormalizer.key(name).split(separator: " ").first,
              let entry = catalog.search(name, limit: 1).first,
              TextNormalizer.key(entry.name).hasPrefix(String(first)) else { return nil }
        return entry
    }

    private static func practitionerProposal(_ a: ExtractedPractitioner, ref: PractitionerRef,
                                             existing: [PractitionerSnapshot]) -> Proposal {
        guard let match = existing.first(where: { ExtractionMerger.samePractitioner($0.name, a.name) }) else {
            return Proposal(item: .practitioner(PractitionerDraft(ref: ref, name: a.name, specialty: a.specialty,
                                                                  address: a.address, phone: a.phone, email: a.email)))
        }
        let d = PractitionerDraft(ref: ref, existingID: match.id, existingName: match.name, name: match.name,
                                  specialty: match.specialty.isEmpty ? a.specialty : "",
                                  address: match.address.isEmpty ? a.address : "",
                                  phone: match.phone.isEmpty ? a.phone : "",
                                  email: match.email.isEmpty ? a.email : "")
        let hasNew = ![d.specialty, d.address, d.phone, d.email].allSatisfy(\.isEmpty)
        return Proposal(selected: hasNew, item: .practitioner(d))
    }

    private static func matchesExisting(_ e: ExtractedEvent, _ s: EventSnapshot) -> Bool {
        ExtractionMerger.sameEvent(e, ExtractedEvent(kind: s.kind, date: s.date, title: s.title))
    }

    private static let durationRegex = try! NSRegularExpression(pattern: #"([0-9]+)\s*(jours?|j\b|semaines?|sem\b|mois)"#)

    /// « 10 jours » → 10, « 2 semaines » → 14, « 3 mois » → 90.
    static func days(in text: String) -> Int? {
        let t = TextNormalizer.key(text)
        let ns = t as NSString
        guard let m = durationRegex.firstMatch(in: t, range: NSRange(location: 0, length: ns.length)),
              let n = Int(ns.substring(with: m.range(at: 1))) else { return nil }
        let unit = ns.substring(with: m.range(at: 2))
        if unit.hasPrefix("sem") { return n * 7 }
        if unit.hasPrefix("mois") { return n * 30 }
        return n
    }
}
