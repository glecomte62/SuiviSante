import SwiftData
import SwiftUI

extension VaccineState {
    var label: String {
        switch self {
        case .upToDate: "À jour"
        case .dueSoon: "Rappel à prévoir"
        case .overdue: "Rappel en retard"
        case .noBooster: "Pas de rappel prévu"
        }
    }

    var color: Color {
        switch self {
        case .upToDate: .green
        case .dueSoon: .orange
        case .overdue: .red
        case .noBooster: .gray
        }
    }
}

/// État d'une maladie : dernière dose, prochaine échéance.
struct VaccineSummary: Identifiable {
    var target: VaccineTarget
    var doses: [Vaccination]
    var interval: VaccineInterval
    var id: String { target.key }
    var last: Vaccination? { doses.max { $0.date < $1.date } }
    var nextDue: Date? { last.flatMap { VaccineSchedule.nextDue(after: $0.date, interval: interval) } }
    var state: VaccineState {
        if last == nil { return interval == .none ? .noBooster : .overdue }
        return VaccineSchedule.state(nextDue: nextDue)
    }

    /// Maladies avec au moins une dose, plus grippe et tétanos (recommandés chez l'adulte).
    static func build(_ vaccinations: [Vaccination], version: Int = 0) -> [VaccineSummary] {
        let grouped = Dictionary(grouping: vaccinations, by: \.target)
        return VaccineTarget.all
            .filter { grouped[$0.key] != nil || $0.key == "grippe" || $0.key == "dtp" }
            .map { VaccineSummary(target: $0, doses: grouped[$0.key] ?? [], interval: AppSettings.vaccineInterval(for: $0.key)) }
    }
}

struct VaccinationsView: View {
    @Environment(MedicalFolder.self) private var folder
    @Environment(\.modelContext) private var context
    @Query(sort: \Vaccination.date, order: .reverse) private var vaccinations: [Vaccination]
    @State private var editing: Vaccination?
    @State private var creatingFor: String?
    @State private var scanning: URL?
    @State private var intervalsVersion = 0

    private var pendingDocs: [URL] {
        let used = Set(vaccinations.compactMap(\.documentPath)).union(AppSettings.scannedVaccinationDocs)
        return folder.categories.filter { TextNormalizer.key($0.name).contains("vaccin") }
            .flatMap(\.files)
            .filter { $0.pathExtension.lowercased() == "pdf" && !used.contains(folder.relativePath(of: $0)) }
    }

