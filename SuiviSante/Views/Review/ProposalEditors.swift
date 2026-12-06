import SwiftData
import SwiftUI

/// Ligne éditable d'une proposition (case à cocher + champs).
struct ProposalRow: View {
    @Binding var proposal: Proposal
    var practitionerChoices: [PractitionerRef: String]

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Toggle("", isOn: $proposal.selected).labelsHidden().toggleStyle(.checkbox)
            VStack(alignment: .leading, spacing: 6) { fields }
                .disabled(!proposal.selected)
                .opacity(proposal.selected ? 1 : 0.5)
        }
        .padding(.vertical, 4)
    }

    // Chaque liaison relit l'état courant de la proposition (jamais une copie capturée).
    private func eventB<V>(_ kp: WritableKeyPath<EventDraft, V>, _ fb: V) -> Binding<V> {
        Binding(get: { if case .event(let x) = proposal.item { x[keyPath: kp] } else { fb } },
                set: { v in if case .event(var x) = proposal.item { x[keyPath: kp] = v; proposal.item = .event(x) } })
    }
    private func practitionerB<V>(_ kp: WritableKeyPath<PractitionerDraft, V>, _ fb: V) -> Binding<V> {
        Binding(get: { if case .practitioner(let x) = proposal.item { x[keyPath: kp] } else { fb } },
                set: { v in if case .practitioner(var x) = proposal.item { x[keyPath: kp] = v; proposal.item = .practitioner(x) } })
    }
    private func treatmentB<V>(_ kp: WritableKeyPath<TreatmentDraft, V>, _ fb: V) -> Binding<V> {
        Binding(get: { if case .treatment(let x) = proposal.item { x[keyPath: kp] } else { fb } },
                set: { v in if case .treatment(var x) = proposal.item { x[keyPath: kp] = v; proposal.item = .treatment(x) } })
    }
    private func reminderB<V>(_ kp: WritableKeyPath<ReminderDraft, V>, _ fb: V) -> Binding<V> {
        Binding(get: { if case .reminder(let x) = proposal.item { x[keyPath: kp] } else { fb } },
                set: { v in if case .reminder(var x) = proposal.item { x[keyPath: kp] = v; proposal.item = .reminder(x) } })
    }
    private func appointmentB<V>(_ kp: WritableKeyPath<AppointmentDraft, V>, _ fb: V) -> Binding<V> {
        Binding(get: { if case .appointment(let x) = proposal.item { x[keyPath: kp] } else { fb } },
                set: { v in if case .appointment(var x) = proposal.item { x[keyPath: kp] = v; proposal.item = .appointment(x) } })
    }

    private func practitionerField(_ label: String, _ d: PractitionerDraft, _ kp: WritableKeyPath<PractitionerDraft, String>) -> some View {
        Group {
            if d.isNew || !d[keyPath: kp].isEmpty { TextField(label, text: practitionerB(kp, "")) }
        }
    }

    @ViewBuilder private var fields: some View {
        switch proposal.item {
        case .event(let d):
            HStack {
                Picker("", selection: eventB(\.kind, d.kind)) {
                    ForEach(HealthEventKind.allCases) { Text($0.label).tag($0) }
                }.labelsHidden().fixedSize()
                TextField("Intitulé", text: eventB(\.title, ""))
            }
            if d.replacesEventID != nil {
                Text("Corrige l'événement existant (date : \(d.previousDate?.display ?? "à compléter"))")
                    .font(.caption).foregroundStyle(.orange)
            }
            PartialDateField(date: eventB(\.date, nil))
            if !d.summary.isEmpty {
                TextField("Résumé", text: eventB(\.summary, ""), axis: .vertical).lineLimit(2...5)
            }
            if let ref = d.practitionerRef, let name = practitionerChoices[ref] { Text("Praticien : \(name)").font(.caption) }
        case .practitioner(let d):
            HStack {
                Text(d.isNew ? "Nouveau praticien" : "Existant : \(d.existingName ?? d.name) — compléter la fiche").font(.caption.bold())
                Spacer()
                PractitionerRelinkMenu(draft: Binding(
                    get: { if case .practitioner(let x) = proposal.item { x } else { d } },
                    set: { proposal.item = .practitioner($0) }))
            }
            if d.isNew { TextField("Nom", text: practitionerB(\.name, "")) }
            practitionerField("Spécialité", d, \.specialty)
            practitionerField("Adresse", d, \.address)
            practitionerField("Téléphone", d, \.phone)
            practitionerField("E-mail", d, \.email)
        case .treatment(let d):
            TextField("Médicament", text: treatmentB(\.name, ""))
            HStack {
                TextField("Dosage", text: treatmentB(\.dosage, ""))
                TextField("Posologie", text: treatmentB(\.frequency, ""))
            }
            DatePicker("Début", selection: treatmentB(\.start, d.start), displayedComponents: .date)
        case .reminder(let d):
            TextField("Rappel", text: reminderB(\.title, ""))
            DatePicker("Échéance", selection: reminderB(\.due, d.due), displayedComponents: .date)
        case .appointment(let d):
            TextField("Rendez-vous", text: appointmentB(\.reason, ""))
            DatePicker("Date", selection: appointmentB(\.date, d.date))
        }
    }
}

