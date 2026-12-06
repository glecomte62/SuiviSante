import Foundation

/// Réglages persistés (UserDefaults) : emplacement du dossier médical et apparence des catégories.
enum AppSettings {
    private static let folderKey = "medicalFolderPath"
    private static let stylesKey = "categoryStyles"
    static let storeFileName = "SuiviSante.store"

    static var medicalFolderPath: String? {
        get { UserDefaults.standard.string(forKey: folderKey) }
        set { UserDefaults.standard.set(newValue, forKey: folderKey) }
    }

    /// Dossier mémorisé, s'il existe toujours.
    static var medicalFolderURL: URL? {
        guard let path = medicalFolderPath else { return nil }
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: path, isDirectory: &isDir), isDir.boolValue else { return nil }
        return URL(fileURLWithPath: path, isDirectory: true)
    }

    static func dataFolder(in root: URL) -> URL { root.appendingPathComponent(FolderScanner.dataFolderName, isDirectory: true) }
    static func storeURL(in root: URL) -> URL { dataFolder(in: root).appendingPathComponent(storeFileName) }

    private static var customStyles: [String: CategoryStyle] {
        get {
            guard let data = UserDefaults.standard.data(forKey: stylesKey) else { return [:] }
            return (try? JSONDecoder().decode([String: CategoryStyle].self, from: data)) ?? [:]
        }
        set { UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: stylesKey) }
    }

    static func style(for folder: String) -> CategoryStyle { customStyles[folder] ?? CategoryStyle.forFolder(folder) }

    static func setStyle(_ style: CategoryStyle?, for folder: String) {
        var all = customStyles
        all[folder] = style
        customStyles = all
    }

    // MARK: - Vaccins

    private static let intervalsKey = "vaccineIntervals"
    private static let scannedKey = "scannedVaccinationDocs"

    static func vaccineInterval(for target: String) -> VaccineInterval {
        let stored = UserDefaults.standard.dictionary(forKey: intervalsKey) as? [String: String]
        if let s = stored?[target] { return VaccineInterval(storageString: s) }
        return VaccineTarget.find(target)?.defaultInterval ?? .none
    }

    static func setVaccineInterval(_ interval: VaccineInterval, for target: String) {
        var all = (UserDefaults.standard.dictionary(forKey: intervalsKey) as? [String: String]) ?? [:]
        all[target] = interval.storageString
        UserDefaults.standard.set(all, forKey: intervalsKey)
    }

    /// Documents de vaccination déjà analysés (même si rien n'y a été retenu).
    static var scannedVaccinationDocs: Set<String> {
        get { Set(UserDefaults.standard.stringArray(forKey: scannedKey) ?? []) }
        set { UserDefaults.standard.set(Array(newValue).sorted(), forKey: scannedKey) }
    }

    // MARK: - Analyse des documents

    private static let autoAnalyzeKey = "autoAnalyzeNewDocuments"

    /// Analyser automatiquement les documents ajoutés au dossier (activé par défaut).
    static var autoAnalyzeNewDocuments: Bool {
        get { UserDefaults.standard.object(forKey: autoAnalyzeKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: autoAnalyzeKey) }
    }
}
