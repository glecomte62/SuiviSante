import XCTest
@testable import SuiviSante

private func day(_ d: Int, _ m: Int, _ y: Int) -> Date {
    Calendar(identifier: .gregorian).date(from: DateComponents(year: y, month: m, day: d))!
}

final class VaccinationTextParserTests: XCTestCase {
    func testCertificateTable() {
        let text = """
        Service de médecine du travail
        Concerne : DUPONT, Jean - Né(e) le 01/01/1980
        Certificat de vaccination
        Vaccination                       Vaccin                 Lot          Date   Date de rappel
        Influenza-Trivalent               Influvac               AB12    03/11/2024
        Tétanos-Diphtérie                 Boostrix               X9Z7    15/06/2019
        Date du certificat: 03/11/2024
        """
        let found = VaccinationTextParser.parse(text)
        XCTAssertEqual(found.count, 2)
        XCTAssertEqual(found[0].target, "grippe")
        XCTAssertEqual(found[0].vaccineName, "Influvac")
        XCTAssertEqual(found[0].lot, "AB12")
        XCTAssertEqual(found[0].date, day(3, 11, 2024))
        XCTAssertEqual(found[1].target, "dtp")
        XCTAssertEqual(found[1].vaccineName, "Boostrix")
        XCTAssertEqual(found[1].date, day(15, 6, 2019))
    }

    func testCovidList() {
        let text = """
        Vaccination(s) COVID-19 enregistrée(s)
        Situation en date du 10/06/2021:
        Vaccin(s)                     Administré(s) le
        Comirnaty - Pfizer/BioNTech (1 dosis)        02/05/2021
        Spikevax - Moderna (2 dosis)        30/05/2021
        """
        let found = VaccinationTextParser.parse(text)
        XCTAssertEqual(found.map(\.target), ["covid", "covid"])
        XCTAssertEqual(found.map(\.vaccineName), ["Comirnaty", "Spikevax"])
        XCTAssertEqual(found[0].date, day(2, 5, 2021))
        XCTAssertNil(found[0].lot)
    }

    func testNothing() {
        XCTAssertTrue(VaccinationTextParser.parse("Ordonnance\nDoliprane 1000 mg 12/12/2024").isEmpty)
    }
}

final class VaccineStatusTests: XCTestCase {
    func testSeasonalFlu() {
        XCTAssertEqual(VaccineSchedule.nextDue(after: day(4, 11, 2025), interval: .seasonal), day(15, 10, 2026))
        XCTAssertEqual(VaccineSchedule.nextDue(after: day(20, 9, 2025), interval: .seasonal), day(15, 10, 2026))
    }

    func testRecurrence() {
        XCTAssertEqual(VaccineSchedule.nextDue(after: day(15, 6, 2019), interval: .every(.years(10))), day(15, 6, 2029))
        XCTAssertNil(VaccineSchedule.nextDue(after: day(1, 1, 2021), interval: .none))
    }

    func testStates() {
        let today = day(1, 10, 2026)
        XCTAssertEqual(VaccineSchedule.state(nextDue: day(15, 10, 2026), today: today), .dueSoon)
        XCTAssertEqual(VaccineSchedule.state(nextDue: day(1, 1, 2030), today: today), .upToDate)
        XCTAssertEqual(VaccineSchedule.state(nextDue: day(1, 9, 2026), today: today), .overdue)
        XCTAssertEqual(VaccineSchedule.state(nextDue: nil, today: today), .noBooster)
    }

    func testCatalogDefaults() {
        XCTAssertEqual(VaccineTarget.find("grippe")?.defaultInterval, .seasonal)
        XCTAssertEqual(VaccineTarget.find("dtp")?.defaultInterval, .every(.years(10)))
        XCTAssertEqual(VaccineTarget.find("covid")?.defaultInterval, VaccineInterval.none)
    }
}
