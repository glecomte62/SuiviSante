import Foundation
import Observation

/// Contenu du dossier médical (catégories et fichiers), tenu à jour par surveillance du disque.
@MainActor
@Observable
final class MedicalFolder {
    let root: URL
    private(set) var categories: [FolderCategory] = []
    private(set) var lastError: String?
    /// Incrémenté à chaque changement d'apparence d'une catégorie, pour rafraîchir les vues.
    private(set) var styleVersion = 0

    @ObservationIgnored private var sources: [DispatchSourceFileSystemObject] = []
    @ObservationIgnored private var pendingRescan: DispatchWorkItem?
    @ObservationIgnored private var textCache: [URL: (date: Date, text: String)] = [:]

    init(root: URL) {
        self.root = root
        rescan()
    }

    var allFiles: [URL] { categories.flatMap(\.files) }
    var labCategories: [FolderCategory] { categories.filter { CategoryStyle.isLabFolder($0.name) } }

    func category(named name: String) -> FolderCategory? { categories.first { $0.name == name } }
    func relativePath(of url: URL) -> String { FolderScanner.relativePath(of: url, root: root) }
    func url(forRelativePath path: String) -> URL { root.appendingPathComponent(path) }

    func style(for name: String) -> CategoryStyle {
        _ = styleVersion
        return AppSettings.style(for: name)
    }

    func setStyle(_ style: CategoryStyle?, for name: String) {
        AppSettings.setStyle(style, for: name)
        styleVersion += 1
    }

    func rescan() {
        do {
            let fresh = try FolderScanner.scan(root: root)
            if fresh != categories { categories = fresh }
            lastError = nil
        } catch {
            lastError = error.localizedDescription
        }
        restartMonitoring()
    }

    /// Copie des fichiers dans une catégorie (sans écraser un fichier existant). Retourne les copies.
    @discardableResult
    func importFiles(_ urls: [URL], into categoryName: String) throws -> [URL] {
        let dir = root.appendingPathComponent(categoryName, isDirectory: true)
        var copies: [URL] = []
        for url in urls {
            if url.deletingLastPathComponent().standardizedFileURL == dir.standardizedFileURL {
                copies.append(url)
                continue
            }
            let dest = FolderScanner.uniqueDestination(for: url.lastPathComponent, in: dir)
            try FileManager.default.copyItem(at: url, to: dest)
            copies.append(dest)
        }
        rescan()
        return copies
    }

    func createCategory(_ name: String) throws {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "/", with: "-")
        guard !clean.isEmpty, !clean.hasPrefix(".") else { return }
        try FileManager.default.createDirectory(at: root.appendingPathComponent(clean, isDirectory: true),
                                                withIntermediateDirectories: true)
        rescan()
    }

    /// Texte d'un PDF, mis en cache tant que le fichier n'a pas changé.
    func text(of url: URL) -> String {
        let date = (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
        if let cached = textCache[url], cached.date == date { return cached.text }
        let text = PDFTextExtractor.text(of: url)
        textCache[url] = (date, text)
        return text
    }

    // MARK: - Surveillance

    private func restartMonitoring() {
        sources.forEach { $0.cancel() }
        sources = ([root] + categories.map(\.url)).compactMap(makeSource)
    }

    private func makeSource(for url: URL) -> DispatchSourceFileSystemObject? {
        let fd = open(url.path, O_EVTONLY)
        guard fd >= 0 else { return nil }
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .rename, .delete],
                                                               queue: .main)
        source.setEventHandler { [weak self] in
            MainActor.assumeIsolated { self?.scheduleRescan() }
        }
        source.setCancelHandler { close(fd) }
        source.resume()
        return source
    }

    private func scheduleRescan() {
        pendingRescan?.cancel()
        let item = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated { self?.rescan() }
        }
        pendingRescan = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: item)
    }
}
