import Catalog
import Foundation

/// One round, held by an open menu. Leaving guest mode to make a drink keeps the order.
/// No addresses, profiles, network requests, or changes to saved menus are involved.
public struct HouseOrder: Equatable, Sendable {
    private var counts = [UUID: Int]()
    public init() {}

    public var total: Int { counts.values.reduce(0, +) }

    subscript(_ drink: DrinkMenu.Drink) -> Int {
        get { counts[drink.id, default: 0] }
        set {
            if newValue <= 0 {
                counts[drink.id] = nil
            } else {
                counts[drink.id] = min(newValue, 12)
            }
        }
    }

    /// Editing a menu after guests have ordered must not leave a deleted drink on the ticket.
    public mutating func reconcile(with menu: DrinkMenu) {
        guard !counts.isEmpty else { return }
        let visible = Set(menu.drinks.map(\.id))
        counts = counts.filter { visible.contains($0.key) }
    }

    struct Item: Sendable, Identifiable {
        let id: UUID
        let name: String
        let snapshot: RecipeSnapshot
    }

    struct Supply: Sendable, Identifiable {
        struct Key: Hashable, Sendable {
            let ingredient: IngredientID
            let unit: AmountUnit
        }
        let id: Key
        let name: String
        var value: Double
        var amount: Amount { Amount(value, id.unit) }
    }

    struct Ticket: Sendable {
        let items: [Item]
        let supplies: [Supply]
    }

    /// Called once on viewing the order. Sum *before* rounding to the reader's unit. A dash
    /// and a millilitre, or an exact measure and a top-up, never silently become one quantity.
    /// At most 100 menu entries × 100 recipe lines plus the per-drink snapshot index
    /// (at most 1,000 saved ingredients, one drink at a time), preserving first-use order.
    func ticket(for menu: DrinkMenu, catalog: Catalog) -> Ticket {
        var items: [Item] = []
        var supplies: [Supply] = []
        var positions = [Supply.Key: Int]()
        for drink in menu.drinks {
            let quantity = self[drink]
            guard quantity > 0 else { continue }
            var snapshot = drink.snapshot
            snapshot.servings = quantity
            items.append(Item(id: drink.id, name: menu.drinkName(drink), snapshot: snapshot))
            let saved = Dictionary(snapshot.ingredients.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            for line in snapshot.recipe.items where !line.optional {
                let key = Supply.Key(ingredient: line.ingredient, unit: line.amount.unit)
                let amount = line.amount.value * Double(quantity)
                if let index = positions[key] {
                    supplies[index].value += amount
                } else {
                    let name = saved[line.ingredient]?.name ?? catalog[line.ingredient]?.name ?? line.ingredient.rawValue
                    positions[key] = supplies.count
                    supplies.append(Supply(id: key, name: name, value: amount))
                }
            }
        }
        return Ticket(items: items, supplies: supplies)
    }
}

extension DrinkMenu {
    func drinkName(_ drink: Drink) -> String {
        let name = designOptions.text[drink.id.uuidString]?.name
        return name.flatMap { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0 } ?? drink.snapshot.recipe.name
    }
}
