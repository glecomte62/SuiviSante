import XCTest
@testable import SuiviSante

final class ReminderScheduleTests: XCTestCase {
    private func date(_ d: Int, _ m: Int, _ y: Int) -> Date {
        Calendar(identifier: .gregorian).date(from: DateComponents(year: y, month: m, day: d))!
    }

    func testNext() {
        XCTAssertEqual(ReminderSchedule.next(after: date(15, 10, 2026), recurrence: .years(1)), date(15, 10, 2027))
        XCTAssertEqual(ReminderSchedule.next(after: date(31, 1, 2026), recurrence: .months(6)), date(31, 7, 2026))
        XCTAssertEqual(ReminderSchedule.next(after: date(1, 1, 2026), recurrence: .days(10)), date(11, 1, 2026))
        XCTAssertNil(ReminderSchedule.next(after: date(1, 1, 2026), recurrence: .none))
    }

    func testRoundTrip() {
        for r in [Recurrence.none, .days(3), .months(6), .years(1)] {
            XCTAssertEqual(Recurrence(kind: r.kind, value: r.value), r)
        }
    }
}
