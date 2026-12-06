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
        if ProcessInfo.processInfo.environment["SUIVISANTE_SNAPSHOT_TREATMENTS"] != nil {
            // Traitements d'essai : un nom exact (relié automatiquement), deux médicaments au paracétamol.
            for (name, dosage) in [("Dafalgan Forte 1 g", "1 g"), ("Dafalgan Codeine", ""), ("Atorvastatine Teva 20 mg", "")] {
                let t = Treatment(name: name)
                t.dosage = dosage
                t.frequency = "1 par jour"
                context.insert(t)
            }
        }
        try? context.save()
        var items: [SidebarItem] = [.dashboard, .history, .review, .labs, .vaccinations, .treatments, .measures, .agenda, .practitioners]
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
        if ProcessInfo.processInfo.environment["SUIVISANTE_SNAPSHOT_TREATMENTS"] != nil {
            MedicineCatalogStore.shared.loadIfNeeded()
            try? await Task.sleep(for: .seconds(2))
            if let catalog = MedicineCatalogStore.shared.catalog {
                let results = catalog.search("paracetamol codeine", limit: 5)
                let demo = VStack(alignment: .leading, spacing: 8) {
                    Text("Recherche « paracetamol codeine »").font(.headline)
                    ForEach(results) { MedicineSuggestionRow(entry: $0) }
                    Divider()
                    if let e = catalog.search("dafalgan forte 1 g").first { MedicineInfoView(entry: e) { } }
                    Divider()
                    if let e = catalog.search("influvac s junior").first { MedicineInfoView(entry: e) }
                    Divider()
                    MedicineCatalogPanel()
                }
                .padding(20).frame(width: 560).background(Color(nsColor: .windowBackgroundColor))
                let host = NSHostingView(rootView: demo)
                host.frame = NSRect(origin: .zero, size: host.fittingSize)
                let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
                window.contentView = host
                window.orderFront(nil)
                try? await Task.sleep(for: .seconds(1))
                if let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
                    host.cacheDisplay(in: host.bounds, to: rep)
                    try? rep.representation(using: .png, properties: [:])?
                        .write(to: URL(fileURLWithPath: directory).appendingPathComponent("99-medicaments.png"))
                }
            }
        }
        NSApp.terminate(nil)
    }
}
#endif
