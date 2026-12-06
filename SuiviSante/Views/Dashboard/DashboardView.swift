import SwiftData
import SwiftUI

struct DashboardView: View {
    @Binding var selection: SidebarItem?
    @Environment(MedicalFolder.self) private var folder
    @Query(sort: \Appointment.date) private var appointments: [Appointment]
    @Query(sort: \Reminder.dueDate) private var reminders: [Reminder]
    @Query(sort: \LabReport.date, order: .reverse) private var reports: [LabReport]
    @Query(sort: \Treatment.start, order: .reverse) private var treatments: [Treatment]
    @Query private var infos: [DocumentInfo]
    @Query private var events: [HealthEvent]
    @Query(filter: #Predicate<DocumentAnalysis> { $0.stateRaw == "pending" }) private var pendingAnalyses: [DocumentAnalysis]
    @Query private var vaccinations: [Vaccination]
    @Query(sort: \LabMarker.name) private var markers: [LabMarker]

    var body: some View {
        let today = Calendar.current.startOfDay(for: Date())
        let soon = Calendar.current.date(byAdding: .day, value: 30, to: today) ?? today
        let upcoming = appointments.filter { $0.date >= today && !$0.done }.prefix(3)
        let dueReminders = reminders.filter { $0.active && $0.dueDate <= soon }
        let lastReport = reports.first { !$0.fromHistory } ?? reports.first
        let abnormal = (lastReport?.results ?? []).filter(\.status.isAbnormal)
            .sorted { ($0.marker?.name ?? "") < ($1.marker?.name ?? "") }
        let ongoing = treatments.filter(\.isOngoing)
        let recentDocs = documentItems(folder.allFiles, folder: folder, infos: infos).prefix(5)

        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                PageHeader(title: "Bonjour 👋", subtitle: Date().formatted(date: .complete, time: .omitted),
                           symbol: "heart.text.square.fill", color: .red)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 340), spacing: 18, alignment: .top)], spacing: 18) {
                    Card(title: "Historique médical", symbol: "clock.arrow.circlepath", color: .brown) {
                        let dated = events.compactMap { e in e.partialDate.map { (e, $0) } }.filter { $0.0.kind != .allergy }
                        let recent = dated.sorted { $0.1 > $1.1 }.prefix(3)
                        if recent.isEmpty { Text("Aucun événement enregistré.").foregroundStyle(.secondary) }
                        ForEach(Array(recent), id: \.0.persistentModelID) { e, d in
                            Label("\(d.display) — \(e.title)", systemImage: e.kind.symbol)
                        }
                        if !pendingAnalyses.isEmpty {
                            Label("\(pendingAnalyses.count) document(s) à vérifier", systemImage: "tray.full.fill").foregroundStyle(.orange)
                            link("À vérifier", .review)
                        }
                        link("Historique", .history)
                    }
                    Card(title: "Prochains rendez-vous", symbol: "calendar", color: .purple) {
                        if upcoming.isEmpty { Text("Aucun rendez-vous prévu.").foregroundStyle(.secondary) }
                        ForEach(Array(upcoming)) { a in
                            HStack(spacing: 10) {
                                DateBadge(date: a.date, color: .purple)
                                VStack(alignment: .leading) {
                                    Text(a.reason.isEmpty ? "Rendez-vous" : a.reason).bold()
                                    Text([a.practitioner?.name ?? "", a.date.formatted(date: .omitted, time: .shortened)]
                                        .filter { !$0.isEmpty }.joined(separator: " · ")).foregroundStyle(.secondary)
                                }
                            }
                        }
                        link("Agenda", .agenda)
                    }
                    Card(title: "Rappels", symbol: "bell.fill", color: .orange) {
                        if dueReminders.isEmpty { Text("Rien dans les 30 prochains jours.").foregroundStyle(.secondary) }
                        ForEach(dueReminders) { r in
                            let late = r.dueDate < today
                            Label("\(r.title) — \(Fmt.day(r.dueDate))",
                                  systemImage: late ? "exclamationmark.circle.fill" : "bell")
                                .foregroundStyle(late ? .red : .primary)
                        }
                        link("Rappels", .agenda)
                    }
                    Card(title: "Dernière prise de sang", symbol: "drop.fill", color: .red) {
                        if let lastReport {
                            Text("Bilan du \(Fmt.day(lastReport.date)) — \(lastReport.results.count) valeurs").foregroundStyle(.secondary)
                            if abnormal.isEmpty {
                                Label("Toutes les valeurs sont dans les normes", systemImage: "checkmark.seal.fill").foregroundStyle(.green)
                            } else {
                                ForEach(abnormal) { r in
                                    HStack {
                                        StatusDot(status: r.status)
                                        Text(r.marker?.name ?? "")
                                        Spacer()
                                        Text("\(r.valueText) \(r.unit)").monospacedDigit().bold().foregroundStyle(r.status.color)
                                        Text("(\(r.referenceText))").font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                            }
                        } else {
                            Text("Aucun bilan importé.").foregroundStyle(.secondary)
                        }
                        link("Analyses", .labs)
                    }
                    Card(title: "Vaccins", symbol: "syringe.fill", color: .green) {
                        ForEach(VaccineSummary.build(vaccinations)) { v in
                            HStack {
                                ReliefIcon(v.target.symbol, color: .named(v.target.colorName), size: 22)
                                Text(v.target.label)
                                Spacer()
                                Text(v.last == nil ? "aucune dose" : (v.nextDue.map { "rappel \(Fmt.day($0))" } ?? v.state.label))
                                    .font(.callout).foregroundStyle(v.last == nil ? .orange : v.state.color)
                            }
                        }
                        link("Vaccinations", .vaccinations)
                    }
                    Card(title: "Suivis", symbol: "square.grid.3x3.square", color: .indigo) {
                        let themes = LabTheme.all.filter { !$0.markers(in: markers).isEmpty }
                        if themes.isEmpty { Text("Importez un bilan sanguin.").foregroundStyle(.secondary) }
                        ForEach(themes) { t in
                            let ms = t.markers(in: markers)
                            let abnormal = ms.filter { $0.latest?.status.isAbnormal ?? false }.count
                            let worse = ms.compactMap(MarkerTrend.init).filter { $0.direction == .worsening }.count
                            HStack {
                                ReliefIcon(t.symbol, color: .named(t.colorName), size: 22)
                                Text(t.title)
                                Spacer()
                                if abnormal > 0 {
                                    Text("\(abnormal) hors normes").font(.callout).foregroundStyle(.red)
                                } else {
                                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                                }
                                if worse > 0 { Image(systemName: "arrow.down.heart.fill").foregroundStyle(.red).help("\(worse) en moins bien") }
                            }
                        }
                        link("Analyses", .labs)
                    }
                    Card(title: "Traitements en cours", symbol: "pills.fill", color: .teal) {
                        if ongoing.isEmpty { Text("Aucun traitement en cours.").foregroundStyle(.secondary) }
                        ForEach(ongoing) { t in
                            Label([t.name, t.dosage, t.frequency].filter { !$0.isEmpty }.joined(separator: " · "),
                                  systemImage: "pill.fill")
                        }
                        link("Traitements", .treatments)
                    }
                    Card(title: "Derniers documents", symbol: "doc.on.doc.fill", color: .blue) {
                        ForEach(Array(recentDocs)) { d in
                            let cat = d.url.deletingLastPathComponent().lastPathComponent
                            Button { NSWorkspace.shared.open(d.url) } label: {
                                HStack {
                                    ReliefIcon(folder.style(for: cat), size: 22)
                                    Text(d.url.lastPathComponent).lineLimit(1)
                                    Spacer()
                                    Text(Fmt.day(d.date)).font(.caption).foregroundStyle(.secondary)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(24)
        }
        .background(LinearGradient(colors: [.red.opacity(0.05), .blue.opacity(0.04)], startPoint: .top, endPoint: .bottom))
    }

    private func link(_ title: String, _ item: SidebarItem) -> some View {
        Button { selection = item } label: { Label("Voir \(title.lowercased())", systemImage: "arrow.right.circle") }
            .buttonStyle(.link).font(.callout)
    }
}
