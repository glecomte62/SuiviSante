import Foundation
import SwiftData

@Model
final class Practitioner {
    var name: String = ""
    var specialty: String = ""
    var phone: String = ""
    var email: String = ""
    var address: String = ""
    var notes: String = ""

    init(name: String, specialty: String = "") {
        self.name = name
        self.specialty = specialty
    }
}

@Model
final class DocumentInfo {
    @Attribute(.unique) var relativePath: String
    var date: Date?
    var note: String = ""
    var practitioner: Practitioner?

    init(relativePath: String) { self.relativePath = relativePath }
}

@Model
final class LabMarker {
    @Attribute(.unique) var key: String
    var name: String
    var category: String = ""
    var unit: String = ""
    @Relationship(deleteRule: .cascade, inverse: \LabResult.marker) var results: [LabResult] = []

    init(name: String, category: String = "", unit: String = "") {
        self.key = TextNormalizer.key(name)
        self.name = name
        self.category = category
        self.unit = unit
    }
}

@Model
final class LabReport {
    var date: Date
    var laboratory: String = ""
    var sourcePath: String?
    var fromHistory: Bool = false
    var notes: String = ""
    @Relationship(deleteRule: .cascade, inverse: \LabResult.report) var results: [LabResult] = []

    init(date: Date, laboratory: String = "", sourcePath: String? = nil, fromHistory: Bool = false) {
        self.date = date
        self.laboratory = laboratory
        self.sourcePath = sourcePath
        self.fromHistory = fromHistory
    }

    var outOfRangeCount: Int { results.filter { $0.status == .high || $0.status == .low }.count }
}

@Model
final class LabResult {
    var value: Double
    var valueText: String
    var unit: String = ""
    var low: Double?
    var high: Double?
    var referenceText: String = ""
    var marker: LabMarker?
    var report: LabReport?

    init(value: Double, valueText: String, unit: String, referenceText: String) {
        self.value = value
        self.valueText = valueText
        self.unit = unit
        self.referenceText = referenceText
        let range = ReferenceRange.parse(referenceText)
        self.low = range?.low
        self.high = range?.high
    }

    var range: ReferenceRange? { low == nil && high == nil ? nil : ReferenceRange(low: low, high: high) }
    var status: LabStatus { range?.status(of: value) ?? .unknown }
    var date: Date { report?.date ?? .distantPast }
}

@Model
final class Treatment {
    var name: String = ""
    var dosage: String = ""
    var frequency: String = ""
    var start: Date = Date()
    var end: Date?
    var prescriber: Practitioner?
    var documentPath: String?
    var notes: String = ""
    /// Code SAM du médicament choisi dans la liste belge (nil = saisie libre).
    var medicineCode: String?
    /// Principes actifs, séparés par « , » (copiés de la liste au moment du choix).
    var activeSubstances: String = ""

    init(name: String) { self.name = name }

    var substanceList: [String] {
        activeSubstances.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    var isOngoing: Bool { end.map { $0 >= Calendar.current.startOfDay(for: Date()) } ?? true }
}

@Model
final class MeasureType {
    var name: String
    var unit: String
    var symbol: String
    var colorName: String
    var sortOrder: Int = 0
    /// Type de donnée de l'app Santé associé (clé de `HealthKind`).
    var healthKey: String?
    @Relationship(deleteRule: .cascade, inverse: \Measure.type) var measures: [Measure] = []

    init(name: String, unit: String, symbol: String, colorName: String, sortOrder: Int = 0) {
        self.name = name
        self.unit = unit
        self.symbol = symbol
        self.colorName = colorName
        self.sortOrder = sortOrder
    }
}

@Model
final class Measure {
    var date: Date
    var value: Double
    var note: String = ""
    /// Identifiant de la donnée importée (ex. app Santé), pour ne pas l'importer deux fois.
    var sourceID: String?
    var type: MeasureType?

    init(date: Date, value: Double, type: MeasureType) {
        self.date = date
        self.value = value
        self.type = type
    }
}

@Model
final class Appointment {
    var date: Date
    var reason: String = ""
    var place: String = ""
    var notes: String = ""
    var done: Bool = false
    var practitioner: Practitioner?

    init(date: Date, reason: String = "") {
        self.date = date
        self.reason = reason
    }
}

@Model
final class Reminder {
    var title: String
    var dueDate: Date
    var recurrenceKind: String = "none"
    var recurrenceValue: Int = 0
    var active: Bool = true
    var notes: String = ""
    var practitioner: Practitioner?

