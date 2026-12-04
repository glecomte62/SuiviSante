import SwiftData
import SwiftUI

/// Vérification des valeurs lues dans un PDF (ou saisie manuelle si `url` est nil) avant enregistrement.
struct LabEntrySheet: View {
    var url: URL?
    @Environment(MedicalFolder.self) private var folder
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    struct EditableRow: Identifiable {
        var id = UUID()
        var include = true
        var name = ""
        var valueText = ""
        var unit = ""
        var referenceText = ""
        var category = ""
        var previous: PreviousValue?
    }

    @State private var rows: [EditableRow] = []
    @State private var date = Date()
    @State private var laboratory = ""
    @State private var includeHistory = true
    @State private var loaded = false
    @State private var emptyParse = false
    @State private var errorMessage: String?

    private var hasHistory: Bool { rows.contains { $0.previous != nil } }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                ReliefIcon("drop.fill", color: .red, size: 40)
                VStack(alignment: .leading) {
                    Text(url == nil ? "Saisie d'un bilan" : "Import d'un compte-rendu").font(.title2.bold())
                    if let url { Text(url.lastPathComponent).foregroundStyle(.secondary) }
                }
            }
            if emptyParse {
                Label("Aucune valeur reconnue dans ce document : saisissez-les à la main.", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
            }
            HStack {
                DatePicker("Date du prélèvement", selection: $date, displayedComponents: .date)
                TextField("Laboratoire", text: $laboratory).frame(maxWidth: 280)
                Spacer()
                if hasHistory {
                    Toggle("Importer aussi l'historique (colonne Précédent)", isOn: $includeHistory)
                }
            }
            Table($rows) {
                TableColumn("") { $r in Toggle("", isOn: $r.include).labelsHidden() }.width(24)
                TableColumn("Analyse") { $r in TextField("Nom", text: $r.name) }.width(min: 160, ideal: 220)
                TableColumn("Résultat") { $r in
                    TextField("Valeur", text: $r.valueText)
                        .foregroundStyle(NumberParsing.double(r.valueText) == nil ? .red : .primary)
                }.width(80)
                TableColumn("Unité") { $r in TextField("", text: $r.unit) }.width(90)
                TableColumn("Référence") { $r in TextField("ex. 70 - 100", text: $r.referenceText) }.width(110)
                TableColumn("Précédent") { $r in
                    Text(r.previous.map { "\($0.valueText) (\(Fmt.day($0.date)))" } ?? "").foregroundStyle(.secondary)
                }.width(150)
                TableColumn("Catégorie") { $r in TextField("", text: $r.category) }.width(min: 120, ideal: 160)
            }
            .frame(minHeight: 360)
            HStack {
                Button { rows.append(EditableRow()) } label: { Label("Ajouter une ligne", systemImage: "plus") }
                Text("\(rows.filter(\.include).count) valeur(s) sélectionnée(s)").foregroundStyle(.secondary)
                Spacer()
                Button("Annuler", role: .cancel) { dismiss() }
                Button("Enregistrer", action: save).keyboardShortcut(.defaultAction).disabled(rows.filter(\.include).isEmpty)
            }
        }
        .padding(20)
        .frame(minWidth: 980, minHeight: 600)
        .onAppear(perform: load)
        .alert("Impossible d'enregistrer", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("OK") {}
        } message: { Text(errorMessage ?? "") }
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        guard let url else {
            rows = [EditableRow()]
            return
        }
        let parsed = LabReportParser.parse(folder.text(of: url))
        if let d = parsed.date { date = d }
        laboratory = parsed.laboratory ?? ""
        rows = parsed.rows.map {
            EditableRow(name: $0.name, valueText: $0.valueText, unit: $0.unit, referenceText: $0.referenceText,
                        category: $0.category ?? "", previous: $0.previous)
        }
        if rows.isEmpty {
            emptyParse = true
            rows = [EditableRow()]
        }
    }

    private func save() {
        var parsed: [ParsedRow] = []
        for r in rows where r.include {
            let name = r.name.trimmingCharacters(in: .whitespaces)
            guard !name.isEmpty else { continue }
            guard let value = NumberParsing.double(r.valueText) else {
                errorMessage = "La valeur « \(r.valueText) » de « \(name) » n'est pas un nombre."
                return
            }
            parsed.append(ParsedRow(name: name, valueText: r.valueText, value: value, unit: r.unit,
                                    referenceText: r.referenceText, category: r.category.isEmpty ? nil : r.category,
                                    previous: r.previous))
        }
        do {
            try LabImporter.importRows(parsed, date: date, laboratory: laboratory.isEmpty ? nil : laboratory,
                                       sourcePath: url.map { folder.relativePath(of: $0) },
                                       includeHistory: includeHistory, in: context)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
