import XCTest
@testable import SuiviSante

final class HistoryGroupingTests: XCTestCase {
    func testGroupsByYearDescendingUndatedLast() {
        let items: [(PartialDate?, String)] = [(PartialDate(year: 2005), "a"), (nil, "b"),
                                               (PartialDate(year: 2019, month: 3), "c"), (PartialDate(year: 2019, month: 5, day: 2), "d")]
        let groups = HistoryGrouping.groups(items, date: \.0)
        XCTAssertEqual(groups.map(\.title), ["2019", "2005", "Date à compléter"])
        XCTAssertEqual(groups[0].items.map(\.1), ["d", "c"])
    }
}
