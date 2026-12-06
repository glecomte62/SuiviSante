import Foundation

/// Apparence d'une catégorie de documents (sous-dossier du dossier médical).
struct CategoryStyle: Equatable, Codable {
    var symbol: String
    var colorName: String

    static let fallback = CategoryStyle(symbol: "folder.fill", colorName: "gray")
    static let labKeywords = ["sang", "analyse", "biolog", "labo"]

    /// Règles par mots-clés (dans le nom normalisé du dossier), dans l'ordre de priorité.
    static let rules: [(keywords: [String], style: CategoryStyle)] = [
        (labKeywords, CategoryStyle(symbol: "drop.fill", colorName: "red")),
        (["gastro", "enterolog", "digesti", "hepato"], CategoryStyle(symbol: "fork.knife", colorName: "orange")),
        (["dent", "orthodont"], CategoryStyle(symbol: "mouth.fill", colorName: "cyan")),
        (["orl", "oreille", "audio"], CategoryStyle(symbol: "ear.fill", colorName: "orange")),
        (["vaccin"], CategoryStyle(symbol: "syringe.fill", colorName: "green")),
        (["pharma", "medoc", "medicament", "ordonnance"], CategoryStyle(symbol: "pills.fill", colorName: "teal")),
        (["psych"], CategoryStyle(symbol: "brain.head.profile", colorName: "purple")),
        (["autisme", "tsa", "neuro"], CategoryStyle(symbol: "puzzlepiece.fill", colorName: "mint")),
        (["generaliste", "medecin", "traitant"], CategoryStyle(symbol: "stethoscope", colorName: "blue")),
        (["lunette", "ophtalm", "optic", "yeux", "vue"], CategoryStyle(symbol: "eyeglasses", colorName: "indigo")),
        (["ortho", "kine", "osteo", "genou", "dos"], CategoryStyle(symbol: "figure.walk", colorName: "brown")),
        (["urgence", "hopital", "clinique"], CategoryStyle(symbol: "cross.case.fill", colorName: "pink")),
        (["dermato", "peau"], CategoryStyle(symbol: "hand.raised.fill", colorName: "yellow")),
        (["cardio", "coeur"], CategoryStyle(symbol: "heart.fill", colorName: "red")),
        (["examen", "radio", "scanner", "irm", "imagerie", "echo"], CategoryStyle(symbol: "waveform.path.ecg", colorName: "teal")),
        (["mutuelle", "facture", "assurance"], CategoryStyle(symbol: "eurosign.circle.fill", colorName: "green")),
    ]

    static func forFolder(_ name: String) -> CategoryStyle {
        let key = TextNormalizer.key(name)
        let words = key.split(separator: " ").map(String.init)
        for rule in rules where rule.keywords.contains(where: { kw in
            kw.count <= 3 ? words.contains(kw) : key.contains(kw)
        }) {
            return rule.style
        }
        return fallback
    }

    static func isLabFolder(_ name: String) -> Bool {
        let key = TextNormalizer.key(name)
        return labKeywords.contains { key.contains($0) }
    }
}
