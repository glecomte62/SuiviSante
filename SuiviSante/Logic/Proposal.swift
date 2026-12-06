import Foundation
import SwiftData

/// Référence locale d'un praticien dans un lot de propositions (« author », « p1 »…).
typealias PractitionerRef = String

/// Références communes à l'appariement et à l'application des propositions.
enum PractitionerRefs {
    /// Praticien auteur du document.
    static let author: PractitionerRef = "author"
}

struct PractitionerDraft: Codable, Hashable, Sendable {
    var ref: PractitionerRef
    /// Praticien existant à compléter ; nil = nouveau praticien.
    var existingID: PersistentIdentifier?
    var existingName: String?
    var name: String
    var specialty: String = ""
    var address: String = ""
    var phone: String = ""
    var email: String = ""
    var isNew: Bool { existingID == nil && existingName == nil }
}

struct EventDraft: Codable, Hashable, Sendable {
    var kind: HealthEventKind
    var date: PartialDate?
    var title: String
    var summary: String
    var practitionerRef: PractitionerRef?
    /// Événement détecté existant (même document) que cette proposition corrige au lieu d'en créer un nouveau.
    var replacesEventID: PersistentIdentifier?
    /// Date de l'événement remplacé, pour l'affichage.
    var previousDate: PartialDate?
}

struct TreatmentDraft: Codable, Hashable, Sendable {
    var name: String
    var dosage: String = ""
    var frequency: String = ""
    var start: Date
    var durationDays: Int?
    var medicineCode: String?
    var activeSubstances: String = ""
    var practitionerRef: PractitionerRef?
}

struct ReminderDraft: Codable, Hashable, Sendable {
    var title: String
    var due: Date
    var practitionerRef: PractitionerRef?
}

struct AppointmentDraft: Codable, Hashable, Sendable {
    var reason: String
    var date: Date
    var practitionerRef: PractitionerRef?
}

struct Proposal: Codable, Hashable, Identifiable, Sendable {
    enum Item: Codable, Hashable, Sendable {
        case event(EventDraft)
        case practitioner(PractitionerDraft)
        case treatment(TreatmentDraft)
        case reminder(ReminderDraft)
        case appointment(AppointmentDraft)
    }

    var id = UUID()
    var selected = true
    var item: Item
}

// Décodage tolérant : les champs absents prennent leur valeur par défaut
// (les initialiseurs membres restent disponibles car ces init sont dans des extensions).

extension PractitionerDraft {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        ref = try c.decodeIfPresent(String.self, forKey: .ref) ?? UUID().uuidString
        existingID = try? c.decodeIfPresent(PersistentIdentifier.self, forKey: .existingID)
        existingName = try c.decodeIfPresent(String.self, forKey: .existingName)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        specialty = try c.decodeIfPresent(String.self, forKey: .specialty) ?? ""
        address = try c.decodeIfPresent(String.self, forKey: .address) ?? ""
        phone = try c.decodeIfPresent(String.self, forKey: .phone) ?? ""
        email = try c.decodeIfPresent(String.self, forKey: .email) ?? ""
    }
}

extension EventDraft {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        kind = (try? c.decodeIfPresent(HealthEventKind.self, forKey: .kind)) ?? .other
        date = try? c.decodeIfPresent(PartialDate.self, forKey: .date)
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        summary = try c.decodeIfPresent(String.self, forKey: .summary) ?? ""
        practitionerRef = try c.decodeIfPresent(String.self, forKey: .practitionerRef)
        replacesEventID = try? c.decodeIfPresent(PersistentIdentifier.self, forKey: .replacesEventID)
        previousDate = try? c.decodeIfPresent(PartialDate.self, forKey: .previousDate)
    }
}

extension TreatmentDraft {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        dosage = try c.decodeIfPresent(String.self, forKey: .dosage) ?? ""
        frequency = try c.decodeIfPresent(String.self, forKey: .frequency) ?? ""
        start = try c.decodeIfPresent(Date.self, forKey: .start) ?? Date()
        durationDays = try c.decodeIfPresent(Int.self, forKey: .durationDays)
        medicineCode = try c.decodeIfPresent(String.self, forKey: .medicineCode)
        activeSubstances = try c.decodeIfPresent(String.self, forKey: .activeSubstances) ?? ""
        practitionerRef = try c.decodeIfPresent(String.self, forKey: .practitionerRef)
    }
}

extension ReminderDraft {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        due = try c.decodeIfPresent(Date.self, forKey: .due) ?? Date()
        practitionerRef = try c.decodeIfPresent(String.self, forKey: .practitionerRef)
    }
}

extension AppointmentDraft {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        reason = try c.decodeIfPresent(String.self, forKey: .reason) ?? ""
        date = try c.decodeIfPresent(Date.self, forKey: .date) ?? Date()
        practitionerRef = try c.decodeIfPresent(String.self, forKey: .practitionerRef)
    }
}

extension Proposal {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        selected = try c.decodeIfPresent(Bool.self, forKey: .selected) ?? true
        item = try c.decode(Item.self, forKey: .item)
    }
}

/// Enveloppe permettant de sauter les propositions illisibles sans perdre tout le tableau.
struct LossyProposal: Decodable {
    let value: Proposal?
    init(from decoder: Decoder) throws { value = try? Proposal(from: decoder) }
}