    var body: some View {
        let summaries = VaccineSummary.build(vaccinations, version: intervalsVersion)
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    PageHeader(title: "Vaccinations", subtitle: "\(vaccinations.count) dose(s) enregistrée(s)",
                               symbol: "syringe.fill", color: .green)
                    Button { creatingFor = "grippe" } label: { Label("Nouvelle vaccination", systemImage: "plus.circle.fill") }
                }
                if !pendingDocs.isEmpty {
                    DocsBanner(title: pendingDocs.count == 1 ? "1 certificat à analyser" : "\(pendingDocs.count) certificats à analyser",
                               files: pendingDocs, action: "Analyser") { scanning = $0 }
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: 16, alignment: .top)], spacing: 16) {
                    ForEach(summaries) { s in
                        VaccineCard(summary: s, onAdd: { creatingFor = s.target.key }) { interval in
                            AppSettings.setVaccineInterval(interval, for: s.target.key)
                            intervalsVersion += 1
                            NotificationScheduler.refresh(context)
                        }
                    }
                }
                Card(title: "Historique", symbol: "list.bullet.clipboard.fill", color: .gray) {
                    if vaccinations.isEmpty { Text("Aucune vaccination enregistrée.").foregroundStyle(.secondary) }
                    ForEach(vaccinations) { v in
                        Button { editing = v } label: {
                            HStack(spacing: 12) {
                                ReliefIcon(v.targetInfo.symbol, color: .named(v.targetInfo.colorName), size: 28)
                                VStack(alignment: .leading) {
                                    Text("\(v.targetInfo.label) — \(v.vaccineName)").font(.headline)
                                    Text([v.lot.isEmpty ? "" : "Lot \(v.lot)", v.practitioner?.name ?? ""]
                                        .filter { !$0.isEmpty }.joined(separator: " · "))
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if let path = v.documentPath {
                                    Button { NSWorkspace.shared.open(folder.url(forRelativePath: path)) } label: {
                                        Image(systemName: "doc.richtext")
                                    }.buttonStyle(.borderless).help("Ouvrir le certificat")
                                }
                                Text(Fmt.day(v.date)).monospacedDigit()
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        Divider()
                    }
                }
                Text("Les rythmes de rappel proposés sont indicatifs : ajustez-les avec votre médecin.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding()
        }
        .sheet(item: $editing) { VaccinationEditor(vaccination: $0, initialTarget: $0.target) }
        .sheet(item: Binding(get: { creatingFor.map(IdentifiedString.init) }, set: { creatingFor = $0?.value })) {
            VaccinationEditor(vaccination: nil, initialTarget: $0.value)
        }
        .sheet(item: Binding(get: { scanning.map { IdentifiedString(value: $0.path) } }, set: { scanning = $0.map { URL(fileURLWithPath: $0.value) } })) {
            VaccinationImportSheet(url: URL(fileURLWithPath: $0.value))
        }
    }
}

struct VaccineCard: View {
    var summary: VaccineSummary
    var onAdd: () -> Void
    var onInterval: (VaccineInterval) -> Void

    private var intervalChoices: [VaccineInterval] {
        var list: [VaccineInterval] = [.none, .every(.years(1)), .every(.years(5)), .every(.years(10)), .every(.years(20))]
        if summary.target.key == "grippe" { list.insert(.seasonal, at: 1) }
        if !list.contains(summary.interval) { list.append(summary.interval) }
        return list
    }

    var body: some View {
        let s = summary
        Card(title: s.target.label, symbol: s.target.symbol, color: .named(s.target.colorName)) {
            HStack {
                Text(s.last == nil && s.interval != .none ? "Aucune dose enregistrée" : s.state.label)
                    .font(.callout.bold()).foregroundStyle(.white)
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .background(Capsule().fill((s.last == nil && s.interval != .none ? Color.orange : s.state.color).gradient))
                    .shadow(color: s.state.color.opacity(0.4), radius: 3, y: 2)
                Spacer()
                Button(action: onAdd) { Image(systemName: "plus") }.help("Ajouter une dose")
            }
            if let last = s.last {
                LabeledContent("Dernière dose", value: "\(Fmt.day(last.date)) — \(last.vaccineName)")
            }
            if let next = s.nextDue {
                LabeledContent("Prochain rappel", value: Fmt.day(next))
                    .foregroundStyle(s.state == .overdue ? .red : .primary)
            }
            Picker("Rappel", selection: Binding(get: { s.interval }, set: onInterval)) {
                ForEach(intervalChoices, id: \.self) { Text($0.label).tag($0) }
            }
            .pickerStyle(.menu)
        }
    }
}

/// Bandeau de documents à traiter (prises de sang, certificats…).
struct DocsBanner: View {
    var title: String
    var files: [URL]
    var action: String
    var onAction: (URL) -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            ReliefIcon("tray.and.arrow.down.fill", color: .orange, size: 30)
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.headline)
                ForEach(files, id: \.self) { url in
                    HStack {
                        Text(url.lastPathComponent).foregroundStyle(.secondary)
                        Button(action) { onAction(url) }.controlSize(.small)
                    }
                }
            }
            Spacer()
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12).fill(.orange.opacity(0.12)))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.orange.opacity(0.4)))
    }
}

struct VaccinationEditor: View {
    var vaccination: Vaccination?
    var initialTarget: String
    @Environment(\.modelContext) private var context
    @State private var target = "grippe"
    @State private var name = ""
    @State private var date = Date()
    @State private var lot = ""
    @State private var notes = ""
    @State private var practitioner: Practitioner?

