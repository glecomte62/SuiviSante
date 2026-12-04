import SwiftData
import SwiftUI

struct TreatmentsView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Treatment.start, order: .reverse) private var treatments: [Treatment]
    @State private var editing: Treatment?
    @State private var creating = false

    var body: some View {
        let ongoing = treatments.filter(\.isOngoing)
        let past = treatments.filter { !$0.isOngoing }
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                PageHeader(title: "Traitements", subtitle: "\(ongoing.count) en cours", symbol: "pills.fill", color: .teal)
                Button { creating = true } label: { Label("Nouveau traitement", systemImage: "plus.circle.fill") }
            }
            if treatments.isEmpty {
                EmptyHint(text: "Aucun traitement enregistré", symbol: "pills")
            } else {
                ScrollView {
                    VStack(spacing: 16) {
                        if !ongoing.isEmpty {
                            Card(title: "En cours", symbol: "checkmark.seal.fill", color: .teal) {
                                ForEach(ongoing) { row($0) }
                            }
                        }
                        if !past.isEmpty {
                            Card(title: "Terminés", symbol: "clock.fill", color: .gray) {
                                ForEach(past) { row($0) }
                            }
                        }
                    }
                }
            }
        }
        .padding()
        .sheet(isPresented: $creating) { TreatmentEditor(treatment: nil) }
        .sheet(item: $editing) { TreatmentEditor(treatment: $0) }
    }

    private func row(_ t: Treatment) -> some View {
        Button { editing = t } label: {
            HStack(spacing: 12) {
                ReliefIcon("pills.fill", color: t.isOngoing ? .teal : .gray, size: 30)
                VStack(alignment: .leading, spacing: 2) {
                    Text([t.name, t.dosage].filter { !$0.isEmpty }.joined(separator: " — ")).font(.headline)
                    Text([t.frequency, t.prescriber.map { "prescrit par \($0.name)" } ?? ""].filter { !$0.isEmpty }
                        .joined(separator: " · "))
                        .font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                VStack(alignment: .trailing) {
                    Text("depuis le \(Fmt.day(t.start))")
                    if let end = t.end { Text("jusqu'au \(Fmt.day(end))") }
                }
                .font(.caption).foregroundStyle(.secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.vertical, 4)
    }
}

struct TreatmentEditor: View {
    var treatment: Treatment?
    @Environment(\.modelContext) private var context
    @State private var name = ""
    @State private var dosage = ""
    @State private var frequency = ""
    @State private var start = Date()
    @State private var end: Date?
    @State private var prescriber: Practitioner?
    @State private var notes = ""

    var body: some View {
        EditorSheet(title: treatment == nil ? "Nouveau traitement" : "Traitement", symbol: "pills.fill", color: .teal,
                    canSave: !name.trimmingCharacters(in: .whitespaces).isEmpty, onSave: save,
                    onDelete: treatment.map { t in { context.delete(t); try? context.save() } }) {
            TextField("Médicament", text: $name)
            TextField("Dosage", text: $dosage, prompt: Text("ex. 20 mg"))
            TextField("Fréquence", text: $frequency, prompt: Text("ex. 1 le matin"))
            DatePicker("Début", selection: $start, displayedComponents: .date)
            OptionalDatePicker(label: "Fin", date: $end)
            PractitionerPicker(label: "Prescripteur", selection: $prescriber)
            TextField("Notes", text: $notes, axis: .vertical).lineLimit(2...5)
        }
        .onAppear {
            guard let t = treatment else { return }
            name = t.name; dosage = t.dosage; frequency = t.frequency; start = t.start; end = t.end
            prescriber = t.prescriber; notes = t.notes
        }
    }

    private func save() {
        let t = treatment ?? Treatment(name: name)
        if treatment == nil { context.insert(t) }
        t.name = name.trimmingCharacters(in: .whitespaces); t.dosage = dosage; t.frequency = frequency
        t.start = start; t.end = end; t.prescriber = prescriber; t.notes = notes
        try? context.save()
    }
}
