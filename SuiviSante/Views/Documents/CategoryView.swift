import SwiftData
import SwiftUI

struct DocumentItem: Identifiable, Hashable {
    var url: URL
    var relativePath: String
    var date: Date
    var practitionerName: String?
    var note: String
    var id: URL { url }
}

/// Construit les éléments affichés (date du document si renseignée, sinon date de modification).
@MainActor
func documentItems(_ urls: [URL], folder: MedicalFolder, infos: [DocumentInfo]) -> [DocumentItem] {
    let byPath = Dictionary(infos.map { ($0.relativePath, $0) }, uniquingKeysWith: { a, _ in a })
    return urls.map { url in
        let rel = folder.relativePath(of: url)
        let info = byPath[rel]
        let modified = (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
        return DocumentItem(url: url, relativePath: rel, date: info?.date ?? modified,
                            practitionerName: info?.practitioner?.name, note: info?.note ?? "")
    }.sorted { $0.date > $1.date }
}

struct CategoryView: View {
    var category: FolderCategory
    @Environment(MedicalFolder.self) private var folder
    @Environment(AnalysisQueue.self) private var queue
    @Environment(\.modelContext) private var context
    @Query private var infos: [DocumentInfo]
    @Query private var analyses: [DocumentAnalysis]
    @State private var selection: URL?
    @State private var search = ""
    @State private var isTargeted = false
    @State private var errorMessage: String?

    private var items: [DocumentItem] {
        let all = documentItems(category.files, folder: folder, infos: infos)
        let q = search.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return all }
        return all.filter {
            $0.url.lastPathComponent.localizedCaseInsensitiveContains(q) || $0.note.localizedCaseInsensitiveContains(q)
                || ($0.practitionerName?.localizedCaseInsensitiveContains(q) ?? false)
                || folder.text(of: $0.url).localizedCaseInsensitiveContains(q)
        }
    }

    /// État de chaque analyse par chemin (lit seulement `stateRaw`, jamais le JSON des propositions).
    private var states: [String: AnalysisState] {
        Dictionary(analyses.map { ($0.relativePath, $0.state) }, uniquingKeysWith: { a, _ in a })
    }

    var body: some View {
        let style = folder.style(for: category.name)
        let states = states
        HSplitView {
            VStack(alignment: .leading, spacing: 0) {
                PageHeader(title: category.name.capitalized, subtitle: "\(category.files.count) document(s)",
                           symbol: style.symbol, color: .named(style.colorName))
                    .padding()
                List(items, selection: $selection) { item in
                    DocumentRow(item: item, style: style, state: states[item.relativePath],
                                busy: queue.current == item.url || queue.isWaiting(item.url)) {
                        queue.start([item.url], folder: folder, context: context)
                    }
                    .tag(item.url)
                        .contextMenu {
                            Button("Ouvrir") { NSWorkspace.shared.open(item.url) }
                            Button("Afficher dans le Finder") { NSWorkspace.shared.activateFileViewerSelecting([item.url]) }
                            if DocumentReader.isSupported(item.url) {
                                Button("Analyser / réanalyser") { queue.start([item.url], folder: folder, context: context) }
                            }
                        }
                }
                .overlay {
                    if category.files.isEmpty {
                        EmptyHint(text: "Glissez des documents ici", symbol: "tray.and.arrow.down")
                    } else if items.isEmpty {
                        ContentUnavailableView.search(text: search)
                    }
                }
            }
            .frame(minWidth: 300, idealWidth: 360)
            .overlay {
                if isTargeted {
                    RoundedRectangle(cornerRadius: 12).strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 3, dash: [8]))
                        .padding(6)
                }
            }
            .dropDestination(for: URL.self) { urls, _ in
                do {
                    let copies = try folder.importFiles(urls.filter(\.isFileURL), into: category.name)
                    selection = copies.first
                    return true
                } catch {
                    errorMessage = error.localizedDescription
                    return false
                }
            } isTargeted: { isTargeted = $0 }

            Group {
                if let selection, FileManager.default.fileExists(atPath: selection.path) {
                    DocumentDetailView(url: selection).id(selection)
                } else {
                    EmptyHint(text: "Sélectionnez un document", symbol: "doc.text.magnifyingglass")
                }
            }
            .frame(minWidth: 420, maxWidth: .infinity, maxHeight: .infinity)
        }
        .searchable(text: $search, prompt: "Rechercher (nom, texte des PDF)")
        .onAppear { if selection == nil { selection = items.first?.url } }
        .alert("Erreur", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("OK") {}
        } message: { Text(errorMessage ?? "") }
    }
}

