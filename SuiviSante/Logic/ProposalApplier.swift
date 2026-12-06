import Foundation
import SwiftData

/// Crée les objets correspondant aux propositions cochées et marque l'analyse « validée ».
@MainActor
enum ProposalApplier {
    /// Le `rollback()` suppose que les appelants enregistrent de façon synchrone (aucune modification
    /// non sauvegardée à eux ne doit traîner dans le contexte).
    static func apply(_ analysis: DocumentAnalysis, in context: ModelContext) throws {
        guard analysis.state == .pending else { return }
        var scheduling = false
        do {
            scheduling = try applyUnsaved(analysis, in: context)
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
        if scheduling, !SuiviSanteApp.isRunningTests { NotificationScheduler.refresh(context) }
    }

    /// Praticien existant visé par un brouillon : par identifiant (sans `model(for:)`, dangereux si supprimé),
    /// sinon par nom.
    private static func resolve(_ d: PractitionerDraft, in context: ModelContext) throws -> Practitioner? {
        if let id = d.existingID,
           let found = try context.fetch(FetchDescriptor<Practitioner>(predicate: #Predicate { $0.persistentModelID == id })).first {
            return found
        }
        let all = try context.fetch(FetchDescriptor<Practitioner>())
        // Correspondance par nom seulement si elle est sans ambiguïté. Un brouillon « nouveau » est aussi
        // rapproché des praticiens créés depuis l'analyse (même médecin cité dans plusieurs documents).
        for wanted in [d.existingName, d.name].compactMap({ $0 }) {
            let matches = all.filter { ExtractionMerger.samePractitioner($0.name, wanted) }
            if matches.count == 1 { return matches[0] }
        }
        return nil
    }

    /// Retourne vrai si un rappel ou un rendez-vous a été créé.
    private static func applyUnsaved(_ analysis: DocumentAnalysis, in context: ModelContext) throws -> Bool {
        var createdSchedule = false
        let path = analysis.relativePath
        let proposals = analysis.proposals
        var practitioners: [PractitionerRef: Practitioner] = [:]

        // 1. Praticiens. Un praticien existant non coché sert quand même aux liens (pas de modification).
        for p in proposals {
            guard case .practitioner(let d) = p.item else { continue }
            if let existing = try resolve(d, in: context) {
                if p.selected {
                    if existing.specialty.isEmpty { existing.specialty = d.specialty }
                    if existing.address.isEmpty { existing.address = d.address }
                    if existing.phone.isEmpty { existing.phone = d.phone }
                    if existing.email.isEmpty { existing.email = d.email }
                }
                practitioners[d.ref] = existing
            } else if p.selected {
                let new = Practitioner(name: d.name, specialty: d.specialty)
                new.address = d.address
                new.phone = d.phone
                new.email = d.email
                context.insert(new)
                practitioners[d.ref] = new
            }
        }
        func who(_ ref: PractitionerRef?) -> Practitioner? { ref.flatMap { practitioners[$0] } }

        // 2. Autres propositions cochées.
        for p in proposals where p.selected {
            switch p.item {
            case .practitioner:
                break
            case .event(let d):
                if let id = d.replacesEventID,
                   let old = try context.fetch(FetchDescriptor<HealthEvent>(predicate: #Predicate { $0.persistentModelID == id })).first,
                   old.isDetected, old.documentPath == path {
                    old.kind = d.kind
                    old.partialDate = d.date
                    old.title = d.title
                    if !d.summary.isEmpty { old.summary = d.summary }
                    if let w = who(d.practitionerRef) { old.practitioner = w }
                    break
                }
                let e = HealthEvent(kind: d.kind, date: d.date, title: d.title)
                e.summary = d.summary
                e.documentPath = path
                e.origin = HealthEvent.detectedOrigin
                e.practitioner = who(d.practitionerRef)
                context.insert(e)
            case .treatment(let d):
                let t = Treatment(name: d.name)
                t.dosage = d.dosage
                t.frequency = d.frequency
                t.start = d.start
                t.end = d.durationDays.flatMap { PartialDate.calendar.date(byAdding: .day, value: $0, to: d.start) }
                t.medicineCode = d.medicineCode
                t.activeSubstances = d.activeSubstances
                t.documentPath = path
                t.prescriber = who(d.practitionerRef)
                context.insert(t)
            case .reminder(let d):
                let r = Reminder(title: d.title, dueDate: d.due)
                r.practitioner = who(d.practitionerRef)
                context.insert(r)
                createdSchedule = true
            case .appointment(let d):
                let a = Appointment(date: d.date)
                a.reason = d.reason
                a.practitioner = who(d.practitionerRef)
                context.insert(a)
                createdSchedule = true
            }
        }

        // 3. Fiche du document : date et praticien s'ils sont vides (un auteur existant non coché est quand même lié).
        let info = try context.fetch(FetchDescriptor<DocumentInfo>(predicate: #Predicate { $0.relativePath == path })).first
            ?? { let i = DocumentInfo(relativePath: path); context.insert(i); return i }()
        if info.date == nil { info.date = analysis.extracted?.date?.exactDate }
        if info.practitioner == nil { info.practitioner = practitioners[PractitionerRefs.author] }

        analysis.state = .validated
        return createdSchedule
    }
}
