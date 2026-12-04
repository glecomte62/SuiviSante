import SwiftData
import SwiftUI

struct AgendaView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Appointment.date) private var appointments: [Appointment]
    @Query(sort: \Reminder.dueDate) private var reminders: [Reminder]
    @State private var editingAppointment: Appointment?
    @State private var newAppointment = false
    @State private var editingReminder: Reminder?
    @State private var newReminder = false

    var body: some View {
        let now = Date()
        let upcoming = appointments.filter { $0.date >= Calendar.current.startOfDay(for: now) && !$0.done }
        let past = appointments.filter { !upcoming.contains($0) }.reversed()
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                PageHeader(title: "Rendez-vous & rappels", subtitle: nil, symbol: "calendar", color: .purple)
                Button { newAppointment = true } label: { Label("Rendez-vous", systemImage: "calendar.badge.plus") }
                Button { newReminder = true } label: { Label("Rappel", systemImage: "bell.badge") }
            }
            ScrollView {
                HStack(alignment: .top, spacing: 16) {
                    VStack(spacing: 16) {
                        Card(title: "Prochains rendez-vous", symbol: "calendar", color: .purple) {
                            if upcoming.isEmpty { Text("Aucun rendez-vous prévu.").foregroundStyle(.secondary) }
                            ForEach(upcoming) { appointmentRow($0) }
                        }
                        if !past.isEmpty {
                            Card(title: "Passés", symbol: "clock.arrow.circlepath", color: .gray) {
                                ForEach(Array(past)) { appointmentRow($0) }
                            }
                        }
                    }
                    Card(title: "Rappels", symbol: "bell.fill", color: .orange) {
                        if reminders.isEmpty {
                            Text("Ex. : vaccin grippe tous les ans, prise de sang tous les 6 mois, détartrage…")
                                .foregroundStyle(.secondary)
                        }
                        ForEach(reminders) { reminderRow($0) }
                    }
                }
            }
        }
        .padding()
        .sheet(isPresented: $newAppointment) { AppointmentEditor(appointment: nil) }
        .sheet(item: $editingAppointment) { AppointmentEditor(appointment: $0) }
        .sheet(isPresented: $newReminder) { ReminderEditor(reminder: nil) }
        .sheet(item: $editingReminder) { ReminderEditor(reminder: $0) }
    }

    private func appointmentRow(_ a: Appointment) -> some View {
        Button { editingAppointment = a } label: {
            HStack(spacing: 12) {
                DateBadge(date: a.date, color: a.done ? .gray : .purple)
                VStack(alignment: .leading, spacing: 2) {
                    Text(a.reason.isEmpty ? "Rendez-vous" : a.reason).font(.headline)
                    Text([a.practitioner?.name ?? "", a.date.formatted(date: .omitted, time: .shortened), a.place]
                        .filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func reminderRow(_ r: Reminder) -> some View {
        let overdue = r.active && r.dueDate < Calendar.current.startOfDay(for: Date())
        return HStack(spacing: 12) {
            ReliefIcon(r.active ? "bell.fill" : "bell.slash.fill", color: overdue ? .red : (r.active ? .orange : .gray), size: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(r.title).font(.headline)
                Text("\(Fmt.day(r.dueDate)) · \(r.recurrence.label)")
                    .font(.callout).foregroundStyle(overdue ? .red : .secondary)
            }
            Spacer()
            if r.active {
                Button("Fait") {
                    r.markDone()
                    try? context.save()
                    NotificationScheduler.refresh(context)
                }
                .help("Marquer comme fait : la prochaine échéance est calculée automatiquement.")
            }
            Button { editingReminder = r } label: { Image(systemName: "pencil") }.buttonStyle(.borderless)
        }
    }
}

struct DateBadge: View {
    var date: Date
    var color: Color

    var body: some View {
        VStack(spacing: 0) {
            Text(date.formatted(.dateTime.month(.abbreviated))).font(.caption2.bold()).textCase(.uppercase)
                .frame(maxWidth: .infinity).padding(.vertical, 2)
                .background(color.gradient).foregroundStyle(.white)
            Text(date.formatted(.dateTime.day())).font(.title3.bold())
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: 44, height: 48)
        .background(.background)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(color.opacity(0.4)))
        .shadow(color: .black.opacity(0.15), radius: 3, y: 2)
    }
}

struct AppointmentEditor: View {
    var appointment: Appointment?
    @Environment(\.modelContext) private var context
    @State private var date = Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: Date().addingTimeInterval(86400)) ?? Date()
    @State private var reason = ""
    @State private var place = ""
    @State private var notes = ""
    @State private var done = false
    @State private var practitioner: Practitioner?

    var body: some View {
        EditorSheet(title: appointment == nil ? "Nouveau rendez-vous" : "Rendez-vous", symbol: "calendar", color: .purple,
                    onSave: save, onDelete: appointment.map { a in {
                        context.delete(a); try? context.save(); NotificationScheduler.refresh(context)
                    } }) {
            DatePicker("Date et heure", selection: $date)
            PractitionerPicker(selection: $practitioner)
            TextField("Motif", text: $reason, prompt: Text("ex. Contrôle annuel"))
            TextField("Lieu", text: $place)
            TextField("Notes", text: $notes, axis: .vertical).lineLimit(2...5)
            Toggle("Effectué", isOn: $done)
        }
        .onAppear {
            guard let a = appointment else { return }
            date = a.date; reason = a.reason; place = a.place; notes = a.notes; done = a.done; practitioner = a.practitioner
        }
    }

    private func save() {
        let a = appointment ?? Appointment(date: date)
        if appointment == nil { context.insert(a) }
        a.date = date; a.reason = reason; a.place = place.isEmpty ? (practitioner?.address ?? "") : place
        a.notes = notes; a.done = done; a.practitioner = practitioner
        try? context.save()
        NotificationScheduler.refresh(context)
    }
}

struct ReminderEditor: View {
    enum Unit: String, CaseIterable { case none = "Une seule fois", days = "jours", months = "mois", years = "ans" }

    var reminder: Reminder?
    @Environment(\.modelContext) private var context
    @State private var title = ""
    @State private var dueDate = Date()
    @State private var unit: Unit = .years
    @State private var every = 1
    @State private var active = true
    @State private var notes = ""
    @State private var practitioner: Practitioner?

    private var recurrence: Recurrence {
        switch unit {
        case .none: .none
        case .days: .days(every)
        case .months: .months(every)
        case .years: .years(every)
        }
    }

    var body: some View {
        EditorSheet(title: reminder == nil ? "Nouveau rappel" : "Rappel", symbol: "bell.fill", color: .orange,
                    canSave: !title.isEmpty, onSave: save, onDelete: reminder.map { r in {
                        context.delete(r); try? context.save(); NotificationScheduler.refresh(context)
                    } }) {
            TextField("Intitulé", text: $title, prompt: Text("ex. Vaccin grippe"))
            DatePicker("Prochaine échéance", selection: $dueDate, displayedComponents: .date)
            Picker("Répétition", selection: $unit) {
                ForEach(Unit.allCases, id: \.self) { Text($0 == .none ? $0.rawValue : "Tous les … \($0.rawValue)").tag($0) }
            }
            if unit != .none { Stepper("Tous les \(every) \(unit.rawValue)", value: $every, in: 1...120) }
            PractitionerPicker(selection: $practitioner)
            TextField("Notes", text: $notes, axis: .vertical).lineLimit(2...4)
            Toggle("Actif", isOn: $active)
        }
        .onAppear {
            guard let r = reminder else { return }
            title = r.title; dueDate = r.dueDate; active = r.active; notes = r.notes; practitioner = r.practitioner
            switch r.recurrence {
            case .none: unit = .none
            case .days(let n): unit = .days; every = n
            case .months(let n): unit = .months; every = n
            case .years(let n): unit = .years; every = n
            }
        }
    }

    private func save() {
        let r = reminder ?? Reminder(title: title, dueDate: dueDate)
        if reminder == nil { context.insert(r) }
        r.title = title; r.dueDate = dueDate; r.recurrence = recurrence; r.active = active; r.notes = notes
        r.practitioner = practitioner
        try? context.save()
        NotificationScheduler.refresh(context)
    }
}
