import SwiftData
import SwiftUI

@main
struct SuiviSanteApp: App {
    static var isRunningTests: Bool { ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil }

    var body: some Scene {
        WindowGroup("SuiviSanté") {
            if Self.isRunningTests { Text("Tests") } else { RootView() }
        }
        .defaultSize(width: 1280, height: 820)
        .windowToolbarStyle(.unified)

        Settings {
            TabView {
                MedicineCatalogPanel().tabItem { Label("Médicaments", systemImage: "pills.fill") }
                AnalysisSettingsPanel().tabItem { Label("Analyse des documents", systemImage: "sparkles") }
            }
        }
    }
}

/// Choix du dossier médical puis ouverture de la base qu'il contient.
struct RootView: View {
    @State private var folderURL: URL? = AppSettings.medicalFolderURL
    @State private var session: Session?
    @State private var openError: String?

    struct Session {
        let id = UUID()
        var folder: MedicalFolder
        var container: ModelContainer
    }

    var body: some View {
        Group {
            if let session {
                MainView(onChangeFolder: chooseFolder)
                    .environment(session.folder)
                    .modelContainer(session.container)
                    .id(session.id)
            } else if let openError {
                ContentUnavailableView {
                    Label("Impossible d'ouvrir les données", systemImage: "exclamationmark.triangle.fill")
                } description: {
                    Text(openError)
                } actions: {
                    Button("Choisir un autre dossier…", action: chooseFolder)
                    Button("Réessayer") { open() }
                }
            } else {
                FolderPickerView(previousPath: AppSettings.medicalFolderPath, onChoose: chooseFolder)
            }
        }
        .frame(minWidth: 1000, minHeight: 640)
        .onAppear(perform: open)
    }

    private func open() {
        guard let folderURL else { session = nil; return }
        do {
            try FileManager.default.createDirectory(at: AppSettings.dataFolder(in: folderURL), withIntermediateDirectories: true)
            let container = try ModelContainer(for: Schema(SchemaModels.all),
                                               configurations: ModelConfiguration(url: AppSettings.storeURL(in: folderURL)))
            Seed.run(in: container.mainContext)
            session = Session(folder: MedicalFolder(root: folderURL), container: container)
            openError = nil
            NotificationScheduler.requestAuthorization()
            NotificationScheduler.refresh(container.mainContext)
        } catch {
            session = nil
            openError = "\(error.localizedDescription)\n\nEmplacement : \(AppSettings.storeURL(in: folderURL).path)"
        }
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Utiliser ce dossier"
        panel.message = "Choisissez le dossier qui contient vos documents médicaux (un sous-dossier par catégorie)."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        AppSettings.medicalFolderPath = url.path
        session = nil
        folderURL = url
        open()
    }
}
