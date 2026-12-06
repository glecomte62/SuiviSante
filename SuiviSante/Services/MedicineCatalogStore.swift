import Foundation
import Observation

/// Liste des médicaments belges : celle livrée avec l'app, ou celle téléchargée depuis la base
/// officielle SAM (rangée dans « ~/Library/Application Support/SuiviSante »).
@MainActor @Observable
final class MedicineCatalogStore {
    static let shared = MedicineCatalogStore()

    enum UpdateState: Equatable {
        case idle
        case downloading(Double)     // 0…1
        case reading(Int)            // médicaments lus
        case done(String)
        case failed(String)

        var isRunning: Bool {
            switch self { case .downloading, .reading: true; default: false }
        }
    }

    private(set) var catalog: MedicineCatalog?
    private(set) var loadError: String?
    var updateState: UpdateState = .idle

    nonisolated static let resourceName = "medicaments-be"
    nonisolated static let fileName = "medicaments-be.lzfse"
    nonisolated static let samBase = "https://www.vas.ehealth.fgov.be/websamcivics/samcivics/download"

    nonisolated static var updatedFileURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("SuiviSante", isDirectory: true)
        return dir.appendingPathComponent(fileName)
    }

    private init() {}

    @ObservationIgnored private var loadTask: Task<MedicineCatalog?, Never>?

    /// Charge la liste la plus récente (téléchargée ou intégrée). Sans effet si déjà chargée.
    func loadIfNeeded() {
        guard catalog == nil else { return }
        Task { _ = await loadedCatalog() }
    }

    /// Attend que la liste soit chargée (un seul chargement partagé entre les appels simultanés).
    func loadedCatalog() async -> MedicineCatalog? {
        if let catalog { return catalog }
        if let loadTask { return await loadTask.value }
        let candidates = [Self.updatedFileURL, Bundle.main.url(forResource: Self.resourceName, withExtension: "lzfse")]
            .compactMap { $0 }
        let task = Task { () -> MedicineCatalog? in
            let loaded = await Task.detached(priority: .userInitiated) { () -> (MedicineCatalog?, String?) in
                var best: MedicineCatalogFile?
                var lastError: Error?
                for url in candidates where FileManager.default.fileExists(atPath: url.path) {
                    do {
                        let f = try MedicineCatalog.decode(Data(contentsOf: url))
                        if best == nil || f.exportDate > best!.exportDate { best = f }
                    } catch { lastError = error }
                }
                let message = best == nil ? (lastError?.localizedDescription ?? "liste introuvable") : nil
                return (best.map(MedicineCatalog.init), message)
            }.value
            // Une mise à jour terminée entre-temps l'emporte.
            if self.catalog == nil {
                self.catalog = loaded.0
                self.loadError = loaded.1
            }
            self.loadTask = nil
            return self.catalog
        }
        loadTask = task
        return await task.value
    }

    // MARK: Mise à jour depuis la base officielle

    func update() {
        guard !updateState.isRunning else { return }
        updateState = .downloading(0)
        Task {
            do {
                let file = try await Self.downloadAndParse { state in
                    Task { @MainActor in self.updateState = state }
                }
                let data = try MedicineCatalog.encode(file)
                try FileManager.default.createDirectory(at: Self.updatedFileURL.deletingLastPathComponent(),
                                                        withIntermediateDirectories: true)
                try data.write(to: Self.updatedFileURL, options: .atomic)
                catalog = MedicineCatalog(file: file)
                loadError = nil
                updateState = .done("\(file.entries.count) médicaments, base du \(Self.displayDate(file.exportDate))")
            } catch {
                updateState = .failed(error.localizedDescription)
            }
        }
    }

    nonisolated static func downloadAndParse(onState: @escaping @Sendable (UpdateState) -> Void) async throws -> MedicineCatalogFile {
        // Dernière version publiée (format XSD 6, sinon 5).
        var found: (xsd: Int, version: String)?
        for xsd in [6, 5] {
            guard let url = URL(string: "\(samBase)/samv2-full-getLastVersion?xsd=\(xsd)"),
                  let (data, resp) = try? await URLSession.shared.data(from: url),
                  (resp as? HTTPURLResponse)?.statusCode == 200 else { continue }
            let v = String(decoding: data, as: UTF8.self).trimmingCharacters(in: CharacterSet(charactersIn: "\" \n\r"))
            if !v.isEmpty, v.allSatisfy(\.isNumber) { found = (xsd, v); break }
        }
        guard let found else { throw SAMExportParser.ParseError.invalid("serveur de la base SAM injoignable") }

        let url = URL(string: "\(samBase)/samv2-download?type=FULL&xsd=\(found.xsd)&version=\(found.version)")!
        let zip = try await Downloader(onProgress: { onState(.downloading($0)) }).download(url)
        defer { try? FileManager.default.removeItem(at: zip) }

        onState(.reading(0))
        return try await Task.detached(priority: .userInitiated) {
            let names = try Self.zipEntries(zip)
            guard let amp = names.first(where: { $0.hasPrefix("AMP-") && $0.hasSuffix(".xml") }) else {
                throw SAMExportParser.ParseError.invalid("fichier des médicaments absent de l'archive")
            }
            let (stream, process) = try ProcessStream.open(executable: "/usr/bin/unzip", arguments: ["-p", zip.path, amp])
            let entries = try SAMExportParser.parse(stream: stream) { onState(.reading($0)) }
            process.waitUntilExit()
            guard process.terminationStatus == 0, entries.count > 1000 else {
                throw SAMExportParser.ParseError.invalid("archive incomplète")
            }
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.dateFormat = "yyyy-MM-dd"
            return MedicineCatalogFile(source: "SAM v2 (AFMPS / INAMI)", exportID: found.version,
                                       exportDate: f.string(from: Date()), entries: entries)
        }.value
    }

    nonisolated static func zipEntries(_ zip: URL) throws -> [String] {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        p.arguments = ["-Z1", zip.path]
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        try p.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        guard p.terminationStatus == 0 else { throw SAMExportParser.ParseError.invalid("archive illisible") }
        return String(decoding: data, as: UTF8.self).split(separator: "\n").map(String.init)
    }

    nonisolated static func displayDate(_ iso: String) -> String {
        let parts = iso.split(separator: "-")
        return parts.count == 3 ? "\(parts[2])/\(parts[1])/\(parts[0])" : iso
    }
}

