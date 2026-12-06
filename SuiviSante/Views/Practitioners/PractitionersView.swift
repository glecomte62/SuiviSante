import SwiftData
import SwiftUI

struct PractitionersView: View {
    @Query(sort: \Practitioner.name) private var practitioners: [Practitioner]
    @State private var selection: Practitioner.ID?
    @State private var editing: Practitioner?
    @State private var creating = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                PageHeader(title: "Praticiens", subtitle: "\(practitioners.count) contact(s)", symbol: "person.2.fill", color: .indigo)
                Button { creating = true } label: { Label("Nouveau praticien", systemImage: "person.badge.plus") }
            }
            HSplitView {
                List(practitioners, selection: $selection) { p in
                    HStack {
                        ReliefIcon(CategoryStyle.forFolder(p.specialty).symbol == "folder.fill" ? "person.fill" : CategoryStyle.forFolder(p.specialty).symbol,
                                   color: .indigo, size: 28)
                        VStack(alignment: .leading) {
                            Text(p.name).font(.headline)
                            if !p.specialty.isEmpty { Text(p.specialty).font(.caption).foregroundStyle(.secondary) }
                        }
                    }
                    .tag(p.id)
                }
                .overlay { if practitioners.isEmpty { EmptyHint(text: "Aucun praticien", symbol: "person.2") } }
                .frame(minWidth: 240, idealWidth: 280)
                .onAppear { if selection == nil { selection = practitioners.first?.id } }
                Group {
                    if let selection, let p = practitioners.first(where: { $0.id == selection }) {
                        PractitionerDetail(practitioner: p) { editing = p }
                    } else {
                        EmptyHint(text: "Sélectionnez un praticien", symbol: "person.crop.rectangle")
                    }
                }
                .frame(minWidth: 420, maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .padding()
        .sheet(isPresented: $creating) { PractitionerEditor(practitioner: nil) }
        .sheet(item: $editing) { PractitionerEditor(practitioner: $0) }
    }
}

private struct PractitionerDetail: View {
    var practitioner: Practitioner
    var onEdit: () -> Void
    @Environment(MedicalFolder.self) private var folder
    @Query(sort: \Appointment.date, order: .reverse) private var appointments: [Appointment]
    @Query private var infos: [DocumentInfo]
    @Query private var events: [HealthEvent]

    var body: some View {
        let p = practitioner
        let pAppointments = appointments.filter { $0.practitioner == p }
        let pEvents = events.filter { $0.practitioner == p }.sorted { a, b in
            switch (a.partialDate, b.partialDate) {
            case let (x?, y?): x != y ? x > y : a.title > b.title
            case (_?, nil): true
            case (nil, _?): false
            case (nil, nil): a.title > b.title
            }
        }
        let docs = infos.filter { $0.practitioner == p }
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Card(title: p.name, symbol: "person.text.rectangle.fill", color: .indigo) {
                    if !p.specialty.isEmpty { Text(p.specialty).font(.title3) }
                    if !p.phone.isEmpty {
                        Link(destination: URL(string: "tel:\(p.phone.filter { $0.isNumber || $0 == "+" })") ?? URL(string: "tel:")!) {
                            Label(p.phone, systemImage: "phone.fill")
                        }
                    }
                    if !p.email.isEmpty, let url = URL(string: "mailto:\(p.email)") {
                        Link(destination: url) { Label(p.email, systemImage: "envelope.fill") }
                    }
                    if !p.address.isEmpty {
                        Button {
                            let q = p.address.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
                            if let url = URL(string: "maps://?q=\(q)") { NSWorkspace.shared.open(url) }
                        } label: { Label(p.address, systemImage: "map.fill") }
                        .buttonStyle(.link)
                    }
                    if !p.notes.isEmpty { Text(p.notes).foregroundStyle(.secondary) }
                    Button("Modifier…", action: onEdit)
                }
                Card(title: "Rendez-vous", symbol: "calendar", color: .purple) {
                    if pAppointments.isEmpty { Text("Aucun").foregroundStyle(.secondary) }
                    ForEach(pAppointments) { a in
                        HStack {
                            Text(Fmt.dayTime(a.date))
                            Text(a.reason).foregroundStyle(.secondary)
                        }
                    }
                }
                Card(title: "Événements", symbol: "clock.arrow.circlepath", color: .brown) {
                    if pEvents.isEmpty { Text("Aucun événement.").foregroundStyle(.secondary) }
                    ForEach(pEvents) { e in
                        Label("\(e.partialDate?.display ?? "Date à compléter") — \(e.title)", systemImage: e.kind.symbol)
                    }
                }
                Card(title: "Documents", symbol: "doc.fill", color: .blue) {
                    if docs.isEmpty { Text("Liez des documents à ce praticien depuis leur fiche.").foregroundStyle(.secondary) }
                    ForEach(docs) { d in
                        Button { NSWorkspace.shared.open(folder.url(forRelativePath: d.relativePath)) } label: {
                            Label(d.relativePath, systemImage: "doc.richtext")
                        }
                        .buttonStyle(.link)
                    }
                }
            }
            .padding(.leading, 8)
        }
    }
}

struct PractitionerEditor: View {
    var practitioner: Practitioner?
    @Environment(\.modelContext) private var context
    @State private var name = ""
    @State private var specialty = ""
    @State private var phone = ""
    @State private var email = ""
    @State private var address = ""
    @State private var notes = ""

    var body: some View {
        EditorSheet(title: practitioner == nil ? "Nouveau praticien" : "Praticien", symbol: "person.fill", color: .indigo,
                    canSave: !name.trimmingCharacters(in: .whitespaces).isEmpty, onSave: save,
                    onDelete: practitioner.map { p in { context.delete(p); try? context.save() } }) {
            TextField("Nom", text: $name, prompt: Text("ex. Dr Martin"))
            TextField("Spécialité", text: $specialty, prompt: Text("ex. Dentiste"))
            TextField("Téléphone", text: $phone)
            TextField("Email", text: $email)
            TextField("Adresse", text: $address, axis: .vertical).lineLimit(1...3)
            TextField("Notes", text: $notes, axis: .vertical).lineLimit(2...5)
        }
        .onAppear {
            guard let p = practitioner else { return }
            name = p.name; specialty = p.specialty; phone = p.phone; email = p.email; address = p.address; notes = p.notes
        }
    }

    private func save() {
        let p = practitioner ?? Practitioner(name: name)
        if practitioner == nil { context.insert(p) }
        p.name = name.trimmingCharacters(in: .whitespaces); p.specialty = specialty; p.phone = phone; p.email = email
        p.address = address; p.notes = notes
        try? context.save()
    }
}
