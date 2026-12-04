import Foundation

enum Recurrence: Equatable, Hashable {
    case none, days(Int), months(Int), years(Int)

    init(kind: String, value: Int) {
        switch kind {
        case "days": self = .days(value)
        case "months": self = .months(value)
        case "years": self = .years(value)
        default: self = .none
        }
    }

    var kind: String {
        switch self {
        case .none: "none"
        case .days: "days"
        case .months: "months"
        case .years: "years"
        }
    }

    var value: Int {
        switch self {
        case .none: 0
        case .days(let n), .months(let n), .years(let n): n
        }
    }

    var label: String {
        switch self {
        case .none: "Une seule fois"
        case .days(let n): n == 1 ? "Tous les jours" : "Tous les \(n) jours"
        case .months(let n): n == 1 ? "Tous les mois" : "Tous les \(n) mois"
        case .years(let n): n == 1 ? "Tous les ans" : "Tous les \(n) ans"
        }
    }
}

enum ReminderSchedule {
    static func next(after date: Date, recurrence: Recurrence, calendar: Calendar = Calendar(identifier: .gregorian)) -> Date? {
        switch recurrence {
        case .none: nil
        case .days(let n): calendar.date(byAdding: .day, value: max(n, 1), to: date)
        case .months(let n): calendar.date(byAdding: .month, value: max(n, 1), to: date)
        case .years(let n): calendar.date(byAdding: .year, value: max(n, 1), to: date)
        }
    }
}