    var body: some View {
        let info = VaccineTarget.find(target) ?? VaccineTarget.all.last!
        EditorSheet(title: vaccination == nil ? "Nouvelle vaccination" : "Vaccination", symbol: info.symbol,
                    color: .named(info.colorName), onSave: save,
                    onDelete: vaccination.map { v in { context.delete(v); try? context.save(); NotificationScheduler.refresh(context) } }) {
            Picker("Contre", selection: $target) {
                ForEach(VaccineTarget.all) { Text($0.label).tag($0.key) }
            }
            TextField("Vaccin", text: $name, prompt: Text(info.brands.first.map { "ex. \($0)" } ?? "Nom du vaccin"))
            DatePicker("Date", selection: $date, displayedComponents: .date)
            TextField("Lot", text: $lot)
            PractitionerPicker(selection: $practitioner)
            TextField("Notes", text: $notes, axis: .vertical).lineLimit(2...4)
        }
        .onAppear {
            target = initialTarget
            guard let v = vaccination else { return }
            target = v.target; name = v.vaccineName; date = v.date; lot = v.lot; notes = v.notes; practitioner = v.practitioner
        }
    }

    private func save() {
        let label = VaccineTarget.find(target)?.label ?? ""
        let v = vaccination ?? Vaccination(target: target, vaccineName: name, date: date)
        if vaccination == nil { context.insert(v) }
        v.target = target; v.vaccineName = name.isEmpty ? label : name; v.date = date; v.lot = lot; v.notes = notes
        v.practitioner = practitioner
        try? context.save()
        NotificationScheduler.refresh(context)
    }
}

/// Vérification des vaccinations trouvées dans un certificat.
struct VaccinationImportSheet: View {
    var url: URL
    @Environment(MedicalFolder.self) private var folder
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var existing: [Vaccination]

    struct Row: Identifiable {
        var id = UUID()
        var include: Bool
        var item: ParsedVaccination
        var duplicate: Bool
    }

    @State private var rows: [Row] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                ReliefIcon("syringe.fill", color: .green, size: 40)
                VStack(alignment: .leading) {
                    Text("Vaccinations trouvées").font(.title2.bold())
                    Text(url.lastPathComponent).foregroundStyle(.secondary)
                }
            }
            if rows.isEmpty {
                Label("Aucune vaccination reconnue dans ce document.", systemImage: "questionmark.circle")
                    .foregroundStyle(.orange)
            }
            ForEach($rows) { $row in
                let info = VaccineTarget.find(row.item.target) ?? VaccineTarget.all.last!
                HStack(spacing: 12) {
                    Toggle("", isOn: $row.include).labelsHidden().disabled(row.duplicate)
                    ReliefIcon(info.symbol, color: .named(info.colorName), size: 28)
                    VStack(alignment: .leading) {
                        Text("\(info.label) — \(row.item.vaccineName)").font(.headline)
                        Text([Fmt.day(row.item.date), row.item.lot.map { "lot \($0)" } ?? ""].filter { !$0.isEmpty }
                            .joined(separator: " · ")).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if row.duplicate { Text("déjà enregistrée").font(.caption).foregroundStyle(.secondary) }
                }
            }
            HStack {
                Button("Ouvrir le document") { NSWorkspace.shared.open(url) }
                Spacer()
                Button("Annuler", role: .cancel) { dismiss() }
                Button(rows.contains(where: \.include) ? "Enregistrer" : "Marquer comme analysé", action: save)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(22)
        .frame(width: 560)
        .onAppear {
            let cal = Calendar.current
            rows = VaccinationTextParser.parse(folder.text(of: url)).map { item in
                let dup = existing.contains { $0.target == item.target && cal.isDate($0.date, inSameDayAs: item.date) }
                return Row(include: !dup, item: item, duplicate: dup)
            }
        }
    }

    private func save() {
        let rel = folder.relativePath(of: url)
        for row in rows where row.include {
            let v = Vaccination(target: row.item.target, vaccineName: row.item.vaccineName, date: row.item.date)
            v.lot = row.item.lot ?? ""
            v.documentPath = rel
            context.insert(v)
        }
        try? context.save()
        AppSettings.scannedVaccinationDocs.insert(rel)
        NotificationScheduler.refresh(context)
        dismiss()
    }
}
