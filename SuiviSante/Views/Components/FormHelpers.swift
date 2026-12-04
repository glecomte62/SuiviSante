import SwiftData
import SwiftUI

/// Feuille d'édition standard : titre avec pastille, formulaire, boutons Annuler/Enregistrer (et Supprimer).
struct EditorSheet<Content: View>: View {
    var title: String
    var symbol: String
    var color: Color
    var canSave: Bool = true
    var onSave: () -> Void
    var onDelete: (() -> Void)?
    @ViewBuilder var content: Content
    @Environment(\.dismiss) private var dismiss
    @State private var confirmDelete = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                ReliefIcon(symbol, color: color, size: 36)
                Text(title).font(.title2.bold())
            }
            .padding([.horizontal, .top], 20)
            Form { content }.formStyle(.grouped)
            HStack {
                if let onDelete {
                    Button("Supprimer", role: .destructive) { confirmDelete = true }
                        .confirmationDialog("Supprimer définitivement ?", isPresented: $confirmDelete) {
                            Button("Supprimer", role: .destructive) { onDelete(); dismiss() }
                        }
                }
                Spacer()
                Button("Annuler", role: .cancel) { dismiss() }
                Button("Enregistrer") { onSave(); dismiss() }.keyboardShortcut(.defaultAction).disabled(!canSave)
            }
            .padding(20)
        }
        .frame(width: 520)
    }
}

struct PractitionerPicker: View {
    var label: String = "Praticien"
    @Binding var selection: Practitioner?
    @Query(sort: \Practitioner.name) private var practitioners: [Practitioner]

    var body: some View {
        Picker(label, selection: $selection) {
            Text("Aucun").tag(Practitioner?.none)
            ForEach(practitioners) { p in
                Text(p.specialty.isEmpty ? p.name : "\(p.name) — \(p.specialty)").tag(Optional(p))
            }
        }
    }
}

/// Date optionnelle : case à cocher + sélecteur.
struct OptionalDatePicker: View {
    var label: String
    @Binding var date: Date?

    var body: some View {
        HStack {
            Toggle(label, isOn: Binding(get: { date != nil }, set: { date = $0 ? (date ?? Date()) : nil }))
            if date != nil {
                DatePicker("", selection: Binding(get: { date ?? Date() }, set: { date = $0 }), displayedComponents: .date)
                    .labelsHidden()
            }
        }
    }
}
