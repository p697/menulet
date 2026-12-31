import Catalog
import Foundation

extension LogEntry {
    /// The entries an evening wrote when it was put away. Nothing in an entry says so, but its menu was dated in the same
    /// moment and carries the guests, and that is true of every evening ever kept. Should the menu be gone or dated anew,
    /// drinks written down together, to the same moment and with the same words, were still one evening.
    public static func served(in logs: [LogEntry], menus: [DrinkMenu]) -> Set<UUID> {
        let evenings = menus.compactMap { $0.guests == nil ? nil : $0.date }
        let together = Dictionary(grouping: logs.filter { !$0.note.isEmpty }) { Moment(date: $0.date, note: $0.note) }
        return Set(logs.filter { log in
            evenings.contains { isOneMoment($0, log.date) } || (together[Moment(date: log.date, note: log.note)]?.count ?? 0) > 1
        }.map(\.id))
    }

    /// To the instant: the host may have written down a drink of their own just before. Only an archive keeps whole seconds,
    /// so where one of the two has lost its fraction, the second is enough.
    private static func isOneMoment(_ a: Date, _ b: Date) -> Bool {
        let a = a.timeIntervalSinceReferenceDate, b = b.timeIntervalSinceReferenceDate
        return abs(a - b) < 0.000_1 || (a == a.rounded(.down) || b == b.rounded(.down)) && a.rounded(.down) == b.rounded(.down)
    }

    private struct Moment: Hashable { let date: Date, note: String }
}
