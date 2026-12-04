import Foundation

struct PreviousValue: Equatable {
    var value: Double
    var valueText: String
    var date: Date
}

struct ParsedRow: Equatable, Identifiable {
    var id = UUID()
    var name: String
    var valueText: String
    var value: Double
    var unit: String
    var referenceText: String
    var category: String?
    var previous: PreviousValue?

    static func == (a: ParsedRow, b: ParsedRow) -> Bool {
        a.name == b.name && a.valueText == b.valueText && a.value == b.value && a.unit == b.unit
            && a.referenceText == b.referenceText && a.category == b.category && a.previous == b.previous
    }
}

struct ParsedLabReport {
    var date: Date?
    var laboratory: String?
    var rows: [ParsedRow]
}

/// Lit le texte (extrait par PDFKit) d'un compte-rendu de laboratoire. Fonction pure.
enum LabReportParser {
    private static let num = #"[<>]?\s?\d+(?:[.,]\d+)?"#
    private static let datePattern = #"(\d{1,2})/(\d{1,2})/(\d{2,4})"#
    private static let previousSuffix = try! NSRegularExpression(
        pattern: "\\s+(?:\\.\\s+)?(\(num))\\s+\\(\(datePattern)\\)\\s*$")
    private static let trailingDot = try! NSRegularExpression(pattern: #"\s+\.$"#)
    private static let rowRegex = try! NSRegularExpression(
        pattern: "^(.*?\\p{L}.*?)\\s+(\(num))\\s+(\\S+)(?:\\s+(.+))?$")
    private static let valueFirstRegex = try! NSRegularExpression(
        pattern: "^(\(num))\\s+(\\S+)(?:\\s+(.+))?$")
    private static let unitContinuation = try! NSRegularExpression(pattern: #"^(\S+)\s+(.+)$"#)
    private static let sampledRegex = try! NSRegularExpression(pattern: "Prélevé le \(datePattern)", options: .caseInsensitive)
    private static let anyDateRegex = try! NSRegularExpression(pattern: datePattern)

    private static let ignoredPrefixes = [
        "patient", "docteur", "dr.", "dr ", "ph.", "nos références", "prélevé", "complet du", "page ",
        "nom résultat", "date de naissance", "numéro", "index", "validé", "dernier compte", "agrément",
        "secrétariat", "previsualisation",
    ]

    private struct Line {
        var text: String
        var previous: PreviousValue?
    }

    static func parse(_ text: String) -> ParsedLabReport {
        let rawLines = text.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }

        let laboratory = rawLines.first { $0.localizedCaseInsensitiveContains("laboratoire") }
        let date = firstDate(in: text, regex: sampledRegex) ?? firstDate(in: text, regex: anyDateRegex)

        let lines = rawLines.filter { line in
            let l = line.lowercased()
            return !l.hasPrefix("-") && !ignoredPrefixes.contains { l.hasPrefix($0) }
        }.map(clean)

        var rows: [ParsedRow] = []
        var category: String?
        var i = 0
        while i < lines.count {
            let line = lines[i]
            let next = i + 1 < lines.count ? lines[i + 1] : nil

            // Ligne de résultat complète, ou dont l'unité continue sur la ligne suivante.
            if var row = matchRow(line.text) {
                row.previous = line.previous
                if !row.referenceText.isEmpty {
                    row.category = category
                    rows.append(row)
                    i += 1
                    continue
                }
                if let next, let (unitTail, ref) = splitUnitContinuation(next.text) {
                    row.unit += " " + unitTail
                    row.referenceText = ref
                    row.previous = row.previous ?? next.previous
                    row.category = category
                    rows.append(row)
                    i += 2
                    continue
                }
            }

            // Nom coupé : « Nom (Début- » puis « valeur unité réf » puis éventuellement « Fin) ».
            if let next, line.text.hasSuffix("-") || line.text.hasSuffix("("),
               let (valueText, unit, ref) = matchValueFirst(next.text), let value = NumberParsing.double(valueText) {
                var name = line.text
                var consumed = 2
                if i + 2 < lines.count {
                    let tail = lines[i + 2].text
                    if tail.hasSuffix(")"), tail.count < 40, !tail.contains(where: \.isNumber) {
                        name += tail
                        consumed = 3
                    }
                }
                rows.append(ParsedRow(name: name, valueText: valueText, value: value, unit: unit,
                                      referenceText: ref, category: category, previous: next.previous))
                i += consumed
                continue
            }

            if isSectionTitle(line.text) { category = line.text }
            i += 1
        }
        return ParsedLabReport(date: date, laboratory: laboratory, rows: rows)
    }

    // MARK: - Helpers

    private static func clean(_ raw: String) -> Line {
        var s = raw
        var previous: PreviousValue?
        let ns = s as NSString
        if let m = previousSuffix.firstMatch(in: s, range: NSRange(location: 0, length: ns.length)) {
            let valueText = ns.substring(with: m.range(at: 1)).replacingOccurrences(of: " ", with: "")
            if let v = NumberParsing.double(valueText),
               let d = makeDate(ns.substring(with: m.range(at: 2)), ns.substring(with: m.range(at: 3)),
                                ns.substring(with: m.range(at: 4))) {
                previous = PreviousValue(value: v, valueText: valueText, date: d)
            }
            s = ns.substring(to: m.range.location)
        }
        s = trailingDot.stringByReplacingMatches(in: s, range: NSRange(location: 0, length: (s as NSString).length), withTemplate: "")
        return Line(text: s.trimmingCharacters(in: .whitespaces), previous: previous)
    }

    private static func matchRow(_ s: String) -> ParsedRow? {
        let ns = s as NSString
        guard let m = rowRegex.firstMatch(in: s, range: NSRange(location: 0, length: ns.length)) else { return nil }
        let valueText = ns.substring(with: m.range(at: 2)).replacingOccurrences(of: " ", with: "")
        guard let value = NumberParsing.double(valueText) else { return nil }
        var ref = ""
        if m.range(at: 4).location != NSNotFound {
            ref = ns.substring(with: m.range(at: 4))
            guard ReferenceRange.parse(ref) != nil else { return nil }
        }
        return ParsedRow(name: ns.substring(with: m.range(at: 1)), valueText: valueText, value: value,
                         unit: ns.substring(with: m.range(at: 3)), referenceText: ref)
    }

    private static func matchValueFirst(_ s: String) -> (String, String, String)? {
        let ns = s as NSString
        guard let m = valueFirstRegex.firstMatch(in: s, range: NSRange(location: 0, length: ns.length)),
              m.range(at: 3).location != NSNotFound else { return nil }
        let ref = ns.substring(with: m.range(at: 3))
        guard ReferenceRange.parse(ref) != nil else { return nil }
        return (ns.substring(with: m.range(at: 1)).replacingOccurrences(of: " ", with: ""),
                ns.substring(with: m.range(at: 2)), ref)
    }

    private static func splitUnitContinuation(_ s: String) -> (String, String)? {
        let ns = s as NSString
        guard let m = unitContinuation.firstMatch(in: s, range: NSRange(location: 0, length: ns.length)) else { return nil }
        let tail = ns.substring(with: m.range(at: 1))
        let ref = ns.substring(with: m.range(at: 2))
        guard ReferenceRange.parse(ref) != nil, !tail.hasPrefix("<"), !tail.hasPrefix(">") else { return nil }
        return (tail, ref)
    }

    private static func isSectionTitle(_ s: String) -> Bool {
        s.count < 60 && !s.contains(where: \.isNumber) && !s.hasSuffix(":") && s.contains(where: \.isLetter)
    }

    private static func firstDate(in text: String, regex: NSRegularExpression) -> Date? {
        let ns = text as NSString
        guard let m = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) else { return nil }
        return makeDate(ns.substring(with: m.range(at: 1)), ns.substring(with: m.range(at: 2)), ns.substring(with: m.range(at: 3)))
    }

    static func makeDate(_ d: String, _ m: String, _ y: String) -> Date? {
        guard let day = Int(d), let month = Int(m), var year = Int(y),
              (1...31).contains(day), (1...12).contains(month) else { return nil }
        if year < 100 { year += 2000 }
        return Calendar(identifier: .gregorian).date(from: DateComponents(year: year, month: month, day: day))
    }
}