struct DocumentRow: View {
    var item: DocumentItem
    var style: CategoryStyle
    var state: AnalysisState?
    /// Vrai si le document est en cours d'analyse ou en attente.
    var busy = false
    var onReanalyze: (() -> Void)?

    private var badge: (text: String, color: Color)? {
        if busy { return ("En cours…", .blue) }
        switch state {
        case .pending: return ("À vérifier", .orange)
        case .validated: return ("Validé", .green)
        case .ignored: return ("Ignoré", .gray)
        case .failed: return ("Échec", .red)
        case nil: return nil
        }
    }

    var body: some View {
        HStack(spacing: 10) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: item.url.path))
                .resizable().frame(width: 30, height: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.url.deletingPathExtension().lastPathComponent).lineLimit(1)
                HStack(spacing: 6) {
                    Text(Fmt.day(item.date))
                    if let p = item.practitionerName { Text("· \(p)") }
                }
                .font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            if let badge {
                Text(badge.text).font(.caption2.bold()).foregroundStyle(badge.color)
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(Capsule().fill(badge.color.opacity(0.15)))
            }
            if let onReanalyze, DocumentReader.isSupported(item.url) {
                Button(action: onReanalyze) { Image(systemName: "arrow.clockwise") }
                    .buttonStyle(.borderless)
                    .disabled(busy)
                    .help("Réanalyser ce document")
                    .accessibilityLabel("Réanalyser ce document")
            }
        }
        .padding(.vertical, 3)
    }
}

struct DocumentDetailView: View {
    var url: URL
    @Environment(MedicalFolder.self) private var folder
    @Environment(\.modelContext) private var context
    @Environment(AnalysisQueue.self) private var queue
    @Query(sort: \Practitioner.name) private var practitioners: [Practitioner]
    @State private var info: DocumentInfo?
    @State private var hasDate = false
    @State private var date = Date()
    @State private var note = ""
    @State private var practitioner: Practitioner?

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Text(url.lastPathComponent).font(.headline).lineLimit(1).truncationMode(.middle)
                Spacer()
                if DocumentReader.isSupported(url) {
                    Button { queue.start([url], folder: folder, context: context) } label: {
                        Label("Réanalyser", systemImage: "arrow.clockwise")
                    }
                    .disabled(queue.current == url || queue.isWaiting(url))
                    .help("Refaire l'analyse de ce document (par exemple pour corriger la date)")
                }
                Button { NSWorkspace.shared.open(url) } label: { Label("Ouvrir", systemImage: "arrow.up.forward.app") }
                Button { NSWorkspace.shared.activateFileViewerSelecting([url]) } label: {
                    Label("Finder", systemImage: "folder")
                }
            }
            .padding(10)
            Form {
                HStack {
                    Toggle("Date du document", isOn: $hasDate)
                    if hasDate { DatePicker("", selection: $date, displayedComponents: .date).labelsHidden() }
                    Spacer()
                    Picker("Praticien", selection: $practitioner) {
                        Text("Aucun").tag(Practitioner?.none)
                        ForEach(practitioners) { Text($0.name).tag(Optional($0)) }
                    }
                    .frame(maxWidth: 260)
                }
                TextField("Note", text: $note, axis: .vertical).lineLimit(1...3)
            }
            .formStyle(.columns)
            .padding(.horizontal, 12)
            .padding(.bottom, 8)
            .onChange(of: hasDate) { save() }
            .onChange(of: date) { save() }
            .onChange(of: note) { save() }
            .onChange(of: practitioner) { save() }
            Divider()
            FilePreview(url: url)
        }
        .onAppear(perform: load)
    }

    private func load() {
        let rel = folder.relativePath(of: url)
        info = try? context.fetch(FetchDescriptor<DocumentInfo>(predicate: #Predicate { $0.relativePath == rel })).first
        hasDate = info?.date != nil
        date = info?.date ?? Date()
        note = info?.note ?? ""
        practitioner = info?.practitioner
    }

    private func save() {
        let empty = !hasDate && note.isEmpty && practitioner == nil
        if info == nil {
            guard !empty else { return }
            let new = DocumentInfo(relativePath: folder.relativePath(of: url))
            context.insert(new)
            info = new
        }
        info?.date = hasDate ? date : nil
        info?.note = note
        info?.practitioner = practitioner
        try? context.save()
    }
}
