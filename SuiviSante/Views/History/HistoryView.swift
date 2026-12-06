import AppKit
import SwiftData
import SwiftUI

enum HistoryGrouping {
    struct Group<T> { var title: String; var items: [T] }

    /// Années décroissantes, événements du plus récent au plus ancien, sans date à la fin.
    static func groups<T>(_ items: [T], date: (T) -> PartialDate?) -> [Group<T>] {
        let dated = items.filter { date($0) != nil }.sorted { date($0)! > date($1)! }
        var out: [Group<T>] = []
        for item in dated {
            let title = "\(date(item)!.year)"
            if out.last?.title == title { out[out.count - 1].items.append(item) } else { out.append(Group(title: title, items: [item])) }
        }
        let undated = items.filter { date($0) == nil }
        if !undated.isEmpty { out.append(Group(title: "Date à compléter", items: undated)) }
        return out
    }
}

struct HistoryView: View {
    @Environment(MedicalFolder.self) private var folder
    @Query(sort: [SortDescriptor(\HealthEvent.year, order: .reverse), SortDescriptor(\HealthEvent.title)])
    private var events: [HealthEvent]
    @Query(sort: \Practitioner.name) private var practitioners: [Practitioner]
    @State private var kindFilter: HealthEventKind?
    @State private var practitionerFilter: Practitioner?
    @State private var editing: HealthEvent?
    @State private var creating = false

    var body: some View {
        let allergies = events.filter { $0.kind == .allergy }
        let shown = events.filter { e in
            e.kind != .allergy && (kindFilter == nil || e.kind == kindFilter) &&
                (practitionerFilter == nil || e.practitioner == practitionerFilter)
        }
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    PageHeader(title: "Historique médical", subtitle: "\(shown.count) événement(s)",
                               symbol: "clock.arrow.circlepath", color: .brown)
                    Picker("Type", selection: $kindFilter) {
                        Text("Tous les types").tag(HealthEventKind?.none)
                        ForEach(HealthEventKind.allCases.filter { $0 != .allergy }) { Text($0.label).tag(Optional($0)) }
                    }.fixedSize()
                    Picker("Praticien", selection: $practitionerFilter) {
                        Text("Tous les praticiens").tag(Practitioner?.none)
                        ForEach(practitioners) { Text($0.name).tag(Optional($0)) }
                    }.fixedSize()
                    Button { creating = true } label: { Label("Nouvel événement", systemImage: "plus.circle.fill") }
                }
                if !allergies.isEmpty {
                    Card(title: "Allergies", symbol: HealthEventKind.allergy.symbol, color: .yellow) {
                        HStack {
                            ForEach(allergies) { a in
                                Button { editing = a } label: {
                                    Text(a.title).font(.title3.bold()).padding(.horizontal, 10).padding(.vertical, 4)
                                        .background(Capsule().fill(Color.yellow.opacity(0.2)))
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Modifier \(a.title)")
                            }
                            Spacer()
                        }
                    }
                }
                if shown.isEmpty {
                    EmptyHint(text: kindFilter != nil || practitionerFilter != nil
                              ? "Aucun événement pour ce filtre."
                              : "Aucun événement. Analysez vos documents dans « À vérifier ».", symbol: "clock")
                }
                ForEach(HistoryGrouping.groups(shown, date: \.partialDate), id: \.title) { group in
                    Text(group.title).font(.title2.bold()).padding(.top, 6)
                    ForEach(group.items) { e in
                        EventCard(event: e, folder: folder) { editing = e }
                    }
                }
            }
            .padding()
        }
        .sheet(isPresented: $creating) { HealthEventEditor(event: nil) }
        .sheet(item: $editing) { HealthEventEditor(event: $0) }
    }
}

private struct EventCard: View {
    var event: HealthEvent
    var folder: MedicalFolder
    var onEdit: () -> Void
    @Environment(AnalysisQueue.self) private var queue
    @Environment(\.modelContext) private var context

    var body: some View {
        let color = Color.named(event.kind.colorName)
        HStack(alignment: .top, spacing: 14) {
            ReliefIcon(event.kind.symbol, color: color, size: 36)
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(event.title).font(.headline)
                    if event.isDetected {
                        Text("détecté").font(.caption2).padding(.horizontal, 6).padding(.vertical, 2)
                            .background(Capsule().fill(color.opacity(0.15)))
                    }
                }
                Text([event.partialDate?.display ?? "Date à compléter", event.kind.label, event.practitioner?.name ?? ""]
                    .filter { !$0.isEmpty }.joined(separator: " · ")).foregroundStyle(.secondary)
                if !event.summary.isEmpty { Text(event.summary).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer()
            if let path = event.documentPath {
                let url = folder.url(forRelativePath: path)
                let placeholder = url.deletingLastPathComponent().appendingPathComponent(".\(url.lastPathComponent).icloud")
                let exists = FileManager.default.fileExists(atPath: url.path)
                    || FileManager.default.fileExists(atPath: placeholder.path)
                Button { NSWorkspace.shared.open(url) } label: {
                    Label("Document", systemImage: "doc.text")
                }
                .disabled(!exists)
                .accessibilityLabel("Ouvrir le document de \(event.title)")
                .help(exists ? "Ouvrir le document" : "Document introuvable")
                Button { queue.start([url], folder: folder, context: context) } label: {
                    Label("Réanalyser le document", systemImage: "arrow.clockwise")
                }
                .disabled(!exists || !DocumentReader.isSupported(url) || queue.current == url || queue.isWaiting(url))
                .accessibilityLabel("Réanalyser le document de \(event.title)")
                .help("Refaire l'analyse du document : la date corrigée remplacera celle de cet événement après validation")
            }
            Button("Modifier…", action: onEdit).accessibilityLabel("Modifier \(event.title)")
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.background)
            .shadow(color: .black.opacity(0.1), radius: 5, y: 2))
    }
}
