import Catalog
import Foundation

/// A day of the reader's own calendar, wherever they are when they pour. "2026-12-30".
public struct Day: Hashable, Comparable, Sendable, Codable {
    public let year: Int, month: Int, day: Int

    private static let calendar = Calendar(identifier: .gregorian)

    public init(year: Int, month: Int, day: Int) { (self.year, self.month, self.day) = (year, month, day) }

    public init(_ date: Date = .now, in zone: TimeZone = .current) {
        var calendar = Self.calendar
        calendar.timeZone = zone
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        self.init(year: parts.year ?? 2000, month: parts.month ?? 1, day: parts.day ?? 1)
    }

    public init?(_ key: String) {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, (1...12).contains(parts[1]), (1...31).contains(parts[2]) else { return nil }
        self.init(year: parts[0], month: parts[1], day: parts[2])
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        guard let day = Day(try container.decode(String.self)) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Not a day")
        }
        self = day
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(key)
    }

    public var key: String { String(format: "%04d-%02d-%02d", year, month, day) }

    /// Noon, so no time zone or change of clocks moves it to another day.
    public var date: Date { Self.calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12)) ?? .distantPast }

    public func adding(_ days: Int) -> Day { Day(Self.calendar.date(byAdding: .day, value: days, to: date) ?? date) }
    /// Every day of its month.
    public var wholeMonth: [Day] {
        (1...(Self.calendar.range(of: .day, in: .month, for: date)?.count ?? 31)).map { Day(year: year, month: month, day: $0) }
    }
    /// Counts on by one a day.
    public var number: Int { MenuBuilder.dayNumber(of: date) }
    /// 1 is Sunday.
    public var weekday: Int { Self.calendar.component(.weekday, from: date) }

    public static func < (a: Day, b: Day) -> Bool { (a.year, a.month, a.day) < (b.year, b.month, b.day) }
}

/// Why a drink is the one for its day. Each is something the app knows, never a guess about the reader or the weather.
public enum DailyReason: Hashable, Sendable, Codable {
    case yearEnd, newYear, christmas
    case friday, weekend, monday
    case summer, winterHot, winter
    /// Everything for it is at home, or everything but one.
    case atHome
    case oneShort(IngredientID)
    /// Last night's was a strong one.
    case lighter
    /// It tastes like a drink the reader kept, named by its recipe.
    case like(String)
    /// Nothing but what it is; the page shows its own line.
    case known

    public func text(in catalog: Catalog) -> String? {
        switch self {
        case .yearEnd: L10n.tr("今年最后一天，来杯有气泡的")
        case .newYear: L10n.tr("新年第一杯，清爽一点")
        case .christmas: L10n.tr("圣诞了，来杯暖和的")
        case .friday: L10n.tr("周五了，来杯热闹的")
        case .weekend: L10n.tr("周末不赶时间，慢慢调一杯")
        case .monday: L10n.tr("周一，来杯轻松的")
        case .summer: L10n.tr("夏天，来杯清爽的")
        case .winterHot: L10n.tr("冬天，来杯热的")
        case .winter: L10n.tr("冬天，来杯厚实的")
        case .atHome: L10n.tr("家里的材料，正好能调这杯")
        case .oneShort(let id): catalog[id].map { L10n.tr("再添一样{0}，就能调了", $0.name) }
        case .lighter: L10n.tr("昨天喝得烈，今天淡一点")
        case .like(let id): catalog.recipe(id).map { L10n.tr("你喜欢{0}，这杯是一路的", $0.name) }
        case .known: nil
        }
    }
}

public struct DailyPick: Hashable, Sendable, Codable, Identifiable {
    public let day: Day
    public let recipe: String
    public let reason: DailyReason
    public var id: Day { day }

    public init(day: Day, recipe: String, reason: DailyReason) { (self.day, self.recipe, self.reason) = (day, recipe, reason) }
}

/// Chooses the drink of a day, and says why. The same day, cabinet and history always give the same drink.
public struct DailyDrink: Sendable {
    public enum Climate: Sendable { case north, south, tropics }

    let catalog: Catalog
    /// Every drink that can stand on the first page.
    let drinks: [DrinkSummary]
    let climate: Climate
    /// Cocktails poured or drunk of late, left out while there are others.
    let recent: Set<String>
    let liked: [Recipe]
    /// The strength of the last drink the reader had, and when.
    let last: (day: Day, abv: Double)?

    public init(catalog: Catalog, drinks: [DrinkSummary], climate: Climate = Self.climate(), recent: Set<String> = [], liked: [Recipe] = [],
                last: (day: Day, abv: Double)? = nil) {
        self.catalog = catalog
        self.drinks = drinks.sorted { MenuBuilder.familiarFirst($0.recipe, $1.recipe) }
        self.climate = climate
        self.recent = recent
        self.liked = liked
        self.last = last
    }

    /// Where summer comes in January, and where it never leaves.
    public static func climate(region: String? = Locale.current.region?.identifier) -> Climate {
        switch region {
        case "AU", "NZ", "AR", "CL", "UY", "PY", "BO", "ZA", "BR", "NA", "BW", "ZW", "LS", "SZ": .south
        case "SG", "MY", "ID", "TH", "PH", "VN", "KH", "LA", "MM", "LK", "MV", "BN", "NG", "GH", "KE", "CR", "PA", "DO", "PR", "JM", "CU", "CO", "EC", "VE": .tropics
        default: .north
        }
    }

