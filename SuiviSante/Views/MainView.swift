import SwiftData
import SwiftUI

enum SidebarItem: Hashable {
    case dashboard, history, review, labs, vaccinations, treatments, measures, agenda, practitioners
    case category(String)

    var title: String {
        switch self {
        case .dashboard: "Tableau de bord"
        case .history: "Historique médical"
        case .review: "À vérifier"
        case .labs: "Analyses"
        case .vaccinations: "Vaccinations"
        case .treatments: "Traitements"
        case .measures: "Mesures"
        case .agenda: "Rendez-vous & rappels"
        case .practitioners: "Praticiens"
        case .category(let name): name.capitalized
        }
    }

    var symbol: String {
        switch self {
        case .dashboard: "square.grid.2x2.fill"
        case .history: "clock.arrow.circlepath"
        case .review: "tray.full.fill"
        case .labs: "chart.xyaxis.line"
        case .vaccinations: "syringe.fill"
        case .treatments: "pills.fill"
        case .measures: "scalemass.fill"
        case .agenda: "calendar"
        case .practitioners: "person.2.fill"
        case .category: "folder.fill"
        }
    }

    var color: Color {
        switch self {
        case .dashboard: .blue
        case .history: .brown
        case .review: .mint
        case .labs: .red
        case .vaccinations: .green
        case .treatments: .teal
        case .measures: .orange
        case .agenda: .purple
        case .practitioners: .indigo
        case .category: .gray
        }
    }
}

struct MainView: View {
    var onChangeFolder: () -> Void
    @Environment(MedicalFolder.self) private var folder
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.modelContext) private var context
    @State private var selection: SidebarItem? = .dashboard
    @State private var queue = AnalysisQueue()

    var body: some View {
        NavigationSplitView {
            SidebarView(selection: $selection, onChangeFolder: onChangeFolder)
                .navigationSplitViewColumnWidth(min: 220, ideal: 250, max: 320)
        } detail: {
            switch selection ?? .dashboard {
            case .dashboard: DashboardView(selection: $selection)
            case .history: HistoryView()
            case .review: ReviewView()
            case .labs: LabsView()
            case .vaccinations: VaccinationsView()
            case .treatments: TreatmentsView()
            case .measures: MeasuresView()
            case .agenda: AgendaView()
            case .practitioners: PractitionersView()
            case .category(let name):
                if let cat = folder.category(named: name) {
                    CategoryView(category: cat).id(name)
                } else {
                    EmptyHint(text: "Catégorie introuvable", symbol: "folder.badge.questionmark")
                }
            }
        }
        .environment(queue)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                folder.rescan()
                queue.refreshPending(folder: folder, context: context)
            }
        }
        .onChange(of: folder.allFiles) { old, new in
            queue.pruneMissing(folder: folder, context: context)
            // Changement de dossier : tout paraît « ajouté », on n'analyse rien automatiquement.
            let rootPath = folder.root.standardizedFileURL.path
            guard old.isEmpty || old.contains(where: { $0.standardizedFileURL.path.hasPrefix(rootPath + "/") }) else { return }
            guard AppSettings.autoAnalyzeNewDocuments else { return }
            let added = Set(new).subtracting(old)
            let toAnalyze = queue.pendingURLs.filter { added.contains($0) }
            queue.start(toAnalyze, folder: folder, context: context)
        }
        .onDisappear { queue.stop() }
        .task { queue.refreshPending(folder: folder, context: context) }
        #if DEBUG
        .task { await SnapshotRunner.run(folder: folder, context: context) { selection = $0 } }
        #endif
    }
}

