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
        var id: PersistentIdentifier?
        var documentPath: String?
        var isDetected = false
        var kind: HealthEventKind
        var date: PartialDate?
        var title: String
    }

    /// Rappel ou rendez-vous existant : intitulé / motif et date.
    struct FollowUpSnapshot {
        var text: String
        var date: Date
    }

    struct Existing {
        var reminders: [FollowUpSnapshot] = []
        var appointments: [FollowUpSnapshot] = []
        /// Noms de tous les traitements (en cours ou terminés) déjà liés au document analysé.
        var documentTreatments: [String] = []
        var practitioners: [PractitionerSnapshot] = []
        var events: [EventSnapshot] = []
        var allergies: [String] = []
        var ongoingTreatments: [String] = []
        var catalog: MedicineCatalog?
        /// Chemin du document analysé : ses événements détectés peuvent être corrigés plutôt que dupliqués.
        var documentPath: String?
    }

    /// Heure par défaut d'un rendez-vous proposé à partir d'une date sans heure.
    static let appointmentHour = 9
    /// Au-delà de ce nombre de jours après sa date, une ordonnance sans durée est considérée comme terminée.
    static let historyThreshold = 60

    private static var calendar: Calendar { PartialDate.calendar }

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
            authorRef = PractitionerRefs.author
            out.append(practitionerProposal(a, ref: PractitionerRefs.author, existing: existing.practitioners))
        }

        // Événements
        var events = doc.events.filter { !blank($0.title) }
        if limited {
            let kind: HealthEventKind = catKey.contains("vaccin") ? .vaccination : .exam
            let title = catKey.contains("vaccin") ? "Vaccination" : "Prise de sang"
            events = [ExtractedEvent(kind: kind, date: doc.date, title: title)]
        }
        var emitted: [ExtractedEvent] = []
        var corrected = Set<PersistentIdentifier>()
        // Événements détectés de ce document qu'un événement extrait retrouve tels quels : jamais corrigés.
        let docEvents = existing.documentPath.map { path in
            existing.events.filter { $0.isDetected && $0.documentPath == path && $0.id != nil }
        } ?? []
        let unchanged = Set(docEvents.compactMap { s -> PersistentIdentifier? in
            let hit = events.contains { e in
                limited ? (s.kind == e.kind && s.date != nil && e.date != nil && s.date == e.date) : matchesExisting(e, s)
            }
            return hit ? s.id : nil
        })
        for e in events {
            var replaced: EventSnapshot?
            if limited {
                // Dossiers analyses / vaccins : seul un événement de même type et de date identique bloque.
                guard !existing.events.contains(where: { $0.kind == e.kind && $0.date != nil && e.date != nil && $0.date == e.date }) else { continue }
            } else {
                guard !existing.events.contains(where: { matchesExisting(e, $0) }) else { continue }
            }
            // Événement déjà détecté dans ce même document, mais à une autre date : correction, seulement
            // si un seul candidat non retrouvé a exactement le même intitulé et le même type.
            let key = TextNormalizer.key(e.title)
            // Dossiers analyses / vaccins : intitulé générique, donc accepté sans comparaison seulement s'il
            // n'y a qu'un événement existant et qu'un événement extrait de ce type.
            let loneKind = limited && docEvents.filter { $0.kind == e.kind }.count == 1
                && events.filter { $0.kind == e.kind }.count == 1
            let candidates = docEvents.filter { s in
                guard let id = s.id, !unchanged.contains(id), !corrected.contains(id), s.kind == e.kind else { return false }
                return loneKind || TextNormalizer.key(s.title) == key
            }
            if candidates.count == 1, let c = candidates.first {
                replaced = c
                if let id = c.id { corrected.insert(id) }
            }
            guard !emitted.contains(where: { ExtractionMerger.sameEvent(e, $0) }) else { continue }
            emitted.append(e)
            // Événement du document lui-même (même date) : résumé et auteur ; antécédent cité : ni l'un ni l'autre.
            let isDocumentEvent = limited || (doc.date != nil && e.date == doc.date)
            let draft = EventDraft(kind: e.kind, date: e.date, title: e.title,
                                   summary: isDocumentEvent ? doc.summary : e.detail,
                                   practitionerRef: isDocumentEvent ? authorRef : nil,
                                   replacesEventID: replaced?.id, previousDate: replaced?.date)
            out.append(Proposal(item: .event(draft)))
        }
        if limited { return out }

        // Allergies
        var knownAllergies = Set(existing.allergies.map(TextNormalizer.key))
        for a in doc.allergies where !blank(a) {
            guard knownAllergies.insert(TextNormalizer.key(a)).inserted else { continue }
            out.append(Proposal(item: .event(EventDraft(kind: .allergy, date: nil, title: a, summary: "",
                                                        practitionerRef: nil))))
        }

        // Traitements
        let ongoing = Set(existing.ongoingTreatments.map(TextNormalizer.key))
            .union(existing.documentTreatments.map(TextNormalizer.key))
        var seenMedications = Set<String>()
        for m in doc.medications where !blank(m.name) {
            let nameKey = TextNormalizer.key(m.name)
            guard !ongoing.contains(nameKey), seenMedications.insert(nameKey).inserted else { continue }
            let entry = existing.catalog?.exactMatch(name: m.name) ?? fallbackEntry(m.name, in: existing.catalog)
            if let entry {
                let entryKey = TextNormalizer.key(entry.name)
                guard !ongoing.contains(entryKey), seenMedications.insert(entryKey).inserted else { continue }
            }
            var t = TreatmentDraft(name: entry?.name ?? m.name, start: docDate)
            t.dosage = m.dosage.isEmpty ? (entry?.dosageText ?? "") : m.dosage
            t.frequency = m.posology
            t.durationDays = days(in: m.duration)
            t.medicineCode = entry?.code
            t.activeSubstances = entry?.substances.map(\.name).joined(separator: ", ") ?? ""
            t.practitionerRef = authorRef
            var selected = true
            if let d = t.durationDays {
                if let end = calendar.date(byAdding: .day, value: d, to: docDate), end < now { selected = false }
            } else if let limit = calendar.date(byAdding: .day, value: -historyThreshold, to: now), docDate < limit {
                // Ancienne ordonnance : traitement considéré comme terminé à la date du document,
                // pour qu'il n'apparaisse jamais comme en cours.
                t.durationDays = 0
                selected = false
            }
            out.append(Proposal(selected: selected, item: .treatment(t)))
        }

        // Suivis
        var seenFollowUps = Set<String>()
        func alreadyExists(_ list: [FollowUpSnapshot], _ reason: String, _ date: Date) -> Bool {
            let key = TextNormalizer.key(reason)
            return list.contains { TextNormalizer.key($0.text) == key && calendar.isDate($0.date, inSameDayAs: date) }
        }
        for f in doc.followUps where !blank(f.reason) {
            if let exact = f.date?.exactDate {
                let at = calendar.date(bySettingHour: appointmentHour, minute: 0, second: 0, of: exact) ?? exact
                guard !alreadyExists(existing.appointments, f.reason, at),
                      seenFollowUps.insert("\(TextNormalizer.key(f.reason))|\(at.timeIntervalSince1970)").inserted else { continue }
                out.append(Proposal(selected: at >= now,
                                    item: .appointment(AppointmentDraft(reason: f.reason, date: at, practitionerRef: authorRef))))
            } else {
                let due: Date?
                if let n = f.afterDays { due = calendar.date(byAdding: .day, value: n, to: docDate) } else { due = f.date?.sortDate }
                guard let due, !alreadyExists(existing.reminders, f.reason, due),
                      seenFollowUps.insert("\(TextNormalizer.key(f.reason))|\(due.timeIntervalSince1970)").inserted else { continue }
                out.append(Proposal(selected: due >= now,
                                    item: .reminder(ReminderDraft(title: f.reason, due: due, practitionerRef: authorRef))))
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

    /// Rapproche les brouillons « nouveau praticien » des praticiens désormais existants (créés depuis
    /// l'analyse) quand la correspondance est unique ; les autres propositions sont inchangées.
    static func rematchPractitioners(_ proposals: [Proposal], existing: [PractitionerSnapshot]) -> [Proposal] {
        proposals.map { p in
            guard case .practitioner(let d) = p.item, d.isNew else { return p }
            let candidates = existing.filter { ExtractionMerger.samePractitioner($0.name, d.name) }
            guard candidates.count == 1, let m = candidates.first else { return p }
            let nd = PractitionerDraft(ref: d.ref, existingID: m.id, existingName: m.name, name: m.name,
                                       specialty: m.specialty.isEmpty ? d.specialty : "",
                                       address: m.address.isEmpty ? d.address : "",
                                       phone: m.phone.isEmpty ? d.phone : "",
                                       email: m.email.isEmpty ? d.email : "")
            var out = p
            let hasNew = ![nd.specialty, nd.address, nd.phone, nd.email].allSatisfy(\.isEmpty)
            out.selected = p.selected && hasNew
            out.item = .practitioner(nd)
            return out
        }
    }

    private static func practitionerProposal(_ a: ExtractedPractitioner, ref: PractitionerRef,
                                             existing: [PractitionerSnapshot]) -> Proposal {
        let candidates = existing.filter { ExtractionMerger.samePractitioner($0.name, a.name) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        let key = ExtractionMerger.practitionerKey(a.name)
        guard let match = candidates.first(where: { ExtractionMerger.practitionerKey($0.name) == key }) ?? candidates.first else {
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

    private static let durationRegex = try! NSRegularExpression(pattern: #"([0-9]+)\s*(jours?|j\b|semaines?|sem\b|mois|ans?\b)"#)

    /// « 10 jours » → 10, « 2 semaines » → 14, « 3 mois » → 90.
    static func days(in text: String) -> Int? {
        let t = TextNormalizer.key(text)
        let ns = t as NSString
        guard let m = durationRegex.firstMatch(in: t, range: NSRange(location: 0, length: ns.length)),
              let n = Int(ns.substring(with: m.range(at: 1))) else { return nil }
        guard n <= 3650 else { return nil }
        let unit = ns.substring(with: m.range(at: 2))
        if unit.hasPrefix("sem") { return n * 7 }
        if unit.hasPrefix("mois") { return n * 30 }
        if unit.hasPrefix("an") { return n * 365 }
        return n
    }
}