    /// Today's and the days after it. What was already said for today stands; the rest follow what is known now.
    public func plan(from day: Day, days: Int, keeping kept: DailyPick? = nil) -> [DailyPick] {
        var picks: [DailyPick] = [], used = recent
        for offset in 0..<days {
            let next = day.adding(offset)
            let pick = offset == 0 && kept?.day == day && kept.flatMap { catalog.recipe($0.recipe) } != nil ? kept : pick(for: next, leaving: used)
            guard let pick else { continue }
            picks.append(pick)
            if let cocktail = catalog.recipe(pick.recipe)?.cocktailID { used.insert(cocktail) }
        }
        return picks
    }

    func pick(for day: Day, leaving used: Set<String>) -> DailyPick? {
        let fresh = drinks.filter { !used.contains($0.recipe.cocktailID) }
        let pool = fresh.isEmpty ? drinks : fresh
        guard !pool.isEmpty else { return nil }
        for reason in reasons(for: day, in: pool) {
            let fitting = pool.filter { fits($0, reason) }
            guard fitting.count >= 1 else { continue }
            // What can be made tonight comes before what only suits the day.
            let ready = fitting.filter(\.canMake)
            let list = (ready.count >= 3 ? ready : fitting).prefix(20)
            let drink = list[list.startIndex + Self.mix(day.number) % list.count]
            if case .oneShort = reason, let missing = drink.missing.first { return DailyPick(day: day, recipe: drink.id, reason: .oneShort(missing.id)) }
            if case .like = reason, let cousin = cousin(of: drink.recipe) { return DailyPick(day: day, recipe: drink.id, reason: .like(cousin.id)) }
            return DailyPick(day: day, recipe: drink.id, reason: reason)
        }
        return DailyPick(day: day, recipe: pool[Self.mix(day.number) % min(40, pool.count)].id, reason: .known)
    }

    /// What there is to say on a day, the most telling first. The everyday ones take turns.
    func reasons(for day: Day, in pool: [DrinkSummary]) -> [DailyReason] {
        var first: [DailyReason] = []
        switch (day.month, day.day) {
        case (12, 31): first.append(.yearEnd)
        case (1, 1): first.append(.newYear)
        case (12, 24), (12, 25): first.append(.christmas)
        default: break
        }
        if let last, last.day == day.adding(-1), last.abv >= 0.24 { first.append(.lighter) }
        var turns: [DailyReason] = []
        switch day.weekday {
        case 6: turns.append(.friday)
        case 7, 1: turns.append(.weekend)
        case 2: turns.append(.monday)
        default: break
        }
        let shift = climate == .south ? 6 : 0, month = (day.month + shift - 1) % 12 + 1
        if climate == .tropics || (6...8).contains(month) { turns.append(.summer) }
        if climate != .tropics, month == 12 || month <= 2 { turns += [.winterHot, .winter] }
        if pool.contains(where: \.canMake) { turns.append(.atHome) }
        if pool.contains(where: { $0.neededCount == 1 && $0.missing.count == 1 }) { turns.append(.oneShort("")) }
        if !liked.isEmpty { turns.append(.like("")) }
        turns.append(.known)
        let start = day.number % turns.count
        return first + turns[start...] + turns[..<start]
    }

    private func fits(_ drink: DrinkSummary, _ reason: DailyReason) -> Bool {
        let recipe = drink.recipe, flavors = Set(recipe.flavors), hot = recipe.ice == .hot
        switch reason {
        case .yearEnd: return flavors.contains(.fizzy) && !hot
        case .newYear: return flavors.contains(.refreshing) && !hot
        case .christmas: return hot || (flavors.contains(.creamy) && recipe.occasions.contains(.winter))
        case .friday: return recipe.occasions.contains(.party)
        case .weekend: return recipe.difficulty > 1
        case .monday: return flavors.contains(.light) || (drink.strength.isKnown && drink.strength.abv < 0.12)
        case .summer: return recipe.occasions.contains(.summer) && flavors.contains(.refreshing) && !hot
        case .winterHot: return hot
        case .winter: return recipe.occasions.contains(.winter) && !hot
        case .atHome: return drink.canMake
        case .oneShort: return drink.missing.count == 1 && drink.neededCount == 1
        case .lighter: return !recipe.isNonAlcoholic && drink.strength.isKnown && drink.strength.abv < 0.13
        case .like: return cousin(of: recipe) != nil
        case .known: return Catalog.famousRank(of: recipe.cocktailID) != nil
        }
    }

    /// A drink the reader kept that this one tastes like: the same base, or two flavours in common.
    private func cousin(of recipe: Recipe) -> Recipe? {
        liked.first { kept in
            guard kept.cocktailID != recipe.cocktailID else { return false }
            let shared = Set(kept.flavors).intersection(recipe.flavors).count
            return shared >= 3 || (shared >= 2 && kept.base != nil && kept.base == recipe.base)
        }
    }

    /// Neighbouring days land far apart.
    private static func mix(_ number: Int) -> Int { Int((UInt64(bitPattern: Int64(number)) &* 0x9E37_79B9_7F4A_7C15) >> 33) }
}

/// What one day left behind: the drink that was poured, or better, the one that was drunk.
public struct DayMark: Hashable, Sendable {
    public let day: Day
    /// The drink's name when it was kept, for one that is no longer in the catalog.
    public let title: String
    public let recipe: Recipe?
    /// The colours of what was in the glass, top first.
    public let colors: [String]
    /// It is in the journal, so it was really made.
    public let isDrunk: Bool
    /// Made for friends on an evening. Who drank it is not known, so nothing says that the reader did.
    public let isServed: Bool
    /// What was written down about it, for one in the journal.
    public let note: UUID?

    public init(day: Day, title: String, recipe: Recipe?, colors: [String], isDrunk: Bool, isServed: Bool = false, note: UUID? = nil) {
        (self.day, self.title, self.recipe, self.colors, self.isDrunk, self.isServed, self.note) = (day, title, recipe, colors, isDrunk, isServed, note)
    }
}
