import AppKit
import XCTest
@testable import SuiviSante

final class CategoryStyleTests: XCTestCase {
    func testKnownFolders() {
        XCTAssertEqual(CategoryStyle.forFolder("PRISE DE SANG").symbol, "drop.fill")
        XCTAssertEqual(CategoryStyle.forFolder("Dentiste").symbol, "mouth.fill")
        XCTAssertEqual(CategoryStyle.forFolder("ORL").symbol, "ear.fill")
        XCTAssertEqual(CategoryStyle.forFolder("PSYCHIATRE").symbol, "brain.head.profile")
        XCTAssertEqual(CategoryStyle.forFolder("Généraliste").symbol, "stethoscope")
        XCTAssertEqual(CategoryStyle.forFolder("Divers").symbol, "folder.fill")
    }

    func testGastroFolders() {
        XCTAssertEqual(CategoryStyle.forFolder("GASTROLOGIE").symbol, "fork.knife")
        XCTAssertEqual(CategoryStyle.forFolder("Gastro-entérologie").symbol, "fork.knife")
    }

    func testLabFolder() {
        XCTAssertTrue(CategoryStyle.isLabFolder("PRISE DE SANG"))
        XCTAssertTrue(CategoryStyle.isLabFolder("Analyses"))
        XCTAssertFalse(CategoryStyle.isLabFolder("DENTISTE"))
    }

    func testAllSymbolsExist() {
        for style in CategoryStyle.rules.map(\.style) + [CategoryStyle.fallback] {
            XCTAssertNotNil(NSImage(systemSymbolName: style.symbol, accessibilityDescription: nil), style.symbol)
        }
    }
}
