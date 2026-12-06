import Foundation

enum HealthEventKind: String, Codable, CaseIterable, Sendable, Identifiable {
    case surgery, hospitalization, consultation, exam, diagnosis, allergy, emergency, vaccination, other
    var id: String { rawValue }

    var label: String {
        switch self {
        case .surgery: "Opération"
        case .hospitalization: "Hospitalisation"
        case .consultation: "Consultation"
        case .exam: "Examen"
        case .diagnosis: "Diagnostic"
        case .allergy: "Allergie"
        case .emergency: "Urgences"
        case .vaccination: "Vaccination"
        case .other: "Autre"
        }
    }

    var symbol: String {
        switch self {
        case .surgery: "bandage.fill"
        case .hospitalization: "bed.double.fill"
        case .consultation: "stethoscope"
        case .exam: "waveform.path.ecg"
        case .diagnosis: "list.clipboard.fill"
        case .allergy: "allergens.fill"
        case .emergency: "cross.case.fill"
        case .vaccination: "syringe.fill"
        case .other: "doc.text.fill"
        }
    }

    /// Nom de couleur de la palette (`Color.named`).
    var colorName: String {
        switch self {
        case .surgery: "red"
        case .hospitalization: "orange"
        case .consultation: "blue"
        case .exam: "teal"
        case .diagnosis: "purple"
        case .allergy: "yellow"
        case .emergency: "pink"
        case .vaccination: "green"
        case .other: "gray"
        }
    }

    init(label: String) {
        let k = TextNormalizer.key(label)
        self = Self.allCases.first { TextNormalizer.key($0.label) == k } ?? .other
    }
}

enum DocumentKind: String, Codable, CaseIterable, Sendable {
    case surgeryReport, consultationReport, letter, prescription, examResult, hospitalization, emergency,
         certificate, invoice, other

    var label: String {
        switch self {
        case .surgeryReport: "Compte-rendu opératoire"
        case .consultationReport: "Compte-rendu de consultation"
        case .letter: "Courrier"
        case .prescription: "Ordonnance"
        case .examResult: "Résultat d'examen"
        case .hospitalization: "Hospitalisation"
        case .emergency: "Urgences"
        case .certificate: "Certificat"
        case .invoice: "Facture"
        case .other: "Autre"
        }
    }

    var eventKind: HealthEventKind {
        switch self {
        case .surgeryReport: .surgery
        case .consultationReport, .letter, .prescription, .certificate, .invoice: .consultation
        case .examResult: .exam
        case .hospitalization: .hospitalization
        case .emergency: .emergency
        case .other: .other
        }
    }

    init(label: String) {
        let k = TextNormalizer.key(label)
        self = Self.allCases.first { TextNormalizer.key($0.label) == k } ?? .other
    }
}

struct ExtractedPractitioner: Codable, Hashable, Sendable {
    var name: String
    var specialty: String = ""
    var address: String = ""
    var phone: String = ""
    var email: String = ""
}

struct ExtractedEvent: Codable, Hashable, Sendable {
    var kind: HealthEventKind
    var date: PartialDate?
    var title: String
    var detail: String = ""
}

struct ExtractedMedication: Codable, Hashable, Sendable {
    var name: String
    var dosage: String = ""
    var posology: String = ""
    var duration: String = ""
}

struct ExtractedFollowUp: Codable, Hashable, Sendable {
    var reason: String
    var date: PartialDate?
    var afterDays: Int?
}

/// Ce qu'on a compris d'un document (règles et/ou modèle d'Apple).
struct ExtractedDocument: Codable, Hashable, Sendable {
    var kind: DocumentKind = .other
    var date: PartialDate?
    var author: ExtractedPractitioner?
    var otherPractitioners: [ExtractedPractitioner] = []
    var events: [ExtractedEvent] = []
    var allergies: [String] = []
    var medications: [ExtractedMedication] = []
    var followUps: [ExtractedFollowUp] = []
    var summary: String = ""
}

// MARK: - Décodage tolérant (JSON persisté : champs ou cas futurs ne doivent pas bloquer les anciennes lignes)

extension HealthEventKind {
    init(from decoder: Decoder) throws {
        let raw = (try? decoder.singleValueContainer().decode(String.self)) ?? ""
        self = HealthEventKind(rawValue: raw) ?? .other
    }
}

extension DocumentKind {
    init(from decoder: Decoder) throws {
        let raw = (try? decoder.singleValueContainer().decode(String.self)) ?? ""
        self = DocumentKind(rawValue: raw) ?? .other
    }
}

extension ExtractedPractitioner {
    enum CodingKeys: String, CodingKey { case name, specialty, address, phone, email }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        specialty = try c.decodeIfPresent(String.self, forKey: .specialty) ?? ""
        address = try c.decodeIfPresent(String.self, forKey: .address) ?? ""
        phone = try c.decodeIfPresent(String.self, forKey: .phone) ?? ""
        email = try c.decodeIfPresent(String.self, forKey: .email) ?? ""
    }
}

extension ExtractedEvent {
    enum CodingKeys: String, CodingKey { case kind, date, title, detail }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        kind = try c.decodeIfPresent(HealthEventKind.self, forKey: .kind) ?? .other
        date = try c.decodeIfPresent(PartialDate.self, forKey: .date)
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        detail = try c.decodeIfPresent(String.self, forKey: .detail) ?? ""
    }
}

extension ExtractedMedication {
    enum CodingKeys: String, CodingKey { case name, dosage, posology, duration }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        dosage = try c.decodeIfPresent(String.self, forKey: .dosage) ?? ""
        posology = try c.decodeIfPresent(String.self, forKey: .posology) ?? ""
        duration = try c.decodeIfPresent(String.self, forKey: .duration) ?? ""
    }
}

extension ExtractedFollowUp {
    enum CodingKeys: String, CodingKey { case reason, date, afterDays }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        reason = try c.decodeIfPresent(String.self, forKey: .reason) ?? ""
        date = try c.decodeIfPresent(PartialDate.self, forKey: .date)
        afterDays = try c.decodeIfPresent(Int.self, forKey: .afterDays)
    }
}

extension ExtractedDocument {
    enum CodingKeys: String, CodingKey {
        case kind, date, author, otherPractitioners, events, allergies, medications, followUps, summary
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        kind = try c.decodeIfPresent(DocumentKind.self, forKey: .kind) ?? .other
        date = try c.decodeIfPresent(PartialDate.self, forKey: .date)
        author = try c.decodeIfPresent(ExtractedPractitioner.self, forKey: .author)
        otherPractitioners = try c.decodeIfPresent([ExtractedPractitioner].self, forKey: .otherPractitioners) ?? []
        events = try c.decodeIfPresent([ExtractedEvent].self, forKey: .events) ?? []
        allergies = try c.decodeIfPresent([String].self, forKey: .allergies) ?? []
        medications = try c.decodeIfPresent([ExtractedMedication].self, forKey: .medications) ?? []
        followUps = try c.decodeIfPresent([ExtractedFollowUp].self, forKey: .followUps) ?? []
        summary = try c.decodeIfPresent(String.self, forKey: .summary) ?? ""
    }
}
