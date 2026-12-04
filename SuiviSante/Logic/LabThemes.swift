import Foundation

/// Regroupement thématique de marqueurs (cholestérol, thyroïde…).
struct LabTheme: Identifiable, Equatable {
    var id: String
    var title: String
    var symbol: String
    var colorName: String
    /// Préfixes de mots (clé normalisée) ou expressions de plusieurs mots.
    var patterns: [String]
    var excludes: [String] = []
    /// Toutes les valeurs ont la même unité : un graphique combiné a du sens.
    var combinedChart = false

    static let all: [LabTheme] = [
        LabTheme(id: "lipides", title: "Cholestérol", symbol: "heart.fill", colorName: "red",
                 patterns: ["cholesterol", "hdl", "ldl", "triglycerid"], combinedChart: true),
        LabTheme(id: "glycemie", title: "Glycémie", symbol: "cube.fill", colorName: "orange",
                 patterns: ["glycemie", "hba1c", "glyquee", "glyque"]),
        LabTheme(id: "inflammation", title: "Inflammation", symbol: "flame.fill", colorName: "pink",
                 patterns: ["crp", "vitesse de sedimentation", "fibrinogene"]),
        LabTheme(id: "fer", title: "Fer & anémie", symbol: "drop.triangle.fill", colorName: "brown",
                 patterns: ["fer", "ferritine", "transferrine", "saturation", "hemoglobine", "b12", "folate", "folique"],
                 excludes: ["glyque"]),
        LabTheme(id: "thyroide", title: "Thyroïde", symbol: "bolt.heart.fill", colorName: "purple",
                 patterns: ["tsh", "t4", "t3", "thyro"]),
        LabTheme(id: "reins", title: "Reins", symbol: "drop.halffull", colorName: "teal",
                 patterns: ["creatinine", "debit", "dfg", "uree", "acide urique", "sodium", "potassium", "chlore"]),
        LabTheme(id: "foie", title: "Foie", symbol: "leaf.fill", colorName: "green",
                 patterns: ["got", "gpt", "asat", "alat", "gamma", "phosphatase", "bilirubine"]),
        LabTheme(id: "numeration", title: "Numération sanguine", symbol: "circle.grid.3x3.fill", colorName: "red",
                 patterns: ["globules", "plaquettes", "hematocrite", "hemoglobine", "volume", "moyenne corpus", "conc corpus",
                            "indice distribution", "neutrophile", "lymphocyte", "monocyte", "eosinophile", "basophile", "leucocyte"],
                 excludes: ["glyque"]),
        LabTheme(id: "vitamines", title: "Vitamines", symbol: "sun.max.fill", colorName: "yellow", patterns: ["vitamine"]),
    ]

    func contains(markerKey key: String) -> Bool {
        let words = key.split(separator: " ")
        func hit(_ p: String) -> Bool { p.contains(" ") ? key.contains(p) : words.contains { $0.hasPrefix(p) } }
        return patterns.contains(where: hit) && !excludes.contains(where: hit)
    }

    static func themes(forMarkerKey key: String) -> [LabTheme] { all.filter { $0.contains(markerKey: key) } }
}

enum TrendDirection: Equatable { case improving, worsening, stable, changed }

enum TrendEvaluator {
    static func direction(first: Double, last: Double, range: ReferenceRange?) -> TrendDirection {
        if abs(last - first) < max(abs(first), 1e-9) * 0.02 { return .stable }
        guard let range, range.low != nil || range.high != nil else { return .changed }
        switch (range.low, range.high) {
        case (nil, _?): return last < first ? .improving : .worsening
        case (_?, nil): return last > first ? .improving : .worsening
        case let (low?, high?):
            func outside(_ v: Double) -> Double { v < low ? low - v : (v > high ? v - high : 0) }
            let (a, b) = (outside(first), outside(last))
            if a == b { return .stable }   // dans les normes aux deux dates (ou même écart)
            return b < a ? .improving : .worsening
        default: return .changed
        }
    }
}
