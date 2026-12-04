import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct LabEntryRequest: Identifiable {
    var id = UUID()
    var url: URL?
}

struct LabsView: View {
    enum Mode: String, CaseIterable { case themes = "Thèmes", markers = "Marqueurs", reports = "Bilans", table = "Tableau" }

    @Environment(MedicalFolder.self) private var folder
    @Query(sort: \LabReport.date, order: .reverse) private var reports: [LabReport]
    @State private var mode: Mode = .themes
    @State private var entry: LabEntryRequest?
    @State private var errorMessage: String?

    private var pendingFiles: [URL] {
        let imported = Set(reports.compactMap(\.sourcePath))
        return folder.labCategories.flatMap(\.files)
            .filter { $0.pathExtension.lowercased() == "pdf" && !imported.contains(folder.relativePath(of: $0)) }
            .filter { !$0.lastPathComponent.localizedCaseInsensitiveContains("facture") }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                PageHeader(title: "Analyses", subtitle: "\(reports.count) bilan(s)", symbol: "drop.fill", color: .red)
                Picker("", selection: $mode) {
                    ForEach(Mode.allCases, id: \.self) { Text($0.rawValue) }
                }
                .pickerStyle(.segmented)
                .frame(width: 360)
                Menu {
                    Button("Importer un compte-rendu PDF…", action: pickPDF)
                    Button("Saisir un bilan à la main…") { entry = LabEntryRequest(url: nil) }
                } label: {
                    Label("Ajouter", systemImage: "plus.circle.fill")
                }
                .fixedSize()
            }
            if !pendingFiles.isEmpty {
                PendingBanner(files: pendingFiles) { entry = LabEntryRequest(url: $0) }
            }
            switch mode {
            case .themes: ThemesPane()
            case .markers: MarkersPane()
            case .reports: ReportsPane()
            case .table: LabComparisonView()
            }
        }
        .padding()
        .sheet(item: $entry) { LabEntrySheet(url: $0.url) }
        .alert("Erreur", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("OK") {}
        } message: { Text(errorMessage ?? "") }
    }

    private func pickPDF() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.pdf]
        panel.message = "Choisissez un compte-rendu de prise de sang. Il sera rangé dans votre dossier de prises de sang."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let categoryName: String
            if let lab = folder.labCategories.first {
                categoryName = lab.name
            } else {
                categoryName = "PRISE DE SANG"
                try folder.createCategory(categoryName)
            }
            let copy = try folder.importFiles([url], into: categoryName).first
            entry = LabEntryRequest(url: copy)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private struct PendingBanner: View {
    var files: [URL]
    var onImport: (URL) -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            ReliefIcon("tray.and.arrow.down.fill", color: .orange, size: 30)
            VStack(alignment: .leading, spacing: 6) {
                Text(files.count == 1 ? "1 compte-rendu à importer" : "\(files.count) comptes-rendus à importer")
                    .font(.headline)
                ForEach(files, id: \.self) { url in
                    HStack {
                        Text(url.lastPathComponent).foregroundStyle(.secondary)
                        Button("Importer") { onImport(url) }.controlSize(.small)
                    }
                }
            }
            Spacer()
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12).fill(.orange.opacity(0.12)))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.orange.opacity(0.4)))
    }
}

// MARK: - Marqueurs

extension LabMarker {
    var sortedResults: [LabResult] { results.sorted { $0.date < $1.date } }
    var latest: LabResult? { results.max { $0.date < $1.date } }
    var categoryLabel: String { category.isEmpty ? "Autres" : category }
}

struct MarkersPane: View {
    @Query(sort: \LabMarker.name) private var markers: [LabMarker]
    @State private var selection: LabMarker.ID?
    @State private var onlyAbnormal = false

    private var groups: [(String, [LabMarker])] {
        let shown = markers.filter { !$0.results.isEmpty && (!onlyAbnormal || ($0.latest?.status.isAbnormal ?? false)) }
        return Dictionary(grouping: shown, by: \.categoryLabel)
            .map { ($0.key, $0.value) }
            .sorted { $0.0.localizedStandardCompare($1.0) == .orderedAscending }
    }

