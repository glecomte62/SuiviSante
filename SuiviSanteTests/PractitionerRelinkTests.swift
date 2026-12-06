import SwiftData
import XCTest
@testable import SuiviSante

@MainActor
final class PractitionerRelinkTests: XCTestCase {
    func testRelinkSetsIdentityAndClearsFieldsAlreadyOnFile() throws {
        let container = try ModelContainer(for: Schema(SchemaModels.all),
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let p = Practitioner(name: "Dr Exemple", specialty: "Cardiologie")
        p.phone = "0102030405"
        container.mainContext.insert(p)
        try container.mainContext.save()
        var draft = PractitionerDraft(ref: "p1", name: "Autre", specialty: "Dermatologie", address: "1 rue Test", phone: "0600000000")
        draft.email = "a@example.org"
        let r = PractitionerRelinkMenu.relinked(draft, to: p)
        XCTAssertEqual(r.existingID, p.persistentModelID)
        XCTAssertEqual(r.existingName, "Dr Exemple")
        XCTAssertEqual(r.name, "Dr Exemple")
        XCTAssertEqual(r.specialty, "")
        XCTAssertEqual(r.phone, "")
        XCTAssertEqual(r.address, "1 rue Test")
        XCTAssertEqual(r.email, "a@example.org")
        XCTAssertFalse(r.isNew)
    }

    func testClampedDayWhenMonthChanges() {
        XCTAssertEqual(PartialDateField.clamped(year: 2023, month: 2, day: 31), PartialDate(year: 2023, month: 2, day: 28))
        XCTAssertEqual(PartialDateField.clamped(year: 2024, month: 2, day: 31), PartialDate(year: 2024, month: 2, day: 29))
        XCTAssertEqual(PartialDateField.clamped(year: 2023, month: nil, day: 5), PartialDate(year: 2023))
    }
}
