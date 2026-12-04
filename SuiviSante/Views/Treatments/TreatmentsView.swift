import SwiftData
import SwiftUI

struct TreatmentsView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Treatment.start, order: .reverse) private var treatments: [Treatment]
    @State private var editing: Treatment?
    @State private var creating = false
    @State private var showCatalog = false
    @State private var store = MedicineCatalogStore.shared

    var body: some View {
        let ongoing = treatments.filter(\.isOngoing)
        let past = treatments.filter { !$0.isOngoing }
        let overlaps = SubstanceOverlap.shared(ongoing.map { (id: $0.persistentModelID, substances: $0.substanceList) })
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                PageHeader(title: "Traitements", subtitle: "\(ongoing.count) en cours", symbol: "pills.fill", color: .teal)
                Button { showCatalog = true } label: { Label("Liste des médicaments", systemImage: "cross.vial") }
                Button { creating = true } label: { Label("Nouveau traitement", systemImage: "plus.circle.fill") }
            }
            if treatments.isEmpty {
                EmptyHint(text: "Aucun traitement enregistré", symbol: "pills")
            } else {
                ScrollView {
                    VStack(spacing: 16) {
                        if !ongoing.isEmpty {
                            Card(title: "En cours", symbol: "checkmark.seal.fill", color: .teal) {
                                ForEach(ongoing) { t in
                                    row(t, overlap: overlaps[t.persistentModelID].map { shared in
                                        (shared, ongoing.filter { o in
                                            o.id != t.id && o.substanceList.contains { s in
                                                shared.contains { TextNormalizer.key($0) == TextNormalizer.key(s) }
                                            }
                                        }.map(\.name))
                                    })
                                }
                            }
                        }
                        if !past.isEmpty {
                            Card(title: "Terminés", symbol: "clock.fill", color: .gray) {
                                ForEach(past) { row($0, overlap: nil) }
                            }
                        }
                    }
                }
            }
        }
        .padding()
        .sheet(isPresented: $creating) { TreatmentEditor(treatment: nil) }
        .sheet(item: $editing) { TreatmentEditor(treatment: $0) }
        .sheet(isPresented: $showCatalog) {
            VStack(spacing: 0) {
                MedicineCatalogPanel()
                HStack { Spacer(); Button("Fermer") { showCatalog = false }.keyboardShortcut(.defaultAction) }
                    .padding([.horizontal, .bottom], 20)
            }
        }
        .onAppear { store.loadIfNeeded(); linkExisting() }
        .onChange(of: store.catalog == nil) { linkExisting() }
    }

    /// Relie à la liste officielle les traitements saisis librement dont le nom correspond exactement.
    private func linkExisting() {
        guard let catalog = store.catalog else { return }
        var changed = false
        for t in treatments where t.medicineCode == nil {
            guard let e = catalog.exactMatch(name: t.name) else { continue }
            t.medicineCode = e.code
            t.activeSubstances = e.substances.map(\.name).joined(separator: ", ")
            changed = true
        }
        if changed { try? context.save() }
    }

    private func row(_ t: Treatment, overlap: (shared: [String], others: [String])?) -> some View {
        let entry = store.catalog?.entry(code: t.medicineCode)
        return Button { editing = t } label: {
            HStack(spacing: 12) {
                ReliefIcon("pills.fill", color: t.isOngoing ? .teal : .gray, size: 30)
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text([t.name, t.dosage].filter { !$0.isEmpty }.joined(separator: " — ")).font(.headline)
                        if t.isOngoing, let entry { MedicineStatusBadge(status: entry.status) }
                    }
                    Text([t.activeSubstances, t.frequency, t.prescriber.map { "prescrit par \($0.name)" } ?? ""]
                        .filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.callout).foregroundStyle(.secondary)
                    if let overlap, !overlap.others.isEmpty {
                        SubstanceOverlapWarning(substances: overlap.shared, others: overlap.others)
                    }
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
    @Query private var allTreatments: [Treatment]
    @State private var store = MedicineCatalogStore.shared
    @State private var name = ""
    @State private var dosage = ""
    @State private var frequency = ""
    @State private var start = Date()
    @State private var end: Date?
    @State private var prescriber: Practitioner?
    @State private var notes = ""
    @State private var medicine: MedicineEntry?
    @State private var suggestions: [MedicineEntry] = []
    @State private var nameLoaded = false

    var body: some View {
        EditorSheet(title: treatment == nil ? "Nouveau traitement" : "Traitement", symbol: "pills.fill", color: .teal,
                    canSave: !name.trimmingCharacters(in: .whitespaces).isEmpty, onSave: save,
                    onDelete: treatment.map { t in { context.delete(t); try? context.save() } }) {
            Section {
                TextField("Médicament", text: $name, prompt: Text("nom ou principe actif, ex. paracétamol"))
                if !suggestions.isEmpty {
                    ForEach(suggestions) { e in
                        Button { choose(e) } label: { MedicineSuggestionRow(entry: e) }.buttonStyle(.plain)
                    }
                } else if store.catalog == nil {
                    Text("Chargement de la liste des médicaments…").font(.caption).foregroundStyle(.secondary)
                }
            }
            if let medicine {
                Section {
                    MedicineInfoView(entry: medicine) { self.medicine = nil }
                    if let warning = overlapWarning(for: medicine) { warning }
                }
            }
            Section {
                TextField("Dosage", text: $dosage, prompt: Text("ex. 20 mg"))
                TextField("Fréquence", text: $frequency, prompt: Text("ex. 1 le matin"))
                DatePicker("Début", selection: $start, displayedComponents: .date)
                OptionalDatePicker(label: "Fin", date: $end)
                PractitionerPicker(label: "Prescripteur", selection: $prescriber)
                TextField("Notes", text: $notes, axis: .vertical).lineLimit(2...5)
            }
        }
        .onAppear {
            store.loadIfNeeded()
            guard let t = treatment else { nameLoaded = true; return }
            nameLoaded = t.name.isEmpty
            name = t.name; dosage = t.dosage; frequency = t.frequency; start = t.start; end = t.end
            prescriber = t.prescriber; notes = t.notes
            medicine = store.catalog?.entry(code: t.medicineCode)
        }
        .onChange(of: store.catalog == nil) {
            if medicine == nil { medicine = store.catalog?.entry(code: treatment?.medicineCode) }
        }
        .onChange(of: name) {
            // Le premier changement vient du chargement de la fiche : pas de suggestions.
            if nameLoaded { refreshSuggestions() } else { nameLoaded = true }
        }
    }

    private func refreshSuggestions() {
        let query = name.trimmingCharacters(in: .whitespaces)
        guard query.count >= 2, medicine?.name != name, let catalog = store.catalog else {
            suggestions = []
            return
        }
        suggestions = catalog.search(query, limit: 8)
    }

    private func choose(_ e: MedicineEntry) {
        // Le dosage est remplacé s'il est vide ou s'il venait du médicament choisi avant.
        if dosage.isEmpty || dosage == medicine?.dosageText { dosage = e.dosageText }
        medicine = e
        name = e.name
        suggestions = []
    }

    private func overlapWarning(for e: MedicineEntry) -> SubstanceOverlapWarning? {
        let mine = e.substances.map(\.name)
        let others = allTreatments.filter { $0.isOngoing && $0.id != treatment?.id }
        let items = [(id: "", substances: mine)] + others.map { (id: "\($0.persistentModelID)", substances: $0.substanceList) }
        guard let shared = SubstanceOverlap.shared(items)[""] else { return nil }
        let names = others.filter { o in
            o.substanceList.contains { s in shared.contains { TextNormalizer.key($0) == TextNormalizer.key(s) } }
        }.map(\.name)
        return SubstanceOverlapWarning(substances: shared, others: names)
    }

    private func save() {
        let t = treatment ?? Treatment(name: name)
        if treatment == nil { context.insert(t) }
        t.name = name.trimmingCharacters(in: .whitespaces); t.dosage = dosage; t.frequency = frequency
        t.start = start; t.end = end; t.prescriber = prescriber; t.notes = notes
        t.medicineCode = medicine?.code
        t.activeSubstances = medicine.map { $0.substances.map(\.name).joined(separator: ", ") } ?? (treatment?.medicineCode == nil ? t.activeSubstances : "")
        try? context.save()
    }
}
