import Foundation
import Observation
import SwiftData

/// Analyse les documents un par un en arrière-plan et range le résultat dans `DocumentAnalysis`.
@MainActor @Observable
final class AnalysisQueue {
    private(set) var isRunning = false
    private(set) var done = 0
    private(set) var total = 0
    private(set) var currentName = ""

    @ObservationIgnored private var waiting: [URL] = []
    @ObservationIgnored private var task: Task<Void, Never>?
    /// Dernière tâche lancée, même arrêtée : `waitUntilIdle` attend sa fin réelle.
    @ObservationIgnored private var lastTask: Task<Void, Never>?
    /// Identifie la série en cours, pour qu'une tâche arrêtée ne remette pas à zéro la suivante.
    @ObservationIgnored private var runID = 0
    @ObservationIgnored private var analyzer: DocumentAnalyzer

    init(analyzer: DocumentAnalyzer = .live()) { self.analyzer = analyzer }

    static func fingerprint(_ url: URL) -> String {
        let v = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
        return "\(v?.fileSize ?? 0)-\(Int(v?.contentModificationDate?.timeIntervalSince1970 ?? 0))"
    }

    /// Documents pris en charge sans analyse, ou modifiés depuis la dernière analyse.
    func pending(folder: MedicalFolder, context: ModelContext) -> [URL] {
        let analyses = (try? context.fetch(FetchDescriptor<DocumentAnalysis>())) ?? []
        let byPath = Dictionary(analyses.map { ($0.relativePath, $0.fingerprint) }, uniquingKeysWith: { a, _ in a })
        return folder.allFiles.filter { url in
            DocumentReader.isSupported(url) && byPath[folder.relativePath(of: url)] != Self.fingerprint(url)
        }
    }

    /// Ajoute des documents à la file (sans doublon) et lance le traitement s'il est arrêté.
    /// Appelé uniquement pour des documents en attente ou demandés explicitement par l'utilisateur.
    func start(_ urls: [URL], folder: MedicalFolder, context: ModelContext) {
        let new = urls.filter { u in DocumentReader.isSupported(u) && !waiting.contains(u) }
        guard !new.isEmpty else { return }
        waiting += new
        total += new.count
        guard task == nil else { return }
        // Le modèle d'Apple peut être devenu disponible depuis le lancement.
        if analyzer.model == nil, AppleModelAnalyzer.isAvailable { analyzer = .live() }
        isRunning = true
        runID += 1
        let id = runID
        let t = Task { [weak self] in
            while let self, !Task.isCancelled, !self.waiting.isEmpty {
                let url = self.waiting.removeFirst()
                self.currentName = url.lastPathComponent
                await self.analyzeOne(url, folder: folder, context: context)
                if Task.isCancelled { break }
                self.done += 1
            }
            self?.finish(id)
        }
        task = t
        lastTask = t
    }

    func stop() {
        task?.cancel()
        waiting.removeAll()
        finish(runID)
    }

    func waitUntilIdle() async { await lastTask?.value }

    /// Idempotent : ne fait rien si la série `id` est déjà terminée ou remplacée.
    private func finish(_ id: Int) {
        guard id == runID, task != nil else { return }
        task = nil
        isRunning = false
        done = 0
        total = 0
        currentName = ""
    }

    func analyzeOne(_ url: URL, folder: MedicalFolder, context: ModelContext) async {
        let rel = folder.relativePath(of: url)
        let category = rel.split(separator: "/").first.map(String.init) ?? ""
        let fingerprint = Self.fingerprint(url)
        var read: DocumentReader.ReadResult?
        var out: AnalysisOutput?
        var failure: String?
        do {
            let r = try await DocumentReader.read(url)
            read = r
            out = try await analyzer.analyze(text: r.text, fileName: url.lastPathComponent, category: category)
        } catch is CancellationError {
            return // annulé : aucune trace, l'éventuelle analyse précédente reste intacte
        } catch {
            failure = error.localizedDescription
        }
        guard !Task.isCancelled else { return }

        let existing = try? context.fetch(FetchDescriptor<DocumentAnalysis>(predicate: #Predicate { $0.relativePath == rel })).first
        let analysis: DocumentAnalysis
        if let existing { analysis = existing } else {
            analysis = DocumentAnalysis(relativePath: rel, fingerprint: "", engine: .rules)
            context.insert(analysis)
        }
        analysis.fingerprint = fingerprint
        analysis.analyzedAt = Date()
        analysis.failureReason = ""
        if let out, let read {
            // Sauvegarde avant l'instantané pour qu'aucun identifiant ne soit temporaire.
            try? context.save()
            analysis.usedOCR = read.usedOCR
            analysis.engine = out.engine
            analysis.extracted = out.document
            analysis.proposals = ProposalMatcher.proposals(for: out.document, category: category,
                                                           existing: existingSnapshot(context))
            analysis.state = .pending
        } else {
            analysis.state = .failed
            analysis.failureReason = failure ?? ""
            analysis.proposals = []
        }
        try? context.save()
    }

    func existingSnapshot(_ context: ModelContext) -> ProposalMatcher.Existing {
        try? context.save()
        var e = ProposalMatcher.Existing()
        e.practitioners = ((try? context.fetch(FetchDescriptor<Practitioner>())) ?? []).map {
            .init(id: $0.persistentModelID, name: $0.name, specialty: $0.specialty, address: $0.address,
                  phone: $0.phone, email: $0.email)
        }
        let events = (try? context.fetch(FetchDescriptor<HealthEvent>())) ?? []
        e.events = events.map { .init(kind: $0.kind, date: $0.partialDate, title: $0.title) }
        e.allergies = events.filter { $0.kind == .allergy }.map(\.title)
        e.ongoingTreatments = ((try? context.fetch(FetchDescriptor<Treatment>())) ?? []).filter(\.isOngoing).map(\.name)
        MedicineCatalogStore.shared.loadIfNeeded()
        e.catalog = MedicineCatalogStore.shared.catalog
        return e
    }

    /// Retire les analyses des fichiers qui n'existent plus.
    func pruneMissing(folder: MedicalFolder, context: ModelContext) {
        let present = Set(folder.allFiles.map { folder.relativePath(of: $0) })
        for a in (try? context.fetch(FetchDescriptor<DocumentAnalysis>())) ?? [] where !present.contains(a.relativePath) {
            context.delete(a)
        }
        try? context.save()
    }
}
