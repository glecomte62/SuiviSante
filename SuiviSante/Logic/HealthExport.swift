import Foundation

/// Type de donnée de l'app Santé repris dans les mesures.
struct HealthKind: Identifiable {
    var key: String
    var hkType: String
    var name: String
    var unit: String
    var symbol: String
    var colorName: String
    var dailySum = false
    /// Conversion (valeur, unité Santé) → valeur dans `unit` ; nil = unité non gérée.
    var convert: (Double, String) -> Double?
    var id: String { key }

    private static func percent(_ v: Double, _ u: String) -> Double? { v <= 1 ? v * 100 : v }

    static let all: [HealthKind] = [
        HealthKind(key: "weight", hkType: "HKQuantityTypeIdentifierBodyMass", name: "Poids", unit: "kg",
                   symbol: "scalemass.fill", colorName: "blue") { v, u in
            switch u { case "kg": v; case "lb": v * 0.45359237; case "g": v / 1000; case "st": v * 6.35029318; default: nil }
        },
        HealthKind(key: "temperature", hkType: "HKQuantityTypeIdentifierBodyTemperature", name: "Température", unit: "°C",
                   symbol: "thermometer.medium", colorName: "orange") { v, u in
            switch u { case "degC": v; case "degF": (v - 32) * 5 / 9; default: nil }
        },
        HealthKind(key: "systolic", hkType: "HKQuantityTypeIdentifierBloodPressureSystolic", name: "Tension systolique",
                   unit: "mmHg", symbol: "heart.text.square.fill", colorName: "red") { v, u in u == "mmHg" ? v : nil },
        HealthKind(key: "diastolic", hkType: "HKQuantityTypeIdentifierBloodPressureDiastolic", name: "Tension diastolique",
                   unit: "mmHg", symbol: "heart.text.square", colorName: "pink") { v, u in u == "mmHg" ? v : nil },
        HealthKind(key: "resting_hr", hkType: "HKQuantityTypeIdentifierRestingHeartRate", name: "Fréquence cardiaque au repos",
                   unit: "bpm", symbol: "heart.circle.fill", colorName: "red") { v, u in u == "count/min" ? v : nil },
        HealthKind(key: "spo2", hkType: "HKQuantityTypeIdentifierOxygenSaturation", name: "Saturation en oxygène",
                   unit: "%", symbol: "lungs.fill", colorName: "cyan") { v, u in u == "%" ? percent(v, u) : nil },
        HealthKind(key: "glucose", hkType: "HKQuantityTypeIdentifierBloodGlucose", name: "Glycémie capillaire", unit: "mg/dL",
                   symbol: "drop.fill", colorName: "purple") { v, u in
            u == "mg/dL" ? v : (u.hasPrefix("mmol") ? v * 18.016 : nil)
        },
        HealthKind(key: "height", hkType: "HKQuantityTypeIdentifierHeight", name: "Taille", unit: "cm",
                   symbol: "ruler.fill", colorName: "gray") { v, u in
            switch u { case "cm": v; case "m": v * 100; case "ft": v * 30.48; case "in": v * 2.54; default: nil }
        },
        HealthKind(key: "body_fat", hkType: "HKQuantityTypeIdentifierBodyFatPercentage", name: "Masse grasse", unit: "%",
                   symbol: "figure.arms.open", colorName: "yellow") { v, u in u == "%" ? percent(v, u) : nil },
        HealthKind(key: "steps", hkType: "HKQuantityTypeIdentifierStepCount", name: "Pas", unit: "pas",
                   symbol: "figure.walk", colorName: "green", dailySum: true) { v, u in u == "count" ? v : nil },
    ]

    static func find(_ key: String) -> HealthKind? { all.first { $0.key == key } }
}

struct HealthSample: Equatable {
    var date: Date
    var value: Double
}

struct HealthImportSummary {
    /// Échantillons par clé de `HealthKind`, triés par date.
    var samples: [String: [HealthSample]] = [:]
}

/// Lecture en flux de l'export de l'app Santé (export.xml / exportation.xml).
enum HealthExportParser {
    enum ParseError: LocalizedError {
        case invalid(String)
        var errorDescription: String? {
            switch self { case .invalid(let m): "Fichier d'export Santé illisible : \(m)" }
        }
    }

    static func parse(stream: InputStream) throws -> HealthImportSummary {
        let delegate = Delegate()
        let parser = XMLParser(stream: stream)
        parser.shouldResolveExternalEntities = false
        parser.delegate = delegate
        guard parser.parse() else {
            throw ParseError.invalid(parser.parserError?.localizedDescription ?? "erreur inconnue")
        }
        return delegate.summary()
    }

    static func parse(fileURL: URL) throws -> HealthImportSummary {
        guard let stream = InputStream(url: fileURL) else { throw ParseError.invalid(fileURL.lastPathComponent) }
        return try parse(stream: stream)
    }

    private final class Delegate: NSObject, XMLParserDelegate {
        private let kinds = Dictionary(uniqueKeysWithValues: HealthKind.all.map { ($0.hkType, $0) })
        private var samples: [String: [HealthSample]] = [:]
        /// Pas : jour → source → somme.
        private var steps: [Date: [String: Double]] = [:]
        private let calendar = Calendar.current
        private let formatter: DateFormatter = {
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.dateFormat = "yyyy-MM-dd HH:mm:ss Z"
            return f
        }()

        func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?,
                    attributes a: [String: String] = [:]) {
            guard name == "Record", let type = a["type"], let kind = kinds[type],
                  let raw = a["value"].flatMap(Double.init), let start = a["startDate"].flatMap(formatter.date(from:)),
                  let value = kind.convert(raw, a["unit"] ?? "") else { return }
            if kind.dailySum {
                let day = calendar.startOfDay(for: start)
                steps[day, default: [:]][a["sourceName"] ?? "", default: 0] += value
            } else {
                samples[kind.key, default: []].append(HealthSample(date: start, value: value))
            }
        }

        func summary() -> HealthImportSummary {
            var result = samples.mapValues { $0.sorted { $0.date < $1.date } }
            if !steps.isEmpty {
                result["steps"] = steps.map { HealthSample(date: $0.key, value: $0.value.values.max() ?? 0) }
                    .sorted { $0.date < $1.date }
            }
            return HealthImportSummary(samples: result)
        }
    }
}
