import SwiftData
import XCTest
@testable import SuiviSante

private struct StubModel: DocumentUnderstanding {
    func extract(chunk: String, fileName: String, category: String) async throws -> ExtractedDocument {
        var d = ExtractedDocument()
        d.summary = "Résumé fictif."
        return d
    }
}

/// Modèle fictif lent : ne rend la main que si la tâche est annulée.
private struct SlowModel: DocumentUnderstanding {
    func extract(chunk: String, fileName: String, category: String) async throws -> ExtractedDocument {
        try await Task.sleep(for: .seconds(30))
        return ExtractedDocument()
    }
}

@MainActor
final class AnalysisQueueTests: XCTestCase {
    private var root: URL!
    private var container: ModelContainer!
    private var context: ModelContext { container.mainContext }

    override func setUp() async throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root.appendingPathComponent("GENERALISTE"), withIntermediateDirectories: true)
        let s = NSAttributedString(string: "Docteur Jean Fictif\nConsultation du 03/03/2024")
        let data = try s.data(from: NSRange(location: 0, length: s.length),
                              documentAttributes: [.documentType: NSAttributedString.DocumentType.officeOpenXML])
        try data.write(to: root.appendingPathComponent("GENERALISTE/lettre.docx"))
        try Data().write(to: root.appendingPathComponent("GENERALISTE/vide.docx"))
        container = try ModelContainer(for: Schema(SchemaModels.all),
                                       configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    }

    override func tearDown() async throws { try? FileManager.default.removeItem(at: root) }

    func testAnalyzeAllThenNothingPending() async throws {
        let folder = MedicalFolder(root: root)
        let queue = AnalysisQueue(analyzer: DocumentAnalyzer(model: StubModel()))
        XCTAssertEqual(queue.pending(folder: folder, context: context).count, 2)
        queue.start(queue.pending(folder: folder, context: context), folder: folder, context: context)
        await queue.waitUntilIdle()
        let analyses = try context.fetch(FetchDescriptor<DocumentAnalysis>(sortBy: [SortDescriptor(\.relativePath)]))
        XCTAssertEqual(analyses.map(\.relativePath), ["GENERALISTE/lettre.docx", "GENERALISTE/vide.docx"])
        XCTAssertEqual(analyses[0].state, .pending)
        XCTAssertEqual(analyses[0].engine, .apple)
        XCTAssertFalse(analyses[0].proposals.isEmpty)
        XCTAssertEqual(analyses[1].state, .failed)
        XCTAssertFalse(analyses[1].failureReason.isEmpty)
        XCTAssertEqual(queue.pending(folder: folder, context: context).count, 0)
    }

    func testChangedFileIsPendingAgainAndDeletedIsPruned() async throws {
        let folder = MedicalFolder(root: root)
        let queue = AnalysisQueue(analyzer: DocumentAnalyzer(model: nil))
        queue.start(queue.pending(folder: folder, context: context), folder: folder, context: context)
        await queue.waitUntilIdle()
        let url = root.appendingPathComponent("GENERALISTE/lettre.docx")
        try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(60)], ofItemAtPath: url.path)
        XCTAssertEqual(queue.pending(folder: folder, context: context).map(\.lastPathComponent), ["lettre.docx"])
        try FileManager.default.removeItem(at: url)
        folder.rescan()
        queue.pruneMissing(folder: folder, context: context)
        XCTAssertEqual(try context.fetch(FetchDescriptor<DocumentAnalysis>()).count, 1)
    }

    func testReanalysisOfValidatedUnchangedDocumentGoesBackToPending() async throws {
        let folder = MedicalFolder(root: root)
        let queue = AnalysisQueue(analyzer: DocumentAnalyzer(model: nil))
        let url = root.appendingPathComponent("GENERALISTE/lettre.docx")
        queue.start([url], folder: folder, context: context)
        await queue.waitUntilIdle()
        let a = try XCTUnwrap(try context.fetch(FetchDescriptor<DocumentAnalysis>()).first)
        a.state = .validated
        try context.save()
        XCTAssertEqual(queue.pending(folder: folder, context: context).count, 1) // vide.docx seulement
        queue.start([url], folder: folder, context: context)
        await queue.waitUntilIdle()
        XCTAssertEqual(a.state, .pending)
    }

    func testStopCancelsWithoutSavingAnything() async throws {
        let folder = MedicalFolder(root: root)
        let queue = AnalysisQueue(analyzer: DocumentAnalyzer(model: SlowModel()))
        let url = root.appendingPathComponent("GENERALISTE/lettre.docx")
        queue.start([url], folder: folder, context: context)
        XCTAssertTrue(queue.isRunning)
        try await Task.sleep(for: .milliseconds(200))
        let t0 = Date()
        queue.stop()
        XCTAssertFalse(queue.isRunning)
        await queue.waitUntilIdle()
        XCTAssertLessThan(Date().timeIntervalSince(t0), 5)
        XCTAssertEqual(try context.fetch(FetchDescriptor<DocumentAnalysis>()).count, 0)
        XCTAssertEqual(queue.pending(folder: folder, context: context).count, 2)
    }

    func testStopKeepsPreviousAnalysisUntouched() async throws {
        let folder = MedicalFolder(root: root)
        let url = root.appendingPathComponent("GENERALISTE/lettre.docx")
        let previous = DocumentAnalysis(relativePath: "GENERALISTE/lettre.docx", fingerprint: "ancienne", engine: .apple)
        previous.state = .validated
        context.insert(previous)
        try context.save()
        let queue = AnalysisQueue(analyzer: DocumentAnalyzer(model: SlowModel()))
        queue.start([url], folder: folder, context: context)
        try await Task.sleep(for: .milliseconds(200))
        queue.stop()
        await queue.waitUntilIdle()
        let all = try context.fetch(FetchDescriptor<DocumentAnalysis>())
        XCTAssertEqual(all.count, 1)
        XCTAssertEqual(all[0].state, .validated)
        XCTAssertEqual(all[0].fingerprint, "ancienne")
    }

    func testStartSkipsDocumentAlreadyInFlight() async throws {
        let folder = MedicalFolder(root: root)
        let queue = AnalysisQueue(analyzer: DocumentAnalyzer(model: SlowModel()))
        let url = root.appendingPathComponent("GENERALISTE/lettre.docx")
        queue.start([url], folder: folder, context: context)
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertEqual(queue.current, url)
        queue.start([url], folder: folder, context: context)
        XCTAssertEqual(queue.total, 1)
        queue.stop()
        await queue.waitUntilIdle()
    }

    func testPruneDoesNothingWhenFolderIsEmpty() async throws {
        let folder = MedicalFolder(root: root)
        let queue = AnalysisQueue(analyzer: DocumentAnalyzer(model: nil))
        queue.start(queue.pending(folder: folder, context: context), folder: folder, context: context)
        await queue.waitUntilIdle()
        XCTAssertEqual(queue.pendingURLs.count, 0)
        try FileManager.default.removeItem(at: root.appendingPathComponent("GENERALISTE"))
        folder.rescan()
        XCTAssertTrue(folder.allFiles.isEmpty)
        queue.pruneMissing(folder: folder, context: context)
        XCTAssertEqual(try context.fetch(FetchDescriptor<DocumentAnalysis>()).count, 2)
    }

    func testAutoAnalyzeDefaultsToTrue() {
        UserDefaults.standard.removeObject(forKey: "autoAnalyzeNewDocuments")
        XCTAssertTrue(AppSettings.autoAnalyzeNewDocuments)
    }

    func testSnapshotCarriesRemindersAppointmentsAndDocumentTreatments() throws {
        let day = PartialDate(year: 2024, month: 3, day: 1)!.sortDate
        context.insert(Reminder(title: "Contrôle", dueDate: day))
        context.insert(Appointment(date: day, reason: "Échographie"))
        let t = Treatment(name: "Médicament Fictif")
        t.documentPath = "GENERALISTE/lettre.docx"
        t.end = day // terminé
        context.insert(t)
        let other = Treatment(name: "Autre Fictif")
        other.documentPath = "GENERALISTE/autre.docx"
        context.insert(other)
        let snap = AnalysisQueue().existingSnapshot(context, catalog: nil, documentPath: "GENERALISTE/lettre.docx")
        XCTAssertEqual(snap.reminders.map(\.text), ["Contrôle"])
        XCTAssertEqual(snap.appointments.map(\.text), ["Échographie"])
        XCTAssertEqual(snap.documentTreatments, ["Médicament Fictif"])
    }
}
