import Catalog
import Engine
import Foundation

/// One evening with friends, from the menu to the last glass. Kept on this device until it is put away.
public struct PartyNight: Codable, Equatable, Sendable {
    public enum Stage: String, Codable, Sendable, CaseIterable { case menu, ordering, bar, closing }

    public struct Order: Codable, Equatable, Identifiable, Sendable {
        public var id = UUID()
        public let guest: String
        public let drink: UUID
    }

    public var menu: DrinkMenu
    public var stage = Stage.menu
    public private(set) var orders: [Order] = []
    /// Drinks already handed over.
    public var made: Set<UUID> = []

    /// When it was last planned, handed round or ordered from. Evenings begun before this was kept know only their menu.
    public private(set) var held: Date?

    public init(menu: DrinkMenu, now: Date = .now) { (self.menu, held) = (menu, now) }

    /// The day it belongs to: the one its host wrote on the menu, if that is still to come.
    public var date: Date {
        let held = held ?? menu.createdAt
        return menu.date.map { max($0, held) } ?? held
    }

    /// An evening goes on past midnight. By six nobody is still sitting there, and it is not tonight any more.
    public func isOver(now: Date = .now, calendar: Calendar = .current) -> Bool {
        let early = DateComponents(hour: -6)
        guard let night = calendar.date(byAdding: early, to: date), let present = calendar.date(byAdding: early, to: now) else { return false }
        return calendar.startOfDay(for: night) < calendar.startOfDay(for: present)
    }

    /// What it goes by once it is over.
    public var name: String {
        menu.isUnnamed ? L10n.date(Calendar.current.date(byAdding: .hour, value: -6, to: date) ?? date, template: "MMMMd") : menu.displayTitle
    }

    /// Planned again. Once somebody has ordered, looking through it does not make it another evening.
    public mutating func plan(now: Date = .now) { if orders.isEmpty { held = now } }

    /// Hands the menu to the first friend, or goes back to the drinks already asked for.
    public mutating func invite(now: Date = .now) {
        plan(now: now)
        stage = orders.isEmpty ? .ordering : .bar
    }

    public mutating func order(_ drink: DrinkMenu.Drink, for guest: String, now: Date = .now) {
        held = now
        let name = String(guest.trimmingCharacters(in: .whitespacesAndNewlines).prefix(20))
        orders.append(Order(guest: name.isEmpty ? L10n.tr("{0} 号朋友", orders.count + 1) : name, drink: drink.id))
        // Another round of something already served.
        made.remove(drink.id)
    }

    public mutating func cancel(_ order: Order) { orders.removeAll { $0.id == order.id } }

    /// A drink taken off the menu takes its orders with it.
    public mutating func reconcile() {
        let drinks = Set(menu.drinks.map(\.id))
        orders.removeAll { !drinks.contains($0.drink) }
        made.formIntersection(drinks)
    }

    /// Everyone who ordered, once each.
    public var guests: [String] {
        var seen = Set<String>()
        return orders.map(\.guest).filter { seen.insert($0).inserted }
    }

    public struct Round: Identifiable, Sendable {
        public let drink: DrinkMenu.Drink
        public let name: String
        public let orders: [Order]
        public var id: UUID { drink.id }
        public var count: Int { orders.count }
        public var snapshot: RecipeSnapshot {
            var snapshot = drink.snapshot
            snapshot.servings = orders.count
            return snapshot
        }
    }

    /// The same drinks together, the light ones first.
    public func rounds(in catalog: Catalog) -> [Round] {
        let estimator = StrengthEstimator(catalog: menu.catalog(merging: catalog))
        let byDrink = Dictionary(grouping: orders, by: \.drink)
        return menu.drinks.enumerated().compactMap { place, drink in
            byDrink[drink.id].map { (place, estimator.estimate(drink.snapshot.recipe).abv, Round(drink: drink, name: menu.drinkName(drink), orders: $0)) }
        }
        .sorted { ($0.1, $0.0) < ($1.1, $1.0) }.map(\.2)
    }

    /// What was really made: everything ordered, unless the host kept track.
    public func served(in catalog: Catalog) -> [Round] {
        let rounds = rounds(in: catalog)
        return made.isEmpty ? rounds : rounds.filter { made.contains($0.id) }
    }

    /// Who had what of it, once each, for the menu that is kept.
    public func had(in catalog: Catalog) -> [String: [String]] {
        Dictionary(uniqueKeysWithValues: served(in: catalog).map { round in
            var seen = Set<String>()
            return (round.id.uuidString, round.orders.map(\.guest).filter { seen.insert($0).inserted })
        })
    }

    public struct Supply: Identifiable, Sendable {
        public struct Key: Hashable, Sendable {
            public let ingredient: IngredientID
            public let unit: AmountUnit
        }
        public let id: Key
        public let name: String
        var value: Double
        var amount: Amount { Amount(value, id.unit) }
    }

    /// Everything the rounds need. Summed before rounding to the reader's unit; a dash and a millilitre never become one
    /// quantity. Garnishes and other optional lines are left to the recipe.
    static func supplies(for rounds: [Round], catalog: Catalog) -> [Supply] {
        var supplies: [Supply] = [], places: [Supply.Key: Int] = [:]
        for round in rounds {
            let saved = Dictionary(round.drink.snapshot.ingredients.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            for line in round.drink.snapshot.recipe.items where !line.optional {
                let key = Supply.Key(ingredient: line.ingredient, unit: line.amount.unit), value = line.amount.value * Double(round.count)
                if let place = places[key] { supplies[place].value += value; continue }
                places[key] = supplies.count
                supplies.append(Supply(id: key, name: saved[line.ingredient]?.name ?? catalog[line.ingredient]?.name ?? line.ingredient.rawValue, value: value))
            }
        }
        return supplies
    }
}

extension DrinkMenu {
    func drinkName(_ drink: Drink) -> String {
        let name = designOptions.text[drink.id.uuidString]?.name
        return name.flatMap { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0 } ?? drink.snapshot.recipe.name
    }
}
