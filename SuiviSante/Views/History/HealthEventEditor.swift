import SwiftData
import SwiftUI

/// Saisie ou modification d'un événement, avec date partielle (année, mois, jour).
struct HealthEventEditor: View {
    var event: HealthEvent?
    @Environment(\.modelContext) private var context
    @State private var kind: HealthEventKind
    @State private var title: String
    @State private var summary: String
    @State private var hasDate: Bool
    @State private var year: Int
    @State private var month: Int      // 0 = inconnu
    @State private var day: Int        // 0 = inconnu
    @State private var practitioner: Practitioner?

    init(event: HealthEvent?) {
        self.event = event
        _kind = State(initialValue: event?.kind ?? .consultation)
        _title = State(initialValue: event?.title ?? "")
        _summary = State(initialValue: event?.summary ?? "")
        _hasDate = State(initialValue: event == nil || event?.year != nil)
        _year = State(initialValue: event?.year ?? Calendar.current.component(.year, from: Date()))
        _month = State(initialValue: event?.month ?? 0)
        _day = State(initialValue: event?.day ?? 0)
        _practitioner = State(initialValue: event?.practitioner)
    }

    private var daysInMonth: Int {
        guard month != 0,
              let d = PartialDate.calendar.date(from: DateComponents(year: min(max(year, 1900), 2100), month: month, day: 1)),
              let r = PartialDate.calendar.range(of: .day, in: .month, for: d) else { return 31 }
        return r.count
    }

    /// Même règle que `PartialDateField` : le jour est ramené au dernier jour valide du mois.
    private func clampDay() {
        if month == 0 { day = 0; return }
        if day > 0, let d = PartialDateField.clamped(year: year, month: month, day: day)?.day { day = d }
    }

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
                HStack {
                    TextField("Année", value: $year, format: .number.grouping(.never))
                    Stepper("", value: $year, in: 1900...2100).labelsHidden()
                }
                Picker("Mois", selection: $month) {
                    Text("Inconnu").tag(0)
                    ForEach(1...12, id: \.self) { Text(PartialDate.monthNames[$0 - 1]).tag($0) }
                }
                if month != 0 {
                    Picker("Jour", selection: $day) {
                        Text("Inconnu").tag(0)
                        ForEach(1...daysInMonth, id: \.self) { Text("\($0)").tag($0) }
                    }
                }
            }
            PractitionerPicker(selection: $practitioner)
            TextField("Résumé", text: $summary, axis: .vertical).lineLimit(3...8)
        }
        .onChange(of: month) { clampDay() }
        .onChange(of: year) { clampDay() }
    }

    private func save() {
        let e = event ?? { let n = HealthEvent(kind: kind, date: nil, title: title); context.insert(n); return n }()
        e.applyEdit(kind: kind, title: title, date: date)
        e.summary = summary
        e.practitioner = practitioner
        try? context.save()
    }
}

extension HealthEvent {
    /// Modification par l'utilisateur. Changer le type, l'intitulé ou la date d'un événement détecté en fait
    /// un événement manuel : une réanalyse du document ne l'écrasera plus et le badge « détecté » disparaît.
    func applyEdit(kind newKind: HealthEventKind, title newTitle: String, date newDate: PartialDate?) {
        if isDetected, newKind != kind || newTitle != title || newDate != partialDate {
            origin = HealthEvent.manualOrigin
        }
        kind = newKind
        title = newTitle
        partialDate = newDate
    }
}