    var body: some View {
        HSplitView {
            VStack(alignment: .leading) {
                Toggle("Hors normes uniquement", isOn: $onlyAbnormal).toggleStyle(.switch).controlSize(.small)
                List(selection: $selection) {
                    ForEach(groups, id: \.0) { group in
                        Section(group.0) {
                            ForEach(group.1) { MarkerRow(marker: $0).tag($0.id) }
                        }
                    }
                }
                .overlay { if markers.isEmpty { EmptyHint(text: "Aucune analyse importée", symbol: "drop") } }
            }
            .onAppear {
                if selection == nil {
                    selection = (groups.flatMap(\.1).first { $0.latest?.status.isAbnormal ?? false } ?? groups.first?.1.first)?.id
                }
            }
            .frame(minWidth: 300, idealWidth: 340)
            Group {
                if let selection, let marker = markers.first(where: { $0.id == selection }) {
                    MarkerChartView(marker: marker)
                } else {
                    EmptyHint(text: "Sélectionnez un marqueur pour voir sa courbe", symbol: "chart.xyaxis.line")
                }
            }
            .frame(minWidth: 420, maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

struct MarkerRow: View {
    var marker: LabMarker

    var body: some View {
        let sorted = marker.sortedResults
        let last = sorted.last
        HStack {
            StatusDot(status: last?.status ?? .unknown)
            Text(marker.name).lineLimit(1)
            Spacer()
            if sorted.count >= 2, let last {
                let prev = sorted[sorted.count - 2].value
                Image(systemName: last.value > prev ? "arrow.up.right" : last.value < prev ? "arrow.down.right" : "arrow.right")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if let last {
                Text("\(last.valueText) \(last.unit)")
                    .font(.callout.monospacedDigit())
                    .foregroundStyle(last.status.isAbnormal ? last.status.color : .primary)
            }
        }
    }
}

// MARK: - Bilans

struct ReportsPane: View {
    @Environment(MedicalFolder.self) private var folder
    @Environment(\.modelContext) private var context
    @Query(sort: \LabReport.date, order: .reverse) private var reports: [LabReport]
    @State private var selection: LabReport.ID?
    @State private var confirmDelete = false

    var body: some View {
        HSplitView {
            List(reports, selection: $selection) { report in
                HStack {
                    ReliefIcon(report.fromHistory ? "clock.arrow.circlepath" : "drop.fill",
                               color: report.fromHistory ? .gray : .red, size: 26)
                    VStack(alignment: .leading) {
                        Text(Fmt.day(report.date)).font(.headline)
                        Text(report.fromHistory ? "Historique (antériorités)" : (report.laboratory.isEmpty ? "Saisie" : report.laboratory))
                            .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer()
                    Text("\(report.results.count)").foregroundStyle(.secondary)
                    if report.outOfRangeCount > 0 {
                        Text("\(report.outOfRangeCount)")
                            .font(.caption.bold()).foregroundStyle(.white)
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(Capsule().fill(.red.gradient))
                    }
                }
                .tag(report.id)
            }
            .frame(minWidth: 260, idealWidth: 300)
            .onAppear { if selection == nil { selection = reports.first?.id } }
            Group {
                if let selection, let report = reports.first(where: { $0.id == selection }) {
                    reportDetail(report)
                } else {
                    EmptyHint(text: "Sélectionnez un bilan", symbol: "list.bullet.clipboard")
                }
            }
            .frame(minWidth: 420, maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    @ViewBuilder
    private func reportDetail(_ report: LabReport) -> some View {
        VStack(alignment: .leading) {
            HStack {
                Text("Bilan du \(Fmt.day(report.date))").font(.title2.bold())
                if report.fromHistory { Text("Historique").font(.caption.bold()).padding(4).background(Capsule().fill(.gray.opacity(0.2))) }
                Spacer()
                if let path = report.sourcePath {
                    Button { NSWorkspace.shared.open(folder.url(forRelativePath: path)) } label: {
                        Label("Ouvrir le PDF", systemImage: "doc.richtext")
                    }
                }
                Button(role: .destructive) { confirmDelete = true } label: { Label("Supprimer", systemImage: "trash") }
            }
            Table(report.results.sorted { ($0.marker?.categoryLabel ?? "", $0.marker?.name ?? "") < ($1.marker?.categoryLabel ?? "", $1.marker?.name ?? "") }) {
                TableColumn("") { StatusDot(status: $0.status) }.width(16)
                TableColumn("Analyse") { Text($0.marker?.name ?? "?") }
                TableColumn("Résultat") { r in
                    Text("\(r.valueText) \(r.unit)").monospacedDigit().foregroundStyle(r.status.isAbnormal ? r.status.color : .primary)
                }
                TableColumn("Référence") { Text($0.referenceText).foregroundStyle(.secondary) }
                TableColumn("Catégorie") { Text($0.marker?.categoryLabel ?? "").foregroundStyle(.secondary) }
            }
        }
        .padding(.leading, 8)
        .confirmationDialog("Supprimer ce bilan et ses \(report.results.count) valeurs ?", isPresented: $confirmDelete) {
            Button("Supprimer", role: .destructive) {
                selection = nil
                context.delete(report)
                try? context.save()
            }
        } message: { Text("Le fichier PDF n'est pas supprimé ; il pourra être réimporté.") }
    }
}
