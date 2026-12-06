import SwiftData
import SwiftUI

/// Saisie ou modification d'un événement, avec date partielle (année, mois, jour).
struct HealthEventEditor: View {
    var event: HealthEvent?
    @Environment(\.modelContext) private var context
    @State private var kind: HealthEventKind = .consultation
    @State private var title = ""
    @State private var summary = ""
    @State private var hasDate = true
    @State private var year = Calendar.current.component(.year, from: Date())
    @State private var month = 0      // 0 = inconnu
    @State private var day = 0        // 0 = inconnu
    @State private var practitioner: Practitioner?

    private var date: PartialDate? {
        guard hasDate else { return nil }
        let m = month == 0 ? nil : month
        return PartialDate(year: year, month: m, day: (m == nil || day == 0) ? nil : day)
    }

    var body: some View {
        EditorSheet(title: event == nil ? "Nouvel événement" : "Événement", symbol: kind.symbol,
                    color: .named(kind.colorName), canSave: !title.isEmpty && (!hasDate || date != nil),
                    onSave: save, onDelete: event.map { e in { context.delete(e); try? context.save() } }) {
            Picker("Type", selection: $kind) { ForEach(HealthEventKind.allCases) { Text($0.label).tag($0) } }
            TextField("Intitulé", text: $title)
            Toggle("Date connue", isOn: $hasDate)
            if hasDate {
                Stepper("Année : \(String(year))", value: $year, in: 1900...2100)
                Picker("Mois", selection: $month) {
                    Text("Inconnu").tag(0)
                    ForEach(1...12, id: \.self) { Text(PartialDate.monthNames[$0 - 1]).tag($0) }
                }
                if month != 0 {
                    Picker("Jour", selection: $day) {
                        Text("Inconnu").tag(0)
                        ForEach(1...31, id: \.self) { Text("\($0)").tag($0) }
                    }
                }
            }
            PractitionerPicker(selection: $practitioner)
            TextField("Résumé", text: $summary, axis: .vertical).lineLimit(3...8)
        }
        .onAppear {
            guard let e = event else { return }
            kind = e.kind; title = e.title; summary = e.summary; practitioner = e.practitioner
            hasDate = e.year != nil
            year = e.year ?? year; month = e.month ?? 0; day = e.day ?? 0
        }
    }

    private func save() {
        let e = event ?? { let n = HealthEvent(kind: kind, date: nil, title: title); context.insert(n); return n }()
        e.kind = kind
        e.title = title
        e.summary = summary
        e.partialDate = date
        e.practitioner = practitioner
        try? context.save()
    }
}
