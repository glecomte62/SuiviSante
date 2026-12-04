import Foundation

/// Rythme de rappel d'un vaccin.
enum VaccineInterval: Equatable, Hashable {
    case none
    /// Chaque automne : échéance au 15 octobre de l'année suivant la dose (grippe).
    case seasonal
    case every(Recurrence)

    var storageString: String {
        switch self {
        case .none: "none"
        case .seasonal: "seasonal"
        case .every(let r): "\(r.kind):\(r.value)"
        }
    }

    init(storageString s: String) {
        switch s {
        case "none": self = .none
        case "seasonal": self = .seasonal
        default:
            let parts = s.split(separator: ":")
            let r = Recurrence(kind: parts.first.map(String.init) ?? "none", value: parts.count > 1 ? Int(parts[1]) ?? 0 : 0)
            self = r == .none ? .none : .every(r)
        }
    }

    var label: String {
        switch self {
        case .none: "Pas de rappel"
        case .seasonal: "Chaque automne (15 octobre)"
        case .every(let r): r.label
        }
    }
}

/// Maladie visée par un vaccin (catalogue en dur).
struct VaccineTarget: Identifiable, Equatable {
    var key: String
    var label: String
    var symbol: String
    var colorName: String
    /// Préfixes de mots (texte normalisé) ou expressions de plusieurs mots.
    var keywords: [String]
    /// Noms commerciaux reconnus (affichage tel quel).
    var brands: [String]
    var defaultInterval: VaccineInterval
    var id: String { key }

    static let all: [VaccineTarget] = [
        .init(key: "grippe", label: "Grippe", symbol: "thermometer.snowflake", colorName: "blue",
              keywords: ["influenza", "grippe", "influvac", "vaxigrip", "efluelda", "fluarix", "flucelvax"],
              brands: ["Influvac", "Vaxigrip", "Efluelda", "Fluarix", "Flucelvax"], defaultInterval: .seasonal),
        .init(key: "covid", label: "COVID-19", symbol: "allergens.fill", colorName: "purple",
              keywords: ["covid", "comirnaty", "spikevax", "nuvaxovid", "jcovden", "vaxzevria", "sars cov"],
              brands: ["Comirnaty", "Spikevax", "Nuvaxovid", "Jcovden", "Vaxzevria"], defaultInterval: .none),
        .init(key: "dtp", label: "Tétanos-diphtérie-polio", symbol: "bandage.fill", colorName: "orange",
              keywords: ["tetanos", "diphterie", "polio", "dtp", "dtpolio", "boostrix", "revaxis", "repevax", "tedivax"],
              brands: ["Boostrix", "Revaxis", "Repevax", "Tedivax"], defaultInterval: .every(.years(10))),
        .init(key: "hepatite_b", label: "Hépatite B", symbol: "cross.vial.fill", colorName: "yellow",
              keywords: ["hepatite b", "engerix", "hbvaxpro", "twinrix"], brands: ["Engerix", "HBVaxPro", "Twinrix"],
              defaultInterval: .none),
        .init(key: "hepatite_a", label: "Hépatite A", symbol: "cross.vial", colorName: "yellow",
              keywords: ["hepatite a", "havrix", "avaxim", "vaqta"], brands: ["Havrix", "Avaxim", "Vaqta"], defaultInterval: .none),
        .init(key: "pneumocoque", label: "Pneumocoque", symbol: "lungs.fill", colorName: "teal",
              keywords: ["pneumo", "prevenar", "vaxneuvance", "capvaxive"], brands: ["Prevenar", "Pneumovax", "Vaxneuvance", "Capvaxive"],
              defaultInterval: .none),
        .init(key: "zona", label: "Zona", symbol: "flame.fill", colorName: "red",
              keywords: ["zona", "shingrix", "zostavax"], brands: ["Shingrix", "Zostavax"], defaultInterval: .none),
        .init(key: "ror", label: "Rougeole-oreillons-rubéole", symbol: "circle.hexagongrid.fill", colorName: "pink",
              keywords: ["rougeole", "oreillons", "rubeole", "ror", "priorix", "mmr"], brands: ["Priorix", "M-M-RVaxPro"],
              defaultInterval: .none),
        .init(key: "meningocoque", label: "Méningocoque", symbol: "brain.fill", colorName: "indigo",
              keywords: ["mening", "nimenrix", "menveo", "bexsero", "trumenba", "neisvac", "menquadfi"],
              brands: ["Nimenrix", "Menveo", "Bexsero", "Trumenba", "Neisvac", "MenQuadfi"], defaultInterval: .none),
        .init(key: "hpv", label: "Papillomavirus (HPV)", symbol: "shield.lefthalf.filled", colorName: "mint",
              keywords: ["papillomavirus", "hpv", "gardasil", "cervarix"], brands: ["Gardasil", "Cervarix"], defaultInterval: .none),
        .init(key: "fievre_jaune", label: "Fièvre jaune", symbol: "sun.max.fill", colorName: "yellow",
              keywords: ["fievre jaune", "stamaril"], brands: ["Stamaril"], defaultInterval: .none),
        .init(key: "encephalite", label: "Encéphalite à tiques", symbol: "ant.fill", colorName: "brown",
              keywords: ["encephalite", "ticovac", "encepur"], brands: ["Ticovac", "Encepur"], defaultInterval: .none),
        .init(key: "rage", label: "Rage", symbol: "pawprint.fill", colorName: "gray",
              keywords: ["rage", "rabique", "rabipur", "verorab"], brands: ["Rabipur", "Verorab"], defaultInterval: .none),
        .init(key: "autre", label: "Autre vaccin", symbol: "syringe.fill", colorName: "green",
              keywords: [], brands: [], defaultInterval: .none),
    ]

