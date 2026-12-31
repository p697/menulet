import Catalog
import Foundation

extension LogEntry {
    /// The entries an evening wrote when it was put away. Nothing in an entry says so, but its menu was dated in the same
    /// moment and carries the guests, and that is true of every evening ever kept. Should the menu be gone or dated anew,
    /// drinks written down together, to the same moment and with the same words, were still one evening.
    public static func served(in logs: [LogEntry], menus: [DrinkMenu]) -> Set<UUID> {
        // An archive keeps whole seconds only, so one of the two may have lost its fraction.
        let evenings = menus.compactMap { $0.guests == nil ? nil : $0.date }.sorted()
        let together = Dictionary(grouping: logs.filter { !$0.note.isEmpty }) { Moment(date: $0.date, note: $0.note) }
        return Set(logs.filter { log in
            evenings.contains { abs($0.timeIntervalSince(log.date)) < 1 } || (together[Moment(date: log.date, note: log.note)]?.count ?? 0) > 1
        }.map(\.id))
    }

    private struct Moment: Hashable { let date: Date, note: String }
}
