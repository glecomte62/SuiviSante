import SwiftData
import XCTest
@testable import SuiviSante

final class SchemaMigrationTests: XCTestCase {
    /// Une base créée avec le modèle 1.2 (sans HealthEvent ni DocumentAnalysis) s'ouvre avec le modèle 1.3.
    @MainActor
    func testStoreFrom12OpensWith13() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("test.store")

        let old = SchemaModels.all.filter { $0 != HealthEvent.self && $0 != DocumentAnalysis.self }
        do {
            let c = try ModelContainer(for: Schema(old), configurations: ModelConfiguration(url: url))
            c.mainContext.insert(Practitioner(name: "Docteur Fictif"))
            try c.mainContext.save()
        }
        let c = try ModelContainer(for: Schema(SchemaModels.all), configurations: ModelConfiguration(url: url))
        let ctx = c.mainContext
        XCTAssertEqual(try ctx.fetch(FetchDescriptor<Practitioner>()).map(\.name), ["Docteur Fictif"])
        ctx.insert(HealthEvent(kind: .consultation, date: nil, title: "Événement fictif"))
        try ctx.save()
        XCTAssertEqual(try ctx.fetch(FetchDescriptor<HealthEvent>()).count, 1)
    }
}
