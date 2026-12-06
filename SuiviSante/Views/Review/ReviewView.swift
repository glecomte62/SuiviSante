import SwiftData
import SwiftUI

struct ReviewView: View {
    @Environment(MedicalFolder.self) private var folder
    @Environment(AnalysisQueue.self) private var queue
    @Environment(\.modelContext) private var context
    @Query(sort: \DocumentAnalysis.relativePath) private var analyses: [DocumentAnalysis]
    @State private var selection: String?

    /// Sélectionne le document en attente qui suit `path` (ou le premier), sinon rien.
    private func selectNext(after path: String) {
        let pending = analyses.filter { $0.state == .pending && $0.relativePath != path }
        selection = (pending.first { $0.relativePath > path } ?? pending.first)?.relativePath
    }

    var body: some View {
        let pending = analyses.filter { $0.state == .pending }
        let failed = analyses.filter { $0.state == .failed }
        let toAnalyze = queue.pendingURLs
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                PageHeader(title: "À vérifier", subtitle: "\(pending.count) document(s) analysé(s) en attente",
                           symbol: "tray.full.fill", color: .mint)
                if queue.isRunning {
                    ProgressView(value: Double(queue.done), total: Double(max(queue.total, 1))).frame(width: 160)
                    Text("\(queue.done)/\(queue.total) — \(queue.currentName)").font(.caption).lineLimit(1)
                    Button("Arrêter") { queue.stop() }
                } else {
                    Button { queue.start(toAnalyze, folder: folder, context: context) } label: {
                        Label(toAnalyze.isEmpty ? "Tout est analysé" : "Analyser tout le dossier (\(toAnalyze.count))",
                              systemImage: "sparkles")
                    }.disabled(toAnalyze.isEmpty)
                    if AppleModelAnalyzer.isAvailable && pending.contains(where: { $0.engine == .rules }) {
                        Button("Réanalyser avec l'IA") {
                            let urls = pending.filter { $0.engine == .rules }
                                .map { folder.url(forRelativePath: $0.relativePath) }
                            queue.start(urls, folder: folder, context: context)
                        }
                    }
                }
            }
            HSplitView {
                List(selection: $selection) {
                    Section("En attente") {
                        ForEach(pending) { a in
                            VStack(alignment: .leading) {
                                Text((a.relativePath as NSString).lastPathComponent).lineLimit(1)
                                Text(a.relativePath.split(separator: "/").first.map(String.init) ?? "").font(.caption).foregroundStyle(.secondary)
                            }.tag(a.relativePath)
                        }
                    }
                    if !failed.isEmpty {
                        Section("Échecs") {
                            ForEach(failed) { a in
                                VStack(alignment: .leading) {
                                    Text((a.relativePath as NSString).lastPathComponent).lineLimit(1)
                                    Text(a.failureReason).font(.caption).foregroundStyle(.red)
                                }.tag(a.relativePath)
                            }
                        }
                    }
                }
                .frame(minWidth: 180, idealWidth: 240)
                if let a = analyses.first(where: { $0.relativePath == selection }) {
                    FilePreview(url: folder.url(forRelativePath: a.relativePath)).frame(minWidth: 260, idealWidth: 360)
                    AnalysisDetail(analysis: a, folder: folder, queue: queue,
                                   onFinished: { selectNext(after: $0) })
                        .id(a.relativePath).frame(minWidth: 320, idealWidth: 420)
                } else {
                    EmptyHint(text: pending.isEmpty ? "Rien à vérifier" : "Sélectionnez un document", symbol: "tray")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .padding()
        .onAppear {
            queue.refreshPending(folder: folder, context: context)
            if selection == nil { selection = pending.first?.relativePath }
        }
    }
}

private struct AnalysisDetail: View {
    var analysis: DocumentAnalysis
    var folder: MedicalFolder
    var queue: AnalysisQueue
    var onFinished: (String) -> Void
    @Environment(\.modelContext) private var context
    @State private var proposals: [Proposal] = []
    @State private var loaded: [Proposal] = []
    @State private var extracted: ExtractedDocument?
    @State private var staleBanner = false
    @State private var error: String?

