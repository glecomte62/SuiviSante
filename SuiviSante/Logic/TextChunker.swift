import Foundation

/// Découpe un texte en morceaux pour la fenêtre du modèle : coupes aux paragraphes, puis aux lignes,
/// aux phrases, aux mots, et en dernier recours à longueur fixe ; les morceaux sont ensuite regroupés.
enum TextChunker {
    static let defaultMax = 4_500

    private static let separators = ["\n\n", "\n", ". ", " "]

    static func chunks(_ text: String, maxCharacters: Int = defaultMax) -> [String] {
        let max = Swift.max(1, maxCharacters)
        let normalized = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        let trimmed = normalized.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        return split(trimmed, level: 0, max: max)
    }

    private static func split(_ text: String, level: Int, max: Int) -> [String] {
        if text.count <= max { return [text] }
        guard level < separators.count else { return hardSlices(text, max: max) }
        let sep = separators[level]
        var parts = text.components(separatedBy: sep)
        if sep == ". " {   // on garde le point
            parts = parts.enumerated().map { $0.offset < parts.count - 1 ? $0.element + "." : $0.element }
        }
        parts = parts.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        if parts.count <= 1 { return split(text, level: level + 1, max: max) }
        let joiner = (sep == ". ") ? " " : sep
        var result: [String] = []
        var current = ""
        var currentLength = 0
        func flush() { if !current.isEmpty { result.append(current); current = ""; currentLength = 0 } }
        for p in parts {
            let n = p.count
            if n > max {
                flush()
                result.append(contentsOf: split(p, level: level + 1, max: max))
            } else if current.isEmpty {
                current = p; currentLength = n
            } else if currentLength + joiner.count + n > max {
                flush()
                current = p; currentLength = n
            } else {
                current += joiner + p; currentLength += joiner.count + n
            }
        }
        flush()
        return result
    }

    private static func hardSlices(_ text: String, max: Int) -> [String] {
        var out: [String] = []
        var rest = Substring(text)
        while !rest.isEmpty {
            out.append(String(rest.prefix(max)))
            rest = rest.dropFirst(max)
        }
        return out
    }
}