/// Menu « Rattacher à… » : lie la proposition à un praticien existant.
struct PractitionerRelinkMenu: View {
    @Binding var draft: PractitionerDraft
    @Query(sort: \Practitioner.name) private var practitioners: [Practitioner]

    /// Rattache le brouillon à une fiche existante ; vide les champs déjà renseignés sur cette fiche.
    static func relinked(_ draft: PractitionerDraft, to p: Practitioner) -> PractitionerDraft {
        var d = draft
        d.existingID = p.persistentModelID
        d.existingName = p.name
        d.name = p.name
        if !p.specialty.isEmpty { d.specialty = "" }
        if !p.address.isEmpty { d.address = "" }
        if !p.phone.isEmpty { d.phone = "" }
        if !p.email.isEmpty { d.email = "" }
        return d
    }

    var body: some View {
        Menu("Rattacher à…") {
            ForEach(practitioners) { p in
                Button(p.name) { draft = Self.relinked(draft, to: p) }
            }
        }.fixedSize()
    }
}

/// Date partielle éditable : année + mois et jour facultatifs.
struct PartialDateField: View {
    @Binding var date: PartialDate?

    /// Construit la date en ramenant le jour au dernier jour valide du mois.
    static func clamped(year: Int, month: Int?, day: Int?) -> PartialDate? {
        guard let month else { return PartialDate(year: year) }
        guard let day else { return PartialDate(year: year, month: month) }
        var last = day
        while last > 1, PartialDate(year: year, month: month, day: last) == nil, PartialDate(year: year, month: month) != nil { last -= 1 }
        return PartialDate(year: year, month: month, day: last)
    }

    var body: some View {
        HStack {
            Toggle("Date", isOn: Binding(get: { date != nil },
                                         set: { date = $0 ? PartialDate(year: Calendar.current.component(.year, from: Date())) : nil }))
            if let d = date {
                TextField("Année", value: Binding(get: { d.year }, set: { date = Self.clamped(year: $0, month: d.month, day: d.day) ?? d }),
                          format: .number.grouping(.never)).frame(width: 60)
                Picker("", selection: Binding(get: { d.month ?? 0 },
                                              set: { date = Self.clamped(year: d.year, month: $0 == 0 ? nil : $0, day: d.day) ?? d })) {
                    Text("—").tag(0)
                    ForEach(1...12, id: \.self) { Text(PartialDate.monthNames[$0 - 1]).tag($0) }
                }.labelsHidden().fixedSize()
                if d.month != nil {
                    Picker("", selection: Binding(get: { d.day ?? 0 },
                                                  set: { date = Self.clamped(year: d.year, month: d.month, day: $0 == 0 ? nil : $0) ?? d })) {
                        Text("—").tag(0)
                        ForEach(1...31, id: \.self) { Text("\($0)").tag($0) }
                    }.labelsHidden().fixedSize()
                }
            }
        }
    }
}