    static func find(_ key: String) -> VaccineTarget? { all.first { $0.key == key } }

    /// Vrai si un des mots-clés figure dans le texte normalisé (préfixe de mot, ou expression).
    func matches(normalized key: String, words: [Substring]) -> Bool {
        keywords.contains { kw in
            kw.contains(" ") ? key.contains(kw) : words.contains { $0.hasPrefix(kw) }
        }
    }
}

enum VaccineState: Equatable { case upToDate, dueSoon, overdue, noBooster }

enum VaccineSchedule {
    static func nextDue(after date: Date, interval: VaccineInterval, calendar: Calendar = Calendar(identifier: .gregorian)) -> Date? {
        switch interval {
        case .none: return nil
        case .seasonal:
            let year = calendar.component(.year, from: date) + 1
            return calendar.date(from: DateComponents(year: year, month: 10, day: 15))
        case .every(let r): return ReminderSchedule.next(after: date, recurrence: r, calendar: calendar)
        }
    }

    static func state(nextDue: Date?, today: Date = Date(), calendar: Calendar = .current) -> VaccineState {
        guard let nextDue else { return .noBooster }
        let start = calendar.startOfDay(for: today)
        if nextDue < start { return .overdue }
        if let soon = calendar.date(byAdding: .day, value: 60, to: start), nextDue <= soon { return .dueSoon }
        return .upToDate
    }
}

struct ParsedVaccination: Identifiable, Equatable {
    var id = UUID()
    var target: String
    var vaccineName: String
    var lot: String?
    var date: Date

    static func == (a: Self, b: Self) -> Bool {
        a.target == b.target && a.vaccineName == b.vaccineName && a.lot == b.lot && a.date == b.date
    }
}

/// Repère les vaccinations dans le texte d'un certificat : une ligne = un mot-clé de vaccin + une date.
enum VaccinationTextParser {
    private static let dateRegex = try! NSRegularExpression(pattern: #"(\d{1,2})/(\d{1,2})/(\d{2,4})"#)
    private static let lotRegex = try! NSRegularExpression(pattern: #"^[A-Za-z0-9-]{2,12}$"#)
    private static let ignored = ["date du certificat", "situation en date", "ne e le", "nee le", "ne le", "imprime le"]

    static func parse(_ text: String) -> [ParsedVaccination] {
        var result: [ParsedVaccination] = []
        for raw in text.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            let key = TextNormalizer.key(line)
            guard !line.isEmpty, !ignored.contains(where: { key.contains($0) }) else { continue }
            let ns = line as NSString
            guard let m = dateRegex.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)),
                  let date = LabReportParser.makeDate(ns.substring(with: m.range(at: 1)), ns.substring(with: m.range(at: 2)),
                                                      ns.substring(with: m.range(at: 3))) else { continue }
            let words = key.split(separator: " ")
            guard let target = VaccineTarget.all.first(where: { $0.matches(normalized: key, words: words) }) else { continue }

            let beforeDate = ns.substring(to: m.range.location)
            let tokens = beforeDate.split(whereSeparator: \.isWhitespace).map(String.init)
            var brandIndex: Int?
            var name = target.label
            outer: for (i, token) in tokens.enumerated() {
                let t = TextNormalizer.key(token)
                for brand in target.brands where t.hasPrefix(TextNormalizer.key(brand)) {
                    name = brand
                    brandIndex = i
                    break outer
                }
            }
            var lot: String?
            if let brandIndex {
                lot = tokens[(brandIndex + 1)...].last { token in
                    token.contains(where: \.isNumber)
                        && lotRegex.firstMatch(in: token, range: NSRange(location: 0, length: (token as NSString).length)) != nil
                }
            }
            result.append(ParsedVaccination(target: target.key, vaccineName: name, lot: lot, date: date))
        }
        return result
    }
}