    init(title: String, dueDate: Date, recurrence: Recurrence = .none) {
        self.title = title
        self.dueDate = dueDate
        self.recurrence = recurrence
    }

    var recurrence: Recurrence {
        get { Recurrence(kind: recurrenceKind, value: recurrenceValue) }
        set { recurrenceKind = newValue.kind; recurrenceValue = newValue.value }
    }

    /// Marque le rappel comme fait : avance l'échéance d'une période, ou le désactive s'il n'est pas récurrent.
    func markDone(on day: Date = Date()) {
        if let next = ReminderSchedule.next(after: max(dueDate, Calendar.current.startOfDay(for: day)), recurrence: recurrence) {
            dueDate = next
        } else {
            active = false
        }
    }
}

@Model
final class Vaccination {
    var target: String
    var vaccineName: String = ""
    var date: Date
    var lot: String = ""
    var notes: String = ""
    var documentPath: String?
    var practitioner: Practitioner?

    init(target: String, vaccineName: String, date: Date) {
        self.target = target
        self.vaccineName = vaccineName
        self.date = date
    }

    var targetInfo: VaccineTarget { VaccineTarget.find(target) ?? VaccineTarget.all.last! }
}

@Model
final class HealthEvent {
    var kindRaw: String = HealthEventKind.other.rawValue
    var year: Int?
    var month: Int?
    var day: Int?
    var title: String = ""
    var summary: String = ""
    var documentPath: String?
    /// « manual » ou « detected ».
    var origin: String = HealthEvent.manualOrigin
    static let manualOrigin = "manual"
    static let detectedOrigin = "detected"
    var practitioner: Practitioner?

    init(kind: HealthEventKind, date: PartialDate?, title: String) {
        self.kindRaw = kind.rawValue
        self.title = title
        self.partialDate = date
    }

    var kind: HealthEventKind {
        get { HealthEventKind(rawValue: kindRaw) ?? .other }
        set { kindRaw = newValue.rawValue }
    }

    var partialDate: PartialDate? {
        get { year.flatMap { PartialDate(year: $0, month: month, day: day) } }
        set { year = newValue?.year; month = newValue?.month; day = newValue?.day }
    }

    var isDetected: Bool { origin == HealthEvent.detectedOrigin }
}

enum AnalysisState: String, Codable { case pending, validated, ignored, failed }
enum AnalysisEngine: String, Codable { case apple, rules }

@Model
final class DocumentAnalysis {
    @Attribute(.unique) var relativePath: String
    var stateRaw: String = AnalysisState.pending.rawValue
    var analyzedAt: Date = Date()
    var engineRaw: String = AnalysisEngine.rules.rawValue
    var fingerprint: String = ""
    var failureReason: String = ""
    var usedOCR: Bool = false
    var proposalsData: Data = Data()
    var extractedData: Data = Data()

    init(relativePath: String, fingerprint: String, engine: AnalysisEngine) {
        self.relativePath = relativePath
        self.fingerprint = fingerprint
        self.engineRaw = engine.rawValue
    }

    var state: AnalysisState {
        get { AnalysisState(rawValue: stateRaw) ?? .pending }
        set { stateRaw = newValue.rawValue }
    }

    var engine: AnalysisEngine {
        get { AnalysisEngine(rawValue: engineRaw) ?? .rules }
        set { engineRaw = newValue.rawValue }
    }

    var proposals: [Proposal] {
        get { ((try? JSONDecoder().decode([LossyProposal].self, from: proposalsData)) ?? []).compactMap(\.value) }
        set { proposalsData = (try? JSONEncoder().encode(newValue)) ?? Data() }
    }

    var extracted: ExtractedDocument? {
        get { try? JSONDecoder().decode(ExtractedDocument.self, from: extractedData) }
        set { extractedData = newValue.flatMap { try? JSONEncoder().encode($0) } ?? Data() }
    }
}

enum SchemaModels {
    static let all: [any PersistentModel.Type] = [
        Practitioner.self, DocumentInfo.self, LabMarker.self, LabReport.self, LabResult.self,
        Treatment.self, MeasureType.self, Measure.self, Appointment.self, Reminder.self, Vaccination.self,
        HealthEvent.self, DocumentAnalysis.self,
    ]
}
