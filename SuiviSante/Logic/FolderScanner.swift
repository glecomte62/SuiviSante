import Foundation

struct FolderCategory: Identifiable, Equatable {
    var name: String
    var url: URL
    var files: [URL]
    var id: String { name }
}

/// Lecture du dossier médical : chaque sous-dossier de premier niveau est une catégorie.
enum FolderScanner {
    static let dataFolderName = ".suivisante"

    static func scan(root: URL) throws -> [FolderCategory] {
        let fm = FileManager.default
        let keys: [URLResourceKey] = [.isDirectoryKey, .isHiddenKey]
        let entries = try fm.contentsOfDirectory(at: root, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles])
        return try entries
            .filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
            .filter { $0.lastPathComponent != dataFolderName }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
            .map { dir in
                let files = try fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles])
                    .filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == false }
                    .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
                return FolderCategory(name: dir.lastPathComponent, url: dir, files: files)
            }
    }

    /// « a.pdf » si libre, sinon « a (2).pdf », « a (3).pdf »…
    static func uniqueDestination(for fileName: String, in dir: URL) -> URL {
        let fm = FileManager.default
        var candidate = dir.appendingPathComponent(fileName)
        let base = (fileName as NSString).deletingPathExtension
        let ext = (fileName as NSString).pathExtension
        var n = 2
        while fm.fileExists(atPath: candidate.path) {
            let name = ext.isEmpty ? "\(base) (\(n))" : "\(base) (\(n)).\(ext)"
            candidate = dir.appendingPathComponent(name)
            n += 1
        }
        return candidate
    }

    static func relativePath(of file: URL, root: URL) -> String {
        let r = root.standardizedFileURL.resolvingSymlinksInPath().path
        let f = file.standardizedFileURL.resolvingSymlinksInPath().path
        guard f.hasPrefix(r + "/") else { return file.lastPathComponent }
        return String(f.dropFirst(r.count + 1))
    }
}