/// Téléchargement avec suivi de progression.
private final class Downloader: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let onProgress: @Sendable (Double) -> Void
    private var continuation: CheckedContinuation<URL, Error>?

    init(onProgress: @escaping @Sendable (Double) -> Void) { self.onProgress = onProgress }

    func download(_ url: URL) async throws -> URL {
        try await withCheckedThrowingContinuation { cont in
            continuation = cont
            let session = URLSession(configuration: .default, delegate: self, delegateQueue: nil)
            session.downloadTask(with: url).resume()
            session.finishTasksAndInvalidate()
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData _: Int64,
                    totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        // Taille souvent inconnue (transfert par blocs) : on estime à 120 Mo.
        let total = totalBytesExpectedToWrite > 0 ? Double(totalBytesExpectedToWrite) : 120_000_000
        onProgress(min(Double(totalBytesWritten) / total, 0.99))
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        let dest = FileManager.default.temporaryDirectory.appendingPathComponent("sam-\(UUID().uuidString).zip")
        do {
            if let http = downloadTask.response as? HTTPURLResponse, http.statusCode != 200 {
                throw SAMExportParser.ParseError.invalid("téléchargement refusé (HTTP \(http.statusCode))")
            }
            try FileManager.default.moveItem(at: location, to: dest)
            continuation?.resume(returning: dest)
        } catch {
            continuation?.resume(throwing: error)
        }
        continuation = nil
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error { continuation?.resume(throwing: error); continuation = nil }
    }
}
