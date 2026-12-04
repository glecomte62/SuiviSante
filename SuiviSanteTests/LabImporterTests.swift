import SwiftData
import XCTest
@testable import SuiviSante

@MainActor
final class LabImporterTests: XCTestCase {
    private var container: ModelContainer!
    private var context: ModelContext { container.mainContext }

    override func setUp() async throws {
        container = try ModelContainer(for: Schema(SchemaModels.all),
                                       configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    }

    private func date(_ d: Int, _ m: Int, _ y: Int) -> Date {
        Calendar(identifier: .gregorian).date(from: DateComponents(year: y, month: m, day: d))!
    }

    private func row(_ name: String, _ value: Double, previous: (Double, Date)? = nil) -> ParsedRow {
        ParsedRow(name: name, valueText: "\(value)", value: value, unit: "mg/dL", referenceText: "70 - 100",
                  category: "Glucides",
                  previous: previous.map { PreviousValue(value: $0.0, valueText: "\($0.0)", date: $0.1) })
    }

    private func reports() throws -> [LabReport] {
        try context.fetch(FetchDescriptor<LabReport>(sortBy: [SortDescriptor(\.date)]))
    }

    func testSimpleImport() throws {
        let r = try LabImporter.importRows([row("Glycémie", 95), row("Sodium", 140)], date: date(3, 2, 2025),
                                           laboratory: "Labo", sourcePath: "PRISE DE SANG/a.pdf",
                                           includeHistory: true, in: context)
        XCTAssertEqual(r.results.count, 2)
        XCTAssertFalse(r.fromHistory)
        XCTAssertEqual(try context.fetch(FetchDescriptor<LabMarker>()).count, 2)
        let g = try XCTUnwrap(r.results.first { $0.marker?.name == "Glycémie" })
        XCTAssertEqual(g.low, 70)
        XCTAssertEqual(g.high, 100)
        XCTAssertEqual(g.marker?.category, "Glucides")
    }

    func testHistoryCreatesReport() throws {
        _ = try LabImporter.importRows([row("Glycémie", 95, previous: (88, date(1, 9, 2024)))], date: date(3, 2, 2025),
                                       laboratory: "Labo", sourcePath: nil, includeHistory: true, in: context)
        let all = try reports()
        XCTAssertEqual(all.count, 2)
        XCTAssertTrue(all[0].fromHistory)
        XCTAssertEqual(all[0].date, date(1, 9, 2024))
        XCTAssertEqual(all[0].results.first?.value, 88)
    }

    func testHistoryIgnoredWhenDisabled() throws {
        _ = try LabImporter.importRows([row("Glycémie", 95, previous: (88, date(1, 9, 2024)))], date: date(3, 2, 2025),
                                       laboratory: nil, sourcePath: nil, includeHistory: false, in: context)
        XCTAssertEqual(try reports().count, 1)
    }

    func testHistorySharedAcrossImportsWithoutDuplicates() throws {
        let old = date(1, 9, 2024)
        _ = try LabImporter.importRows([row("Glycémie", 95, previous: (88, old))], date: date(3, 2, 2025),
                                       laboratory: nil, sourcePath: "a.pdf", includeHistory: true, in: context)
        _ = try LabImporter.importRows([row("Glycémie", 97, previous: (99, old)), row("Sodium", 140, previous: (141, old))],
                                       date: date(4, 6, 2025), laboratory: nil, sourcePath: "b.pdf",
                                       includeHistory: true, in: context)
        let all = try reports()
        XCTAssertEqual(all.count, 3)
        let hist = all[0]
        XCTAssertEqual(hist.results.count, 2)
        // La valeur existante (88) n'est pas écrasée par la seconde antériorité (99).
        XCTAssertEqual(hist.results.first { $0.marker?.name == "Glycémie" }?.value, 88)
        XCTAssertEqual(try context.fetch(FetchDescriptor<LabMarker>()).count, 2)
    }

    func testLaterPdfCompletesHistoryReport() throws {
        let old = date(1, 9, 2024)
        _ = try LabImporter.importRows([row("Glycémie", 95, previous: (88, old))], date: date(3, 2, 2025),
                                       laboratory: nil, sourcePath: "b.pdf", includeHistory: true, in: context)
        let r = try LabImporter.importRows([row("Glycémie", 88.5), row("Sodium", 139)], date: old,
                                           laboratory: "Labo", sourcePath: "a.pdf", includeHistory: true, in: context)
        let all = try reports()
        XCTAssertEqual(all.count, 2)
        XCTAssertFalse(r.fromHistory)
        XCTAssertEqual(r.sourcePath, "a.pdf")
        XCTAssertEqual(r.results.count, 2)
        XCTAssertEqual(r.results.first { $0.marker?.name == "Glycémie" }?.value, 88.5)
    }

    func testSamePdfTwiceFails() throws {
        _ = try LabImporter.importRows([row("Glycémie", 95)], date: date(3, 2, 2025), laboratory: nil,
                                       sourcePath: "a.pdf", includeHistory: true, in: context)
        XCTAssertThrowsError(try LabImporter.importRows([row("Glycémie", 95)], date: date(3, 2, 2025), laboratory: nil,
                                                        sourcePath: "a.pdf", includeHistory: true, in: context))
    }

    func testMarkerMatchedByNormalizedName() throws {
        _ = try LabImporter.importRows([row("Cholestérol total", 230)], date: date(3, 2, 2025), laboratory: nil,
                                       sourcePath: nil, includeHistory: true, in: context)
        _ = try LabImporter.importRows([row("CHOLESTEROL  TOTAL", 220)], date: date(3, 3, 2025), laboratory: nil,
                                       sourcePath: nil, includeHistory: true, in: context)
        let markers = try context.fetch(FetchDescriptor<LabMarker>())
        XCTAssertEqual(markers.count, 1)
        XCTAssertEqual(markers[0].results.count, 2)
    }
}
