import Foundation
import SwiftData

enum Seed {
    /// Types de mesures par défaut, créés si aucun n'existe.
    static func run(in context: ModelContext) {
        let count = (try? context.fetchCount(FetchDescriptor<MeasureType>())) ?? 0
        guard count == 0 else { return }
        let defaults: [(String, String, String, String)] = [
            ("Poids", "kg", "scalemass.fill", "blue"),
            ("Tension systolique", "mmHg", "heart.text.square.fill", "red"),
            ("Tension diastolique", "mmHg", "heart.text.square", "pink"),
            ("Fréquence cardiaque", "bpm", "waveform.path.ecg", "orange"),
        ]
        for (i, d) in defaults.enumerated() {
            context.insert(MeasureType(name: d.0, unit: d.1, symbol: d.2, colorName: d.3, sortOrder: i))
        }
        try? context.save()
    }
}
