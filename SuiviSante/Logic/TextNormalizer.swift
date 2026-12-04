import Foundation

/// Clé de comparaison : minuscules, sans accents, ponctuation remplacée par des espaces compressés.
enum TextNormalizer {
    static func key(_ s: String) -> String {
        let folded = s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "fr_FR"))
            .lowercased()
        let mapped = folded.unicodeScalars.map { CharacterSet.alphanumerics.contains($0) ? Character($0) : " " }
        return String(mapped).split(separator: " ").joined(separator: " ")
    }
}

enum NumberParsing {
    /// « <1,2 » → 1.2 ; « 4.8 » → 4.8 ; texte non numérique → nil.
    static func double(_ s: String) -> Double? {
        var t = s.trimmingCharacters(in: .whitespaces)
        while let f = t.first, "<>=≤≥ ".contains(f) { t.removeFirst() }
        return Double(t.replacingOccurrences(of: ",", with: "."))
    }
}