struct SidebarView: View {
    @Binding var selection: SidebarItem?
    var onChangeFolder: () -> Void
    @Environment(MedicalFolder.self) private var folder
    @State private var newCategoryName = ""
    @State private var showNewCategory = false
    @State private var styleEditing: String?
    @State private var errorMessage: String?
    @Query(filter: #Predicate<DocumentAnalysis> { $0.stateRaw == "pending" }) private var pendingAnalyses: [DocumentAnalysis]

    private let mainItems: [SidebarItem] = [.dashboard, .history, .review, .labs, .vaccinations, .treatments, .measures, .agenda, .practitioners]

    var body: some View {
        List(selection: $selection) {
            Section("Santé") {
                ForEach(mainItems, id: \.self) { item in
                    Label { Text(item.title) } icon: { ReliefIcon(item.symbol, color: item.color, size: 22) }
                        .badge(item == .review ? pendingAnalyses.count : 0)
                        .tag(item)
                        .padding(.vertical, 2)
                }
            }
            Section("Documents") {
                ForEach(folder.categories) { cat in
                    Label {
                        HStack {
                            Text(cat.name.capitalized)
                            Spacer()
                            Text("\(cat.files.count)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        }
                    } icon: {
                        ReliefIcon(folder.style(for: cat.name), size: 22)
                    }
                    .tag(SidebarItem.category(cat.name))
                    .padding(.vertical, 2)
                    .dropDestination(for: URL.self) { urls, _ in
                        importFiles(urls, into: cat.name)
                    }
                    .contextMenu {
                        Button("Changer l'icône…") { styleEditing = cat.name }
                        Button("Afficher dans le Finder") { NSWorkspace.shared.activateFileViewerSelecting([cat.url]) }
                    }
                }
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom) {
            HStack {
                Button { showNewCategory = true } label: { Label("Nouvelle catégorie", systemImage: "folder.badge.plus") }
                Spacer()
                Menu {
                    Button("Afficher le dossier médical dans le Finder") { NSWorkspace.shared.open(folder.root) }
                    Button("Changer de dossier médical…", action: onChangeFolder)
                } label: { Image(systemName: "gearshape") }
                .menuStyle(.borderlessButton)
                .fixedSize()
            }
            .buttonStyle(.borderless)
            .padding(10)
        }
        .alert("Nouvelle catégorie", isPresented: $showNewCategory) {
            TextField("Nom (ex. Kiné)", text: $newCategoryName)
            Button("Créer") {
                do { try folder.createCategory(newCategoryName) } catch { errorMessage = error.localizedDescription }
                newCategoryName = ""
            }
            Button("Annuler", role: .cancel) { newCategoryName = "" }
        } message: {
            Text("Un sous-dossier sera créé dans votre dossier médical.")
        }
        .sheet(item: Binding(get: { styleEditing.map(IdentifiedString.init) }, set: { styleEditing = $0?.value })) { item in
            CategoryStyleEditor(name: item.value)
        }
        .alert("Erreur", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("OK") {}
        } message: { Text(errorMessage ?? "") }
    }

    private func importFiles(_ urls: [URL], into name: String) -> Bool {
        do {
            try folder.importFiles(urls.filter(\.isFileURL), into: name)
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }
}

struct IdentifiedString: Identifiable {
    var value: String
    var id: String { value }
}

/// Choix du symbole et de la couleur d'une catégorie.
struct CategoryStyleEditor: View {
    var name: String
    @Environment(MedicalFolder.self) private var folder
    @Environment(\.dismiss) private var dismiss
    @State private var style = CategoryStyle.fallback

    static let symbols = [
        "folder.fill", "drop.fill", "mouth.fill", "ear.fill", "syringe.fill", "pills.fill", "stethoscope",
        "brain.head.profile", "puzzlepiece.fill", "eyeglasses", "figure.walk", "cross.case.fill", "hand.raised.fill",
        "heart.fill", "waveform.path.ecg", "lungs.fill", "allergens.fill", "bandage.fill", "bed.double.fill",
        "eurosign.circle.fill", "doc.text.fill", "eye.fill", "figure.run", "staroflife.fill",
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                ReliefIcon(style, size: 48)
                Text(name.capitalized).font(.title2.bold())
            }
            Text("Symbole").font(.headline)
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(40)), count: 8), spacing: 10) {
                ForEach(Self.symbols, id: \.self) { s in
                    Button { style.symbol = s } label: {
                        ReliefIcon(s, color: s == style.symbol ? .named(style.colorName) : .gray, size: 34)
                    }.buttonStyle(.plain)
                }
            }
            Text("Couleur").font(.headline)
            HStack(spacing: 8) {
                ForEach(Color.paletteNames, id: \.self) { c in
                    Button { style.colorName = c } label: {
                        Circle().fill(Color.named(c).gradient).frame(width: 24, height: 24)
                            .overlay(Circle().strokeBorder(.primary, lineWidth: c == style.colorName ? 2 : 0))
                            .shadow(radius: 1, y: 1)
                    }.buttonStyle(.plain)
                }
            }
            HStack {
                Button("Par défaut") { folder.setStyle(nil, for: name); dismiss() }
                Spacer()
                Button("Annuler", role: .cancel) { dismiss() }
                Button("Enregistrer") { folder.setStyle(style, for: name); dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 460)
        .onAppear { style = folder.style(for: name) }
    }
}
