import Foundation

/// Date à précision variable : « 2005 », « mars 2019 », « 12 mars 2019 ». Jamais complétée artificiellement.
struct PartialDate: Codable, Hashable, Comparable, Sendable {
    enum Precision: Int, Codable, Sendable { case year, month, day }

    let year: Int
    let month: Int?
    let day: Int?

    init?(year: Int, month: Int? = nil, day: Int? = nil) {
        guard (1900...2100).contains(year) else { return nil }
        if let month, !(1...12).contains(month) { return nil }
        let keptDay = month == nil ? nil : day
        if let d = keptDay, let m = month {
            var c = DateComponents(year: year, month: m, day: d)
            c.calendar = Self.calendar
            guard c.isValidDate else { return nil }
        }
        self.year = year
        self.month = month
        self.day = keptDay
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let y = try c.decode(Int.self, forKey: .year)
        let m = try c.decodeIfPresent(Int.self, forKey: .month)
        let d = try c.decodeIfPresent(Int.self, forKey: .day)
        guard let valid = PartialDate(year: y, month: m, day: d), valid.month == m, valid.day == d else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Date partielle invalide"))
        }
        self = valid
    }

    private enum CodingKeys: String, CodingKey { case year, month, day }

    init(date: Date) {
        let c = Self.calendar.dateComponents([.year, .month, .day], from: date)
        self.year = c.year!
        self.month = c.month
        self.day = c.day
    }

    static let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = .current
        return c
    }()

    var precision: Precision { day != nil ? .day : (month != nil ? .month : .year) }

    /// Date de tri : parties manquantes au premier jour.
    var sortDate: Date { Self.calendar.date(from: DateComponents(year: year, month: month ?? 1, day: day ?? 1))! }

    /// Date exacte, seulement si la précision est le jour.
    var exactDate: Date? { precision == .day ? sortDate : nil }

    static func < (a: PartialDate, b: PartialDate) -> Bool {
        (a.year, a.month ?? 0, a.day ?? 0) < (b.year, b.month ?? 0, b.day ?? 0)
    }

    /// Égalité à la précision la plus faible des deux.
    func matches(_ o: PartialDate) -> Bool {
        guard year == o.year else { return false }
        guard let m1 = month, let m2 = o.month else { return true }
        guard m1 == m2 else { return false }
        guard let d1 = day, let d2 = o.day else { return true }
        return d1 == d2
    }

    static let monthNames = ["janvier", "février", "mars", "avril", "mai", "juin", "juillet", "août",
                             "septembre", "octobre", "novembre", "décembre"]

    var display: String {
        switch precision {
        case .year: "\(year)"
        case .month: "\(Self.monthNames[month! - 1]) \(year)"
        case .day: "\(day!) \(Self.monthNames[month! - 1]) \(year)"
        }
    }

    // MARK: - Analyse de texte

    private static let foldedMonths = monthNames.map { $0.folding(options: .diacriticInsensitive, locale: nil) }
    private static let monthAlternation = foldedMonths.joined(separator: "|")
    private enum Kind { case iso, dayNumeric, dayNamed, month, year }
    private static let patterns: [(NSRegularExpression, Kind)] = [
        (try! NSRegularExpression(pattern: #"(?<![0-9])([0-9]{4})-([0-9]{2})-([0-9]{2})(?![0-9])"#), .iso),
        (try! NSRegularExpression(pattern: #"(?<![0-9])([0-9]{1,2})[/.-]([0-9]{1,2})[/.-]([0-9]{4})(?![0-9])"#), .dayNumeric),
        (try! NSRegularExpression(pattern: #"\b([0-9]{1,2}|1er)\s+(\#(monthAlternation))\s+([0-9]{4})\b"#), .dayNamed),
        (try! NSRegularExpression(pattern: #"\b(\#(monthAlternation))\s+([0-9]{4})\b"#), .month),
        (try! NSRegularExpression(pattern: #"\ben\s+([0-9]{4})\b"#), .year),
    ]

    /// Toutes les dates du texte, dans l'ordre d'apparition (sans chevauchement).
    static func all(in text: String) -> [PartialDate] {
        let folded = text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "fr_FR"))
        let ns = folded as NSString
        var found: [(NSRange, PartialDate)] = []
        for (regex, kind) in patterns {
            for m in regex.matches(in: folded, range: NSRange(location: 0, length: ns.length)) {
                guard !found.contains(where: { NSIntersectionRange($0.0, m.range).length > 0 }) else { continue }
                let g = { (i: Int) in ns.substring(with: m.range(at: i)) }
                let date: PartialDate?
                switch kind {
                case .iso:
                    date = PartialDate(year: Int(g(1))!, month: Int(g(2)), day: Int(g(3)))
                case .dayNumeric:
                    date = PartialDate(year: Int(g(3))!, month: Int(g(2)), day: Int(g(1)))
                case .dayNamed:
                    let day = g(1) == "1er" ? 1 : Int(g(1))
                    date = PartialDate(year: Int(g(3))!, month: foldedMonths.firstIndex(of: g(2)).map { $0 + 1 }, day: day)
                case .month:
                    date = PartialDate(year: Int(g(2))!, month: foldedMonths.firstIndex(of: g(1)).map { $0 + 1 })
                case .year:
                    date = PartialDate(year: Int(g(1))!)
                }
                if let date { found.append((m.range, date)) }
            }
        }
        return found.sorted { $0.0.location < $1.0.location }.map(\.1)
    }

    static func first(in text: String) -> PartialDate? { all(in: text).first }

    private static let filePatterns: [(NSRegularExpression, (Int, Int, Int))] = [
        (try! NSRegularExpression(pattern: #"(?<![0-9])([0-9]{4})[-_. ]([0-9]{2})[-_. ]([0-9]{2})(?![0-9])"#), (1, 2, 3)),
        (try! NSRegularExpression(pattern: #"(?<![0-9])([0-9]{2})[-_. ]([0-9]{2})[-_. ]([0-9]{4})(?![0-9])"#), (3, 2, 1)),
        (try! NSRegularExpression(pattern: #"(?<![0-9])([0-9]{4})([0-9]{2})([0-9]{2})(?![0-9])"#), (1, 2, 3)),
    ]

    /// Date écrite dans un nom de fichier (aaaa-mm-jj, jj-mm-aaaa, aaaammjj).
    static func fromFileName(_ name: String) -> PartialDate? {
        let ns = name as NSString
        for (regex, (y, m, d)) in filePatterns {
            for match in regex.matches(in: name, range: NSRange(location: 0, length: ns.length)) {
                let v = { (i: Int) in Int(ns.substring(with: match.range(at: i)))! }
                if let date = PartialDate(year: v(y), month: v(m), day: v(d)) { return date }
            }
        }
        return nil
    }
}