    private func sectionView(_ title: String, _ names: [PractitionerRef: String],
                             _ match: @escaping (Proposal.Item) -> Bool) -> some View {
        Group {
            if proposals.contains(where: { match($0.item) }) {
                Section(title) {
                    ForEach($proposals) { $p in
                        if match(p.item) { ProposalRow(proposal: $p, practitionerChoices: names) }
                    }
                }
            }
        }
    }

    private static func isPractitioner(_ i: Proposal.Item) -> Bool { if case .practitioner = i { true } else { false } }
    private static func isEvent(_ i: Proposal.Item) -> Bool { if case .event = i { true } else { false } }
    private static func isTreatment(_ i: Proposal.Item) -> Bool { if case .treatment = i { true } else { false } }
    private static func isFollowUp(_ i: Proposal.Item) -> Bool {
        switch i { case .reminder, .appointment: true; default: false }
    }

    private func reload() {
        let snapshots = ((try? context.fetch(FetchDescriptor<Practitioner>())) ?? []).map {
            ProposalMatcher.PractitionerSnapshot(id: $0.persistentModelID, name: $0.name, specialty: $0.specialty,
                                                 address: $0.address, phone: $0.phone, email: $0.email)
        }
        loaded = ProposalMatcher.rematchPractitioners(analysis.proposals, existing: snapshots)
        proposals = loaded
        extracted = analysis.extracted
        staleBanner = false
    }

    private func reanalyze() {
        queue.start([folder.url(forRelativePath: analysis.relativePath)], folder: folder, context: context)
    }

    var body: some View {
        let names = Dictionary(proposals.compactMap { p -> (PractitionerRef, String)? in
            if case .practitioner(let d) = p.item { return (d.ref, d.existingName ?? d.name) } else { return nil }
        }, uniquingKeysWith: { a, _ in a })
        VStack(alignment: .leading, spacing: 8) {
            if staleBanner {
                HStack {
                    Label("Analyse mise à jour", systemImage: "arrow.triangle.2.circlepath")
                    Button("Recharger") { reload() }
                }.font(.caption).foregroundStyle(.orange)
            }
            if let doc = extracted {
                Text(doc.kind.label).font(.headline)
                if !doc.summary.isEmpty { Text(doc.summary).foregroundStyle(.secondary) }
            }
            HStack(spacing: 8) {
                if analysis.engine == .rules { Label("Analyse simplifiée", systemImage: "wand.and.rays.inverse").font(.caption) }
                if analysis.usedOCR { Label("Texte lu par OCR", systemImage: "text.viewfinder").font(.caption) }
            }.foregroundStyle(.orange)
            if analysis.state == .failed {
                Label(analysis.failureReason.isEmpty ? "L'analyse a échoué" : analysis.failureReason,
                      systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red)
                Spacer()
            } else {
                Form {
                    sectionView("Praticien", names, Self.isPractitioner)
                    sectionView("Événements", names, Self.isEvent)
                    sectionView("Traitements", names, Self.isTreatment)
                    sectionView("Suivis", names, Self.isFollowUp)
                }.formStyle(.grouped)
            }
            HStack {
                if analysis.state == .failed {
                    Button("Ignorer") {
                        let path = analysis.relativePath
                        analysis.state = .ignored
                        try? context.save()
                        onFinished(path)
                    }
                    Spacer()
                    Button("Réessayer") { reanalyze() }.keyboardShortcut(.defaultAction)
                } else {
                    Button("Réanalyser") { reanalyze() }
                    Spacer()
                    Button("Ignorer ce document") {
                        let path = analysis.relativePath
                        analysis.state = .ignored
                        try? context.save()
                        onFinished(path)
                    }
                    Button("Valider la sélection") {
                        let path = analysis.relativePath
                        analysis.proposals = proposals
                        do {
                            try ProposalApplier.apply(analysis, in: context)
                            onFinished(path)
                        } catch { self.error = error.localizedDescription }
                    }.keyboardShortcut(.defaultAction).disabled(analysis.state != .pending)
                }
            }
        }
        .onAppear { reload() }
        .onChange(of: analysis.analyzedAt) {
            if proposals == loaded { reload() } else { staleBanner = true }
        }
        .alert("Erreur", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK") {}
        } message: { Text(error ?? "") }
    }
}
