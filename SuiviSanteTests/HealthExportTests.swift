import SwiftData
import XCTest
@testable import SuiviSante

/// Export Santé fictif.
private let xml = """
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE HealthData [ <!ELEMENT HealthData (Record)*> ]>
<HealthData locale="fr_FR">
 <Record type="HKQuantityTypeIdentifierBodyMass" sourceName="Balance" unit="kg" startDate="2025-01-10 08:00:00 +0100" endDate="2025-01-10 08:00:00 +0100" value="80.5"/>
 <Record type="HKQuantityTypeIdentifierBodyMass" sourceName="Balance" unit="lb" startDate="2025-02-10 08:00:00 +0100" endDate="2025-02-10 08:00:00 +0100" value="176"/>
 <Record type="HKQuantityTypeIdentifierBodyTemperature" sourceName="Santé" unit="degF" startDate="2025-01-11 20:00:00 +0100" endDate="2025-01-11 20:00:00 +0100" value="100.4"/>
 <Record type="HKQuantityTypeIdentifierOxygenSaturation" sourceName="Montre" unit="%" startDate="2025-01-12 03:00:00 +0100" endDate="2025-01-12 03:00:00 +0100" value="0.97"/>
 <Record type="HKQuantityTypeIdentifierBloodGlucose" sourceName="Santé" unit="mmol&lt;180.1558800000541&gt;/L" startDate="2025-01-12 07:00:00 +0100" endDate="2025-01-12 07:00:00 +0100" value="5"/>
 <Record type="HKQuantityTypeIdentifierStepCount" sourceName="iPhone" unit="count" startDate="2025-01-10 09:00:00 +0100" endDate="2025-01-10 10:00:00 +0100" value="1000"/>
 <Record type="HKQuantityTypeIdentifierStepCount" sourceName="iPhone" unit="count" startDate="2025-01-10 18:00:00 +0100" endDate="2025-01-10 19:00:00 +0100" value="2000"/>
 <Record type="HKQuantityTypeIdentifierStepCount" sourceName="Montre" unit="count" startDate="2025-01-10 09:00:00 +0100" endDate="2025-01-10 10:00:00 +0100" value="3500"/>
 <Record type="HKQuantityTypeIdentifierHeartRate" sourceName="Montre" unit="count/min" startDate="2025-01-10 09:00:00 +0100" endDate="2025-01-10 09:00:00 +0100" value="72"/>
 <Record type="HKQuantityTypeIdentifierRestingHeartRate" sourceName="Montre" unit="count/min" startDate="2025-01-10 23:00:00 +0100" endDate="2025-01-10 23:00:00 +0100" value="58"/>
 <Workout workoutActivityType="HKWorkoutActivityTypeWalking"/>
</HealthData>
"""

final class HealthExportParserTests: XCTestCase {
    private func summary() throws -> HealthImportSummary {
        try HealthExportParser.parse(stream: InputStream(data: Data(xml.utf8)))
    }

    func testConversions() throws {
        let s = try summary()
        let weights = try XCTUnwrap(s.samples["weight"])
        XCTAssertEqual(weights.count, 2)
        XCTAssertEqual(weights[0].value, 80.5, accuracy: 0.001)
        XCTAssertEqual(weights[1].value, 79.83, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(s.samples["temperature"]?.first).value, 38.0, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(s.samples["spo2"]?.first).value, 97, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(s.samples["glucose"]?.first).value, 90.08, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(s.samples["resting_hr"]?.first).value, 58)
        XCTAssertNil(s.samples["heart_rate"])
    }

    func testStepsUseBestSourcePerDay() throws {
        let steps = try XCTUnwrap(try summary().samples["steps"])
        XCTAssertEqual(steps.count, 1)
        XCTAssertEqual(steps[0].value, 3500)
    }
}

@MainActor
final class HealthImporterTests: XCTestCase {
    func testReimportSkipsDuplicates() throws {
        let container = try ModelContainer(for: Schema(SchemaModels.all),
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let ctx = container.mainContext
        Seed.run(in: ctx)
        let s = try HealthExportParser.parse(stream: InputStream(data: Data(xml.utf8)))
        let first = try HealthImporter.importSamples(s, kinds: Set(s.samples.keys), in: ctx)
        XCTAssertEqual(first.added, 7)
        let second = try HealthImporter.importSamples(s, kinds: Set(s.samples.keys), in: ctx)
        XCTAssertEqual(second.added, 0)
        XCTAssertEqual(second.skipped, 7)
        let types = try ctx.fetch(FetchDescriptor<MeasureType>())
        let weight = try XCTUnwrap(types.first { $0.healthKey == "weight" })
        XCTAssertEqual(weight.name, "Poids")
        XCTAssertEqual(weight.measures.count, 2)
    }
}
