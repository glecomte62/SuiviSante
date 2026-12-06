import Foundation
import FoundationModels
import os

/// Compréhension d'un morceau de texte par un modèle (l'IA d'Apple, ou un faux dans les tests).
protocol DocumentUnderstanding: Sendable {
    func extract(chunk: String, fileName: String, category: String) async throws -> ExtractedDocument
}

struct AnalysisOutput: Sendable {
    var document: ExtractedDocument
    var engine: AnalysisEngine
    /// Nombre de morceaux que le modèle n'a pas pu traiter (0 si tout s'est bien passé).
    var failedChunks: Int = 0
}

/// Règles fixes toujours, modèle en plus s'il est disponible ; l'analyse est « simplifiée » (moteur
/// `.rules`) si le modèle est absent ou a échoué sur au moins un morceau.
struct DocumentAnalyzer: Sendable {
    var model: (any DocumentUnderstanding)?

    static func live() -> DocumentAnalyzer {
        DocumentAnalyzer(model: AppleModelAnalyzer.isAvailable ? AppleModelAnalyzer() : nil)
    }

    private static let log = Logger(subsystem: "fr.glecomte.SuiviSante", category: "analyse")

    /// Ne lève que `CancellationError`.
    func analyze(text: String, fileName: String, category: String) async throws -> AnalysisOutput {
        let rules = RuleBasedAnalyzer.analyze(text: text, fileName: fileName, category: category)
        guard let model else { return AnalysisOutput(document: rules, engine: .rules) }
        var parts: [ExtractedDocument] = []
        var failedChunks = 0
        let chunks = TextChunker.chunks(text)
        for (index, chunk) in chunks.enumerated() {
            try Task.checkCancellation()
            do { parts.append(try await model.extract(chunk: chunk, fileName: fileName, category: category)) }
            catch is CancellationError { throw CancellationError() }
            catch {
                failedChunks += 1
                // Jamais de texte, de nom de fichier ni de description d'erreur dans le journal.
                Self.log.error("Morceau \(index + 1, privacy: .public)/\(chunks.count, privacy: .public) en échec : \(Self.describe(error), privacy: .public)")
            }
        }
        try Task.checkCancellation()
        guard !parts.isEmpty else { return AnalysisOutput(document: rules, engine: .rules, failedChunks: failedChunks) }
        let combined = ExtractionMerger.combine(model: ExtractionMerger.mergeChunks(parts), rules: rules)
        return AnalysisOutput(document: combined, engine: failedChunks > 0 ? .rules : .apple, failedChunks: failedChunks)
    }

    static func describe(_ error: Error) -> String {
        var name = String(describing: type(of: error))
        if let g = error as? LanguageModelSession.GenerationError {
            // Nom du cas uniquement (sans les valeurs associées, qui peuvent contenir du texte).
            let c = String(describing: g).prefix { $0 != "(" }
            name += "." + c
        }
        return name
    }
}
