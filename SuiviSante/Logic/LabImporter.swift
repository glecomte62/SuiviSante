import Foundation
import SwiftData

/// Enregistre des résultats lus (ou saisis) dans la base, avec l'historique des valeurs (antériorités).
enum LabImporter {
    enum ImportError: LocalizedError {
        case alreadyImported(String)
        var errorDescription: String? {
            switch self {
            case .alreadyImported(let path): "Ce compte-rendu a déjà été importé (\(path))."
            }
        }
    }

    @discardableResult
    static func importRows(_ rows: [ParsedRow], date: Date, laboratory: String?, sourcePath: String?,
                           includeHistory: Bool, in context: ModelContext) throws -> LabReport {
        var reports = try context.fetch(FetchDescriptor<LabReport>())
        if let sourcePath, reports.contains(where: { $0.sourcePath == sourcePath }) {
            throw ImportError.alreadyImported(sourcePath)
        }
        var markers = Dictionary(try context.fetch(FetchDescriptor<LabMarker>()).map { ($0.key, $0) },
                                 uniquingKeysWith: { a, _ in a })
        let calendar = Calendar.current
        let day = calendar.startOfDay(for: date)

        func marker(for row: ParsedRow) -> LabMarker {
            let key = TextNormalizer.key(row.name)
            if let m = markers[key] { return m }
            let m = LabMarker(name: row.name, category: row.category ?? "", unit: row.unit)
            context.insert(m)
            markers[key] = m
            return m
        }

        // Bilan principal : on complète un bilan « historique » du même jour s'il existe.
        let report: LabReport
        if let existing = reports.first(where: { $0.fromHistory && calendar.isDate($0.date, inSameDayAs: day) }) {
            report = existing
            report.fromHistory = false
        } else {
            report = LabReport(date: day)
            context.insert(report)
            reports.append(report)
        }
        report.sourcePath = sourcePath
        if let laboratory { report.laboratory = laboratory }

        for row in rows {
            let m = marker(for: row)
            if let existing = report.results.first(where: { $0.marker?.key == m.key }) {
                context.delete(existing)
                report.results.removeAll { $0 === existing }
            }
            let result = LabResult(value: row.value, valueText: row.valueText, unit: row.unit, referenceText: row.referenceText)
            context.insert(result)
            result.marker = m
            result.report = report
        }

        guard includeHistory else { try context.save(); return report }

        for row in rows {
            guard let previous = row.previous else { continue }
            let m = marker(for: row)
            let target: LabReport
            if let existing = reports.first(where: { calendar.isDate($0.date, inSameDayAs: previous.date) }) {
                target = existing
            } else {
                target = LabReport(date: calendar.startOfDay(for: previous.date), laboratory: laboratory ?? "", fromHistory: true)
                context.insert(target)
                reports.append(target)
            }
            guard target !== report, !target.results.contains(where: { $0.marker?.key == m.key }) else { continue }
            let result = LabResult(value: previous.value, valueText: previous.valueText, unit: row.unit,
                                   referenceText: row.referenceText)
            context.insert(result)
            result.marker = m
            result.report = target
        }
        try context.save()
        return report
    }
}
