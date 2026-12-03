import Foundation

/// What the home-screen widget needs, written by the app into the shared App Group container.
struct TonightSnapshot: Codable, Equatable {
    /// Makeable recipe ids in their natural order (the daily pick rotates through this list).
    var readyIDs: [String]
    /// How many of `readyIDs`, the last ones in natural order, are made with a swap; nil in snapshots written before it was kept.
    var swapCount: Int?
    var cabinetCount: Int
    var updatedAt: Date

    static let appGroup = "group.com.ziweiliu.xiaojiudan"
    static let empty = TonightSnapshot(readyIDs: [], swapCount: 0, cabinetCount: 0, updatedAt: .distantPast)

    private static var url: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup)?.appendingPathComponent("tonight.json")
    }

    static func load() -> TonightSnapshot {
        guard let url, let data = try? Data(contentsOf: url) else { return .empty }
        return (try? JSONDecoder().decode(TonightSnapshot.self, from: data)) ?? .empty
    }

    func save() {
        guard let url = Self.url, let data = try? JSONEncoder().encode(self) else { return }
        try? data.write(to: url, options: .atomic)
    }
}
