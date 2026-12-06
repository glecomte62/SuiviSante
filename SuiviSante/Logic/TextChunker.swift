import Foundation

/// Découpe un texte en morceaux (par paragraphes, puis coupe dure) pour la fenêtre du modèle.
enum TextChunker {
    static let defaultMax = 6_000

    static func chunks(_ text: String, maxCharacters: Int = defaultMax) -> [String] {
        let paragraphs = text.components(separatedBy: "\n\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        var result: [String] = []
        var current = ""
        func flush() { if !current.isEmpty { result.append(current); current = "" } }
        for p in paragraphs {
            if p.count > maxCharacters {
                flush()
                var rest = Substring(p)
                while !rest.isEmpty {
                    result.append(String(rest.prefix(maxCharacters)))
                    rest = rest.dropFirst(maxCharacters)
                }
            } else if current.count + p.count + 2 > maxCharacters {
                flush()
                current = p
            } else {
                current = current.isEmpty ? p : current + "\n\n" + p
            }
        }
        flush()
        return result
    }
}
