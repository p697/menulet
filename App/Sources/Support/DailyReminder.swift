import Catalog
import Engine
import Foundation
import UserNotifications

/// One quiet line a day with the name of the day's drink. Off until the reader picks an hour. Only the days already
/// planned are asked for, so somebody who stops opening the app stops hearing from it within the week.
enum DailyReminder {
    static let hourKey = "daily.reminder.hour"
    private static let prefix = "daily.glass."

    static var hour: Int? { L10n.defaults.object(forKey: hourKey) as? Int }

    /// The first time, iOS asks. False when notifications are turned off for the app.
    static func allow() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    struct Note: Equatable, Sendable { let id: String, title: String, body: String, at: DateComponents }

    /// The lines still to come: none for a glass already poured or an hour already past.
    static func notes(for picks: [DailyPick], poured: Bool, hour: Int, now: Date = .now, catalog: Catalog, calendar: Calendar = .current) -> [Note] {
        picks.compactMap { pick in
            guard let recipe = catalog.recipe(pick.recipe), !(poured && pick.day == Day(now)),
                  let time = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: pick.day.date), time > now else { return nil }
            return Note(id: prefix + pick.day.key, title: recipe.name, body: recipe.tagline,
                        at: calendar.dateComponents([.year, .month, .day, .hour, .minute], from: time))
        }
    }

    /// What this launch has already asked for.
    @MainActor private static var asked: [Note] = []
    /// The system's service can keep a caller waiting for as long as it likes, so nobody on the main thread calls it.
    private static let line = DispatchQueue(label: "daily.reminder", qos: .utility)

    /// Does nothing at all for a reader who never turned it on, or when nothing has changed since the last time.
    @MainActor static func schedule(_ picks: [DailyPick], poured: Bool, catalog: Catalog) {
        let notes = hour.map { Self.notes(for: picks, poured: poured, hour: $0, catalog: catalog) } ?? []
        guard notes != asked else { return }
        // Asked for again under the same names, so a changed drink replaces its old line.
        let old = Set(picks.map { prefix + $0.day.key } + asked.map(\.id))
        asked = notes
        line.async {
            let center = UNUserNotificationCenter.current()
            center.removePendingNotificationRequests(withIdentifiers: Array(old))
            for note in notes {
                let content = UNMutableNotificationContent()
                (content.title, content.body) = (note.title, note.body)
                center.add(UNNotificationRequest(identifier: note.id, content: content,
                                                 trigger: UNCalendarNotificationTrigger(dateMatching: note.at, repeats: false)))
            }
        }
    }
}
