import Foundation
import SwiftData
import UserNotifications

/// Notifications locales : la veille à 9 h pour un rendez-vous, le jour J à 9 h pour un rappel.
@MainActor
enum NotificationScheduler {
    private static let prefix = "suivisante."

    static func requestAuthorization() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    static func refresh(_ context: ModelContext) {
        let center = UNUserNotificationCenter.current()
        let appointments = (try? context.fetch(FetchDescriptor<Appointment>())) ?? []
        let reminders = (try? context.fetch(FetchDescriptor<Reminder>())) ?? []
        var requests: [UNNotificationRequest] = []
        let cal = Calendar.current
        let now = Date()

        for a in appointments where !a.done {
            guard let dayBefore = cal.date(byAdding: .day, value: -1, to: cal.startOfDay(for: a.date)),
                  let fire = cal.date(bySettingHour: 9, minute: 0, second: 0, of: dayBefore), fire > now else { continue }
            let content = UNMutableNotificationContent()
            content.title = "Rendez-vous demain"
            let who = a.practitioner.map { " — \($0.name)" } ?? ""
            content.body = "\(a.reason.isEmpty ? "Rendez-vous" : a.reason)\(who) à \(a.date.formatted(date: .omitted, time: .shortened))"
            content.sound = .default
            requests.append(request("rdv.\(a.persistentModelID.hashValue)", content, fire))
        }
        for r in reminders where r.active {
            guard let fire = cal.date(bySettingHour: 9, minute: 0, second: 0, of: r.dueDate), fire > now else { continue }
            let content = UNMutableNotificationContent()
            content.title = "Rappel santé"
            content.body = r.title
            content.sound = .default
            requests.append(request("rappel.\(r.persistentModelID.hashValue)", content, fire))
        }

        let vaccinations = (try? context.fetch(FetchDescriptor<Vaccination>())) ?? []
        for summary in VaccineSummary.build(vaccinations) {
            guard let due = summary.nextDue,
                  let fire = cal.date(bySettingHour: 9, minute: 0, second: 0, of: due), fire > now else { continue }
            let content = UNMutableNotificationContent()
            content.title = "Rappel de vaccin"
            content.body = "\(summary.target.label) : le rappel est à prévoir."
            content.sound = .default
            requests.append(request("vaccin.\(summary.target.key)", content, fire))
        }

        center.getPendingNotificationRequests { pending in
            let ours = pending.map(\.identifier).filter { $0.hasPrefix(prefix) }
            center.removePendingNotificationRequests(withIdentifiers: ours)
            requests.forEach { center.add($0) }
        }
    }

    private static func request(_ id: String, _ content: UNNotificationContent, _ date: Date) -> UNNotificationRequest {
        let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        return UNNotificationRequest(identifier: prefix + id, content: content,
                                     trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false))
    }
}
