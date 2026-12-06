import Foundation

/// Compréhension d'un morceau de texte par un modèle (l'IA d'Apple, ou un faux dans les tests).
protocol DocumentUnderstanding: Sendable {
    func extract(chunk: String, fileName: String, category: String) async throws -> ExtractedDocument
}

struct AnalysisOutput: Sendable {
    var document: ExtractedDocument
    var engine: AnalysisEngine
}

/// Règles fixes toujours, modèle en plus s'il est disponible ; l'analyse est « simplifiée » (moteur
/// `.rules`) si le modèle est absent ou a échoué sur au moins un morceau.
struct DocumentAnalyzer: Sendable {
    var model: (any DocumentUnderstanding)?

    static func live() -> DocumentAnalyzer {
        DocumentAnalyzer(model: AppleModelAnalyzer.isAvailable ? AppleModelAnalyzer() : nil)
    }

    func analyze(text: String, fileName: String, category: String) async -> AnalysisOutput {
        let rules = RuleBasedAnalyzer.analyze(text: text, fileName: fileName, category: category)
        guard let model else { return AnalysisOutput(document: rules, engine: .rules) }
        var parts: [ExtractedDocument] = []
        var failed = false
        for chunk in TextChunker.chunks(text) {
            do { parts.append(try await model.extract(chunk: chunk, fileName: fileName, category: category)) }
            catch { failed = true }
        }
        guard !parts.isEmpty else { return AnalysisOutput(document: rules, engine: .rules) }
        let combined = ExtractionMerger.combine(model: ExtractionMerger.mergeChunks(parts), rules: rules)
        return AnalysisOutput(document: combined, engine: failed ? .rules : .apple)
    }
}
