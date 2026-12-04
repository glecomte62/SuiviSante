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
}
