import XCTest
@testable import SuiviSante

final class ExtractionTypesTests: XCTestCase {
    func testKindLabelsRoundTrip() {
        for k in HealthEventKind.allCases { XCTAssertEqual(HealthEventKind(label: k.label), k) }
        for k in DocumentKind.allCases { XCTAssertEqual(DocumentKind(label: k.label), k) }
        XCTAssertEqual(HealthEventKind(label: "Opération"), .surgery)
        XCTAssertEqual(HealthEventKind(label: "inconnu"), .other)
    }

    func testDocumentKindGivesEventKind() {
        XCTAssertEqual(DocumentKind.surgeryReport.eventKind, .surgery)
        XCTAssertEqual(DocumentKind.prescription.eventKind, .consultation)
        XCTAssertEqual(DocumentKind.emergency.eventKind, .emergency)
    }

    func testCodable() throws {
        var doc = ExtractedDocument()
        doc.kind = .letter
        doc.date = PartialDate(year: 2024, month: 3)
        doc.author = ExtractedPractitioner(name: "Jeanne Fictive", specialty: "Cardiologue")
        doc.events = [ExtractedEvent(kind: .surgery, date: PartialDate(year: 2005), title: "Appendicectomie")]
        let back = try JSONDecoder().decode(ExtractedDocument.self, from: JSONEncoder().encode(doc))
        XCTAssertEqual(back, doc)
    }
}
