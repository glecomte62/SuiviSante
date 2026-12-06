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

    private func practitionerField(_ label: String, _ d: PractitionerDraft, _ kp: WritableKeyPath<PractitionerDraft, String>) -> some View {
        Group {
            if d.isNew || !d[keyPath: kp].isEmpty {
                TextField(label, text: Binding(get: { d[keyPath: kp] }, set: {
                    var n = d; n[keyPath: kp] = $0; proposal.item = .practitioner(n)
                }))
            }
        }
    }

    @ViewBuilder private var fields: some View {
        switch proposal.item {
        case .event(var d):
            HStack {
                Picker("", selection: Binding(get: { d.kind }, set: { d.kind = $0; proposal.item = .event(d) })) {
                    ForEach(HealthEventKind.allCases) { Text($0.label).tag($0) }
                }.labelsHidden().fixedSize()
                TextField("Intitulé", text: Binding(get: { d.title }, set: { d.title = $0; proposal.item = .event(d) }))
            }
            PartialDateField(date: Binding(get: { d.date }, set: { d.date = $0; proposal.item = .event(d) }))
            if !d.summary.isEmpty {
                TextField("Résumé", text: Binding(get: { d.summary }, set: { d.summary = $0; proposal.item = .event(d) }),
                          axis: .vertical).lineLimit(2...5)
            }
            if let ref = d.practitionerRef, let name = practitionerChoices[ref] { Text("Praticien : \(name)").font(.caption) }
        case .practitioner(let d):
            HStack {
                Text(d.isNew ? "Nouveau praticien" : "Existant : \(d.existingName ?? d.name) — compléter la fiche").font(.caption.bold())
                Spacer()
                PractitionerRelinkMenu(draft: Binding(get: { d }, set: { proposal.item = .practitioner($0) }))
            }
            if d.isNew {
                TextField("Nom", text: Binding(get: { d.name }, set: { var n = d; n.name = $0; proposal.item = .practitioner(n) }))
            }
            practitionerField("Spécialité", d, \.specialty)
            practitionerField("Adresse", d, \.address)
            practitionerField("Téléphone", d, \.phone)
            practitionerField("E-mail", d, \.email)
        case .treatment(var d):
            TextField("Médicament", text: Binding(get: { d.name }, set: { d.name = $0; proposal.item = .treatment(d) }))
            HStack {
                TextField("Dosage", text: Binding(get: { d.dosage }, set: { d.dosage = $0; proposal.item = .treatment(d) }))
                TextField("Posologie", text: Binding(get: { d.frequency }, set: { d.frequency = $0; proposal.item = .treatment(d) }))
            }
            DatePicker("Début", selection: Binding(get: { d.start }, set: { d.start = $0; proposal.item = .treatment(d) }),
                       displayedComponents: .date)
        case .reminder(var d):
            TextField("Rappel", text: Binding(get: { d.title }, set: { d.title = $0; proposal.item = .reminder(d) }))
            DatePicker("Échéance", selection: Binding(get: { d.due }, set: { d.due = $0; proposal.item = .reminder(d) }),
                       displayedComponents: .date)
        case .appointment(var d):
            TextField("Rendez-vous", text: Binding(get: { d.reason }, set: { d.reason = $0; proposal.item = .appointment(d) }))
            DatePicker("Date", selection: Binding(get: { d.date }, set: { d.date = $0; proposal.item = .appointment(d) }))
        }
    }
}

/// Menu « Rattacher à… » : lie la proposition à un praticien existant.
struct PractitionerRelinkMenu: View {
    @Binding var draft: PractitionerDraft
    @Query(sort: \Practitioner.name) private var practitioners: [Practitioner]

    var body: some View {
        Menu("Rattacher à…") {
            ForEach(practitioners) { p in
                Button(p.name) {
                    draft.existingID = p.persistentModelID
                    draft.existingName = p.name
                    draft.name = p.name
                    if !p.specialty.isEmpty { draft.specialty = "" }
                    if !p.address.isEmpty { draft.address = "" }
                    if !p.phone.isEmpty { draft.phone = "" }
                    if !p.email.isEmpty { draft.email = "" }
                }
            }
        }.fixedSize()
    }
}

/// Date partielle éditable : année + mois et jour facultatifs.
struct PartialDateField: View {
    @Binding var date: PartialDate?

    var body: some View {
        HStack {
            Toggle("Date", isOn: Binding(get: { date != nil },
                                         set: { date = $0 ? PartialDate(year: Calendar.current.component(.year, from: Date())) : nil }))
            if let d = date {
                TextField("Année", value: Binding(get: { d.year }, set: { date = PartialDate(year: $0, month: d.month, day: d.day) ?? d }),
                          format: .number.grouping(.never)).frame(width: 60)
                Picker("", selection: Binding(get: { d.month ?? 0 },
                                              set: { date = PartialDate(year: d.year, month: $0 == 0 ? nil : $0, day: $0 == 0 ? nil : d.day) ?? d })) {
                    Text("—").tag(0)
                    ForEach(1...12, id: \.self) { Text(PartialDate.monthNames[$0 - 1]).tag($0) }
                }.labelsHidden().fixedSize()
                if d.month != nil {
                    Picker("", selection: Binding(get: { d.day ?? 0 },
                                                  set: { date = PartialDate(year: d.year, month: d.month, day: $0 == 0 ? nil : $0) ?? d })) {
                        Text("—").tag(0)
                        ForEach(1...31, id: \.self) { Text("\($0)").tag($0) }
                    }.labelsHidden().fixedSize()
                }
            }
        }
    }
}
