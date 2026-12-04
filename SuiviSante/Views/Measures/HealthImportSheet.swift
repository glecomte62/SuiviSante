import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Import de l'export de l'app Santé de l'iPhone (export.zip / export.xml).
struct HealthImportSheet: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    enum Phase { case intro, reading, ready(HealthImportSummary), done(HealthImporter.Result), failed(String) }

    @State private var phase: Phase = .intro
    @State private var selected: Set<String> = []
    @State private var limitDate = false
    @State private var since = Calendar.current.date(byAdding: .year, value: -2, to: Date()) ?? Date()

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                ReliefIcon("heart.fill", color: .pink, size: 44)
                Text("Importer depuis l'app Santé").font(.title2.bold())
            }
            switch phase {
            case .intro: intro
            case .reading:
                HStack(spacing: 12) {
                    ProgressView()
                    Text("Lecture de l'export… (un gros export peut prendre une minute)")
                }
                .frame(maxWidth: .infinity, minHeight: 120)
            case .ready(let summary): ready(summary)
            case .done(let r):
                Label("\(r.added) valeur(s) ajoutée(s), \(r.updated) mise(s) à jour, \(r.skipped) déjà présente(s).",
                      systemImage: "checkmark.seal.fill")
                    .foregroundStyle(.green).font(.headline)
                HStack { Spacer(); Button("Fermer") { dismiss() }.keyboardShortcut(.defaultAction) }
            case .failed(let message):
                Label(message, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red)
                HStack {
                    Spacer()
                    Button("Fermer") { dismiss() }
                    Button("Choisir un autre fichier…", action: pick).keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(24)
        .frame(width: 560)
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Le Mac n'a pas d'app Santé : on passe par l'export de l'iPhone.").foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 6) {
                Label("Sur l'iPhone, ouvrez **Santé** et touchez votre photo en haut à droite.", systemImage: "1.circle.fill")
                Label("Touchez **Exporter toutes les données de santé**, puis **Exporter**.", systemImage: "2.circle.fill")
                Label("Envoyez le fichier sur ce Mac (AirDrop, iCloud Drive…).", systemImage: "3.circle.fill")
                Label("Choisissez-le ici : seules les nouvelles valeurs seront ajoutées.", systemImage: "4.circle.fill")
            }
            HStack {
                Spacer()
                Button("Annuler", role: .cancel) { dismiss() }
                Button("Choisir le fichier d'export…", action: pick).keyboardShortcut(.defaultAction)
            }
        }
    }

    @ViewBuilder
    private func ready(_ summary: HealthImportSummary) -> some View {
        let kinds = HealthKind.all.filter { summary.samples[$0.key]?.isEmpty == false }
        if kinds.isEmpty {
            Text("Aucune donnée reconnue (poids, température, tension…) dans cet export.").foregroundStyle(.orange)
        }
        ForEach(kinds) { kind in
            let samples = summary.samples[kind.key] ?? []
            Toggle(isOn: Binding(get: { selected.contains(kind.key) },
                                 set: { if $0 { selected.insert(kind.key) } else { selected.remove(kind.key) } })) {
                HStack {
                    ReliefIcon(kind.symbol, color: .named(kind.colorName), size: 26)
                    Text(kind.name)
                    Spacer()
                    Text("\(samples.count) valeur(s)").monospacedDigit()
                    if let a = samples.first?.date, let b = samples.last?.date {
                        Text("\(Fmt.day(a)) → \(Fmt.day(b))").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
        HStack {
            Toggle("Seulement depuis le", isOn: $limitDate)
            DatePicker("", selection: $since, displayedComponents: .date).labelsHidden().disabled(!limitDate)
        }
        HStack {
            Spacer()
            Button("Annuler", role: .cancel) { dismiss() }
            Button("Importer") {
                do {
                    let r = try HealthImporter.importSamples(summary, kinds: selected, since: limitDate ? since : nil, in: context)
                    phase = .done(r)
                } catch {
                    phase = .failed(error.localizedDescription)
                }
            }
            .keyboardShortcut(.defaultAction)
            .disabled(selected.isEmpty)
        }
    }

    private func pick() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.zip, .xml]
        panel.message = "Choisissez export.zip (ou exportation.zip) envoyé depuis l'iPhone, ou le fichier export.xml."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        phase = .reading
        Task.detached(priority: .userInitiated) {
            do {
                var xml = url
                var temp: URL?
                if url.pathExtension.lowercased() == "zip" {
                    xml = try HealthImporter.extractXML(fromZip: url)
                    temp = xml
                }
                defer { if let temp { try? FileManager.default.removeItem(at: temp) } }
                let summary = try HealthExportParser.parse(fileURL: xml)
                await MainActor.run {
                    selected = Set(summary.samples.filter { !$0.value.isEmpty }.keys)
                    phase = .ready(summary)
                }
            } catch {
                await MainActor.run { phase = .failed(error.localizedDescription) }
            }
        }
    }
}
