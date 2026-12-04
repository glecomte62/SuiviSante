import Foundation
import SwiftData

enum Seed {
    /// Types de mesures par défaut, créés si aucun n'existe.
    static func run(in context: ModelContext) {
        let count = (try? context.fetchCount(FetchDescriptor<MeasureType>())) ?? 0
        guard count == 0 else { return }
        let defaults: [(String, String, String, String, String?)] = [
            ("Poids", "kg", "scalemass.fill", "blue", "weight"),
            ("Tension systolique", "mmHg", "heart.text.square.fill", "red", "systolic"),
            ("Tension diastolique", "mmHg", "heart.text.square", "pink", "diastolic"),
            ("Fréquence cardiaque", "bpm", "waveform.path.ecg", "orange", nil),
        ]
        for (i, d) in defaults.enumerated() {
            let t = MeasureType(name: d.0, unit: d.1, symbol: d.2, colorName: d.3, sortOrder: i)
            t.healthKey = d.4
            context.insert(t)
        }
        try? context.save()
    }
}
