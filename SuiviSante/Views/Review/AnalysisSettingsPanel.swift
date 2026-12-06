import FoundationModels
import SwiftUI

struct AnalysisSettingsPanel: View {
    @State private var auto = AppSettings.autoAnalyzeNewDocuments

    private var modelStatus: (String, Color) {
        switch SystemLanguageModel.default.availability {
        case .available: ("Disponible — analyse complète, sur ce Mac", .green)
        case .unavailable(.appleIntelligenceNotEnabled): ("Apple Intelligence est désactivée (Réglages Système)", .orange)
        case .unavailable(.modelNotReady): ("Modèle en cours de téléchargement", .orange)
        case .unavailable: ("Indisponible sur ce Mac — analyse simplifiée", .red)
        }
    }

    var body: some View {
        Form {
            Toggle("Analyser automatiquement les nouveaux documents", isOn: $auto)
                .onChange(of: auto) { AppSettings.autoAnalyzeNewDocuments = auto }
            LabeledContent("IA d'Apple") {
                Label(modelStatus.0, systemImage: "circle.fill").foregroundStyle(modelStatus.1)
            }
            Text("Le texte des documents ne quitte jamais ce Mac : lecture (OCR) et analyse se font en local.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .formStyle(.grouped)
        .frame(width: 520)
        .padding()
    }
}
