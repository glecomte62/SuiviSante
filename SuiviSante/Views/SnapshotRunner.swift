#if DEBUG
import AppKit
import SwiftData
import SwiftUI

/// Développement uniquement : avec SUIVISANTE_SNAPSHOT=<dossier>, importe les bilans en attente puis
/// enregistre une image de chaque écran (sans autorisation d'enregistrement d'écran).
@MainActor
enum SnapshotRunner {
    static var directory: String? { ProcessInfo.processInfo.environment["SUIVISANTE_SNAPSHOT"] }

    static func run(folder: MedicalFolder, context: ModelContext, select: (SidebarItem) -> Void) async {
        guard let directory else { return }
        let imported = Set(((try? context.fetch(FetchDescriptor<LabReport>())) ?? []).compactMap(\.sourcePath))
        for url in folder.labCategories.flatMap(\.files) where url.pathExtension.lowercased() == "pdf" {
            let rel = folder.relativePath(of: url)
            guard !imported.contains(rel) else { continue }
            let parsed = LabReportParser.parse(folder.text(of: url))
            guard let date = parsed.date, !parsed.rows.isEmpty else { continue }
            try? LabImporter.importRows(parsed.rows, date: date, laboratory: parsed.laboratory, sourcePath: rel,
                                        includeHistory: true, in: context)
        }
        for url in folder.categories.filter({ TextNormalizer.key($0.name).contains("vaccin") }).flatMap(\.files) {
            for v in VaccinationTextParser.parse(folder.text(of: url)) {
                let vac = Vaccination(target: v.target, vaccineName: v.vaccineName, date: v.date)
                vac.lot = v.lot ?? ""
                vac.documentPath = folder.relativePath(of: url)
                context.insert(vac)
            }
        }
        if let zip = ProcessInfo.processInfo.environment["SUIVISANTE_SNAPSHOT_HEALTH"],
           let xml = try? HealthImporter.extractXML(fromZip: URL(fileURLWithPath: zip)),
           let summary = try? HealthExportParser.parse(fileURL: xml) {
            _ = try? HealthImporter.importSamples(summary, kinds: Set(summary.samples.keys), in: context)
        }
        try? context.save()
        var items: [SidebarItem] = [.dashboard, .labs, .vaccinations, .treatments, .measures, .agenda, .practitioners]
        if let first = folder.categories.first(where: { !$0.files.isEmpty && !CategoryStyle.isLabFolder($0.name) }) {
            items.append(.category(first.name))
        }
        for (i, item) in items.enumerated() {
            select(item)
            try? await Task.sleep(for: .seconds(2))
            guard let view = NSApp.windows.first(where: { $0.isVisible && $0.contentView != nil })?.contentView,
                  let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { continue }
            view.cacheDisplay(in: view.bounds, to: rep)
            let name = String(format: "%02d-%@.png", i, item.title.replacingOccurrences(of: " ", with: "_"))
            try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: directory).appendingPathComponent(name))
        }
        NSApp.terminate(nil)
    }
}
#endif
