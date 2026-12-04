import Foundation
import SwiftData

/// Enregistre les données de l'export Santé dans les mesures, sans doublons.
enum HealthImporter {
    struct Result { var added = 0; var updated = 0; var skipped = 0 }

    private static let isoSeconds: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        return f
    }()

    private static let dayFormat: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static func sourceID(kind: HealthKind, date: Date) -> String {
        kind.dailySum ? "health:\(kind.key):\(dayFormat.string(from: date))" : "health:\(kind.key):\(isoSeconds.string(from: date))"
    }

    /// Type de mesure lié à `kind` : par clé Santé, sinon par nom, sinon créé.
    @MainActor
    static func measureType(for kind: HealthKind, in context: ModelContext) throws -> MeasureType {
        let types = try context.fetch(FetchDescriptor<MeasureType>())
        if let t = types.first(where: { $0.healthKey == kind.key }) { return t }
        if let t = types.first(where: { TextNormalizer.key($0.name) == TextNormalizer.key(kind.name) }) {
            t.healthKey = kind.key
            return t
        }
        let t = MeasureType(name: kind.name, unit: kind.unit, symbol: kind.symbol, colorName: kind.colorName,
                            sortOrder: (types.map(\.sortOrder).max() ?? 0) + 1)
        t.healthKey = kind.key
        context.insert(t)
        return t
    }

    @MainActor
    static func importSamples(_ summary: HealthImportSummary, kinds: Set<String>, since: Date? = nil,
                              in context: ModelContext) throws -> Result {
        var existing: [String: Measure] = [:]
        for m in try context.fetch(FetchDescriptor<Measure>(predicate: #Predicate { $0.sourceID != nil })) {
            if let id = m.sourceID { existing[id] = m }
        }
        var result = Result()
        for kind in HealthKind.all where kinds.contains(kind.key) {
            guard let samples = summary.samples[kind.key], !samples.isEmpty else { continue }
            let type = try measureType(for: kind, in: context)
            for sample in samples {
                if let since, sample.date < since { continue }
                let id = sourceID(kind: kind, date: sample.date)
                if let m = existing[id] {
                    if kind.dailySum, sample.value > m.value {
                        m.value = sample.value
                        result.updated += 1
                    } else {
                        result.skipped += 1
                    }
                    continue
                }
                let m = Measure(date: sample.date, value: sample.value, type: type)
                m.sourceID = id
                m.note = "App Santé"
                context.insert(m)
                existing[id] = m
                result.added += 1
            }
        }
        try context.save()
        return result
    }

    /// Extrait export.xml (ou exportation.xml) d'un export.zip dans un dossier temporaire.
    static func extractXML(fromZip zip: URL) throws -> URL {
        func run(_ args: [String], to output: FileHandle? = nil) throws -> Data {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
            p.arguments = args
            let pipe = Pipe()
            if let output { p.standardOutput = output } else { p.standardOutput = pipe }
            p.standardError = FileHandle.nullDevice
            try p.run()
            let data = output == nil ? pipe.fileHandleForReading.readDataToEndOfFile() : Data()
            p.waitUntilExit()
            guard p.terminationStatus == 0 else {
                throw HealthExportParser.ParseError.invalid("archive « \(zip.lastPathComponent) » illisible")
            }
            return data
        }
        let names = String(decoding: try run(["-Z1", zip.path]), as: UTF8.self).split(separator: "\n").map(String.init)
        guard let entry = names.first(where: { $0.hasSuffix("/export.xml") || $0 == "export.xml" })
            ?? names.first(where: { $0.hasSuffix("/exportation.xml") || $0 == "exportation.xml" }) else {
            throw HealthExportParser.ParseError.invalid("aucun fichier export.xml dans l'archive")
        }
        let dest = FileManager.default.temporaryDirectory.appendingPathComponent("suivisante-\(UUID().uuidString).xml")
        FileManager.default.createFile(atPath: dest.path, contents: nil)
        let handle = try FileHandle(forWritingTo: dest)
        defer { try? handle.close() }
        _ = try run(["-p", zip.path, entry], to: handle)
        return dest
    }
}
