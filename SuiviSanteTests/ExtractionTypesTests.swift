import XCTest
import SwiftUI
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

    func testTolerantDecoding() throws {
        let d = JSONDecoder()
        let doc = try d.decode(ExtractedDocument.self, from: Data(#"{"kind":"letter"}"#.utf8))
        XCTAssertEqual(doc.kind, .letter)
        XCTAssertTrue(doc.events.isEmpty && doc.allergies.isEmpty && doc.medications.isEmpty
                      && doc.followUps.isEmpty && doc.otherPractitioners.isEmpty)
        let ev = try d.decode(ExtractedEvent.self, from: Data(#"{"kind":"futureKind","title":"X"}"#.utf8))
        XCTAssertEqual(ev.kind, .other)
        XCTAssertEqual(ev.title, "X")
        let dk = try d.decode(ExtractedDocument.self, from: Data(#"{"kind":"nouveau"}"#.utf8))
        XCTAssertEqual(dk.kind, .other)
    }

    func testLabelNormalization() {
        XCTAssertEqual(HealthEventKind(label: "operation"), .surgery)
        XCTAssertEqual(HealthEventKind(label: "URGENCES"), .emergency)
    }

    func testColorNamesInPalette() {
        for k in HealthEventKind.allCases { XCTAssertTrue(Color.paletteNames.contains(k.colorName), k.colorName) }
    }
}
