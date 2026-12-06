import Foundation
import SwiftData

/// Crée les objets correspondant aux propositions cochées et marque l'analyse « validée ».
@MainActor
enum ProposalApplier {
    static func apply(_ analysis: DocumentAnalysis, in context: ModelContext) throws {
        do {
            try applyUnsaved(analysis, in: context)
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }

    /// Praticien existant visé par un brouillon : par identifiant (sans `model(for:)`, dangereux si supprimé),
    /// sinon par nom.
    private static func resolve(_ d: PractitionerDraft, in context: ModelContext) throws -> Practitioner? {
        if let id = d.existingID,
           let found = try context.fetch(FetchDescriptor<Practitioner>(predicate: #Predicate { $0.persistentModelID == id })).first {
            return found
        }
        guard d.existingID != nil || d.existingName != nil else { return nil }
        let wanted = d.existingName ?? d.name
        return try context.fetch(FetchDescriptor<Practitioner>()).first { ExtractionMerger.samePractitioner($0.name, wanted) }
    }

    private static func applyUnsaved(_ analysis: DocumentAnalysis, in context: ModelContext) throws {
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
            case .appointment(let d):
                let a = Appointment(date: d.date)
                a.reason = d.reason
                a.practitioner = who(d.practitionerRef)
                context.insert(a)
            }
        }

        // 3. Fiche du document : date et praticien s'ils sont vides.
        let info = try context.fetch(FetchDescriptor<DocumentInfo>(predicate: #Predicate { $0.relativePath == path })).first
            ?? { let i = DocumentInfo(relativePath: path); context.insert(i); return i }()
        if info.date == nil { info.date = analysis.extracted?.date?.exactDate }
        if info.practitioner == nil { info.practitioner = practitioners["author"] }

        analysis.state = .validated
    }
}
