import Foundation

enum LabStatus: Equatable { case normal, low, high, unknown }

/// Valeurs de référence d'un résultat : « a - b », « a-b », « < b », « <= b », « > a », « >= a ».
struct ReferenceRange: Equatable {
    var low: Double?
    var high: Double?

    private static let number = #"(\d+(?:[.,]\d+)?)"#
    private static let interval = try! NSRegularExpression(pattern: "^\(number)\\s*-\\s*\(number)$")
    private static let bound = try! NSRegularExpression(pattern: "^([<>≤≥]=?)\\s*\(number)$")

    static func parse(_ text: String) -> ReferenceRange? {
        let s = text.trimmingCharacters(in: .whitespaces)
        let ns = s as NSString
        let full = NSRange(location: 0, length: ns.length)
        if let m = interval.firstMatch(in: s, range: full),
           let a = NumberParsing.double(ns.substring(with: m.range(at: 1))),
           let b = NumberParsing.double(ns.substring(with: m.range(at: 2))) {
            return ReferenceRange(low: a, high: b)
        }
        if let m = bound.firstMatch(in: s, range: full),
           let v = NumberParsing.double(ns.substring(with: m.range(at: 2))) {
            let op = ns.substring(with: m.range(at: 1))
            return op.hasPrefix("<") || op.hasPrefix("≤") ? ReferenceRange(low: nil, high: v) : ReferenceRange(low: v, high: nil)
        }
        return nil
    }

    func status(of value: Double) -> LabStatus {
        if let low, value < low { return .low }
        if let high, value > high { return .high }
        return .normal
    }
}
