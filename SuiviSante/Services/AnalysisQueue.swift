import Foundation
import Observation
import os
import SwiftData

/// Analyse les documents un par un en arrière-plan et range le résultat dans `DocumentAnalysis`.
@MainActor @Observable
final class AnalysisQueue {
    private(set) var isRunning = false
    private(set) var done = 0
    private(set) var total = 0
    private(set) var currentName = ""
    /// Document en cours d'analyse.
    private(set) var current: URL?
    /// Documents à analyser, mis en cache pour l'interface (voir `refreshPending`).
    private(set) var pendingURLs: [URL] = []

    @ObservationIgnored private var waiting: [URL] = [] { didSet { waitingURLs = Set(waiting) } }
    /// Copie observée de la file d'attente, pour rafraîchir l'interface.
    private(set) var waitingURLs: Set<URL> = []
    @ObservationIgnored private var task: Task<Void, Never>?
    /// Dernière tâche lancée, même arrêtée : `waitUntilIdle` attend sa fin réelle.
    @ObservationIgnored private var lastTask: Task<Void, Never>?
    /// Identifie la série en cours, pour qu'une tâche arrêtée ne remette pas à zéro la suivante.
    @ObservationIgnored private var runID = 0
    @ObservationIgnored private var analyzer: DocumentAnalyzer

    private static let log = Logger(subsystem: "fr.glecomte.SuiviSante", category: "analyse")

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

    func refreshPending(folder: MedicalFolder, context: ModelContext) {
        pendingURLs = pending(folder: folder, context: context)
    }

    private func save(_ context: ModelContext) {
        do { try context.save() } catch { Self.log.error("Enregistrement impossible : \(Self.describe(error), privacy: .public)") }
    }

    private static func describe(_ error: Error) -> String { String(describing: type(of: error)) }

    /// Ajoute des documents à la file (sans doublon) et lance le traitement s'il est arrêté.
    /// Appelé uniquement pour des documents en attente ou demandés explicitement par l'utilisateur.
    func start(_ urls: [URL], folder: MedicalFolder, context: ModelContext) {
        let new = urls.filter { u in DocumentReader.isSupported(u) && !waiting.contains(u) && u != current }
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
            // Le catalogue doit être chargé avant le premier rapprochement.
            let catalog = await MedicineCatalogStore.shared.loadedCatalog()
            while let self, !Task.isCancelled, !self.waiting.isEmpty {
                let url = self.waiting.removeFirst()
                self.current = url
                self.currentName = url.lastPathComponent
                await self.analyzeOne(url, folder: folder, context: context, catalog: catalog)
                if self.current == url { self.current = nil }
                if Task.isCancelled { break }
                self.done += 1
                self.refreshPending(folder: folder, context: context)
            }
            self?.finish(id, folder: folder, context: context)
        }
        task = t
        lastTask = t
    }

    /// Vrai si le document attend son tour dans la file.
    func isWaiting(_ url: URL) -> Bool { waitingURLs.contains(url) }

    func stop() {
        task?.cancel()
        waiting.removeAll()
        finish(runID, folder: nil, context: nil)
    }

    func waitUntilIdle() async { await lastTask?.value }

    /// Idempotent : ne fait rien si la série `id` est déjà terminée ou remplacée.
    private func finish(_ id: Int, folder: MedicalFolder?, context: ModelContext?) {
        guard id == runID, task != nil else { return }
        task = nil
        isRunning = false
        done = 0
        total = 0
        currentName = ""
        current = nil
        if let folder, let context { refreshPending(folder: folder, context: context) }
    }

    func analyzeOne(_ url: URL, folder: MedicalFolder, context: ModelContext,
                    catalog: MedicineCatalog? = nil) async {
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
            analysis.usedOCR = read.usedOCR
            analysis.engine = out.engine
            analysis.extracted = out.document
            analysis.proposals = ProposalMatcher.proposals(for: out.document, category: category,
                                                           existing: existingSnapshot(context, catalog: catalog, documentPath: rel))
            analysis.state = .pending
        } else {
            analysis.state = .failed
            analysis.failureReason = failure ?? ""
            analysis.proposals = []
        }
        save(context)
    }

    func existingSnapshot(_ context: ModelContext, catalog: MedicineCatalog?,
                          documentPath: String? = nil) -> ProposalMatcher.Existing {
        save(context) // aucun identifiant temporaire dans l'instantané
        var e = ProposalMatcher.Existing()
        e.practitioners = ((try? context.fetch(FetchDescriptor<Practitioner>())) ?? []).map {
            .init(id: $0.persistentModelID, name: $0.name, specialty: $0.specialty, address: $0.address,
                  phone: $0.phone, email: $0.email)
        }
        let events = (try? context.fetch(FetchDescriptor<HealthEvent>())) ?? []
        e.events = events.map { .init(id: $0.persistentModelID, documentPath: $0.documentPath, isDetected: $0.isDetected,
                                          kind: $0.kind, date: $0.partialDate, title: $0.title) }
        e.allergies = events.filter { $0.kind == .allergy }.map(\.title)
        let treatments = (try? context.fetch(FetchDescriptor<Treatment>())) ?? []
        e.ongoingTreatments = treatments.filter(\.isOngoing).map(\.name)
        if let documentPath { e.documentTreatments = treatments.filter { $0.documentPath == documentPath }.map(\.name) }
        e.reminders = ((try? context.fetch(FetchDescriptor<Reminder>())) ?? []).map { .init(text: $0.title, date: $0.dueDate) }
        e.appointments = ((try? context.fetch(FetchDescriptor<Appointment>())) ?? []).map { .init(text: $0.reason, date: $0.date) }
        e.catalog = catalog
        e.documentPath = documentPath
        return e
    }

    /// Retire les analyses des fichiers qui n'existent plus.
    /// Sans effet si le dossier est illisible ou vide (disque absent, iCloud non synchronisé…).
    func pruneMissing(folder: MedicalFolder, context: ModelContext) {
        defer { refreshPending(folder: folder, context: context) }
        guard folder.lastError == nil else { return }
        let analyses = (try? context.fetch(FetchDescriptor<DocumentAnalysis>())) ?? []
        guard !folder.allFiles.isEmpty || analyses.isEmpty else { return }
        let present = Set(folder.allFiles.map { folder.relativePath(of: $0) })
        for a in analyses where !present.contains(a.relativePath) { context.delete(a) }
        save(context)
    }
}
