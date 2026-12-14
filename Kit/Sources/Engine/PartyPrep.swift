import Catalog
import Foundation

/// The one local draft. Values are clamped when planning, including after decoding old or edited preferences.
public struct PartyDraft: Codable, Hashable, Sendable {
    public var date: Date
    public var guests: Int
    public var perGuest: Int
    public var recipeIDs: [String]
    public var alcoholFreeID: String?
    public var alcoholFreeGuests: Int
    public var checked: Set<String>

    public init(date: Date = .now, guests: Int = 4, perGuest: Int = 1, recipeIDs: [String] = [],
                alcoholFreeID: String? = nil, alcoholFreeGuests: Int = 0, checked: Set<String> = []) {
        self.date = date; self.guests = guests; self.perGuest = perGuest; self.recipeIDs = recipeIDs
        self.alcoholFreeID = alcoholFreeID; self.alcoholFreeGuests = alcoholFreeGuests; self.checked = checked
    }

    public static func read(_ data: Data) -> Self { (try? JSONDecoder().decode(Self.self, from: data)) ?? Self() }
    public var data: Data { (try? JSONEncoder().encode(self)) ?? Data() }
}

public enum PartyPrep {
    public struct Drink: Identifiable, Sendable {
        public var id: String { recipe.id }
        public let recipe: Recipe
        public let servings: Int
    }

    public struct Line: Identifiable, Sendable {
        public let id: String
        public let ingredient: Ingredient
        public let amount: Amount
        public let missing: Bool
        public let runningLow: Bool
        public let consumable: Bool
        public let substituted: Bool
        /// Sugar for homemade simple syrup uses grams; other lines use the catalog's Amount units.
        public let grams: Double?
        public var shouldBuy: Bool { missing || runningLow || consumable }
    }

    public struct Plan: Sendable {
        public let guests: Int
        public let perGuest: Int
        public let drinks: [Drink]
        public let ingredients: [Line]
        public let iceKG: Double
        public let icePounds: Int
        public let syrupWaterML: Double
        public var shopping: [Line] { ingredients.filter(\.shouldBuy) }
    }

    /// The total requested servings are distributed, including any remainder, without rounding every recipe up.
    /// The alcohol-free recipe is reserved for its explicitly chosen guests, who never enter the alcohol allocation.
    public static func plan(recipes: [Recipe], guests: Int, perGuest: Int, pantry: Pantry, catalog: Catalog,
                            alcoholFreeGuests: Int = 0, runningLow: Set<IngredientID> = []) -> Plan {
        let guests = min(max(guests, 1), 200), perGuest = min(max(perGuest, 1), 3)
        var seen = Set<String>()
        let unique = recipes.filter { seen.insert($0.cocktailID).inserted }
        let alcohol = Array(unique.filter { !$0.isNonAlcoholic }.prefix(3))
        // A saved preference may have outlived a custom ingredient edit.
        // Never reassign these guests to alcoholic servings if their drink is missing.
        let zero = unique.first { $0.isNonAlcoholic && catalog.isAlcoholFree($0.items) }
        let zeroGuests = min(max(alcoholFreeGuests, 0), guests)
        let total = (guests - zeroGuests) * perGuest
        var drinks = alcohol.enumerated().compactMap { index, recipe -> Drink? in
            let servings = total / alcohol.count + (index < total % alcohol.count ? 1 : 0)
            return servings > 0 ? Drink(recipe: recipe, servings: servings) : nil
        }
        if let zero, zeroGuests > 0 { drinks.append(Drink(recipe: zero, servings: zeroGuests * perGuest)) }
        let matcher = Matcher(catalog: catalog), index = Matcher(catalog: catalog).index(for: pantry)
        struct Need {
            var ingredient: Ingredient
            var amount: Double
            var unit: AmountUnit
            var missing: Bool
            var low: Bool
            var consumable: Bool
            var substituted: Bool
            var grams: Bool
        }
        var needs: [String: Need] = [:]
        var syrupWater = 0.0, ice = 0.0
        let fruits: [IngredientID: IngredientID] = ["lemon_juice": "lemon", "lime_juice": "lime", "orange_juice": "orange", "grapefruit_juice": "grapefruit"]
        for drink in drinks {
            let recipe = drink.recipe, count = Double(drink.servings)
            let mixingIce: Double = [.shake, .stir, .whipShake].contains(recipe.method) ? 0.18 : 0
            let servingIce: Double = recipe.ice == .none || recipe.ice == .hot ? 0 : recipe.ice == .crushed ? 0.25 : 0.16
            ice += (mixingIce + servingIce) * count * 1.2
            var preparation = recipe
            preparation.items += garnishItems(for: recipe, catalog: catalog)
            for line in matcher.match(preparation, index: index).lines {
                let original = line.item
                // Garnish requirements explicitly listed in a recipe are included, even if optional for matching.
                guard original.amount.value.isFinite, original.amount.value > 0, original.amount.value <= 10_000, let base = catalog[original.ingredient] else { continue }
                var ingredient = base, amount = original.amount.value * count, unit = original.amount.unit
                var missing = false, substitute = false, grams = false
                switch line.status {
                case .have(let owned): ingredient = catalog[owned] ?? base
                case .substitute(let owned, _):
                    // Use only quantity-preserving spirit/juice substitutions. Syrup and fruit conversions are explicit
                    // below; for other swaps retain the requested ingredient instead of silently using the wrong ratio.
                    if catalog[owned]?.kind == base.kind && [.spirit, .wine, .juice, .soda].contains(base.kind) {
                        ingredient = catalog[owned] ?? base; substitute = true
                    } else { missing = true }
                case .uncertain, .missing, .optionalMissing: missing = true
                }
                // Whole fruit and its juice share one shopping row. If bottled juice is already owned, keep the liquid
                // requirement; otherwise buy fruit using its conservative yield plus 20% headroom.
                if let fruitID = fruits[original.ingredient], let fruit = catalog[fruitID],
                   let yield = fruit.yieldML, yield.isFinite, yield > 0,
                   let ml = original.amount.millilitres,
                   !pantry.owned.contains(original.ingredient) {
                    ingredient = fruit; amount = ml * count * 1.2 / yield; unit = .piece
                    missing = !pantry.contains(fruitID); substitute = false
                } else if ingredient.yieldML != nil, unit == .piece || unit == .slice || unit == .wedge {
                    // Conservatively reserve one whole fruit per four slices or wedges.
                    if unit != .piece { amount /= 4 }
                    amount *= 1.2; unit = .piece
                } else if original.ingredient == "simple_syrup", !pantry.owned.contains("simple_syrup"),
                          let sugar = catalog["sugar"], let ml = original.amount.millilitres {
                    // 1:1 by mass syrup is about 1.24 g/ml. These are planning estimates, not a recipe rewrite.
                    ingredient = sugar; amount = ml * count * 0.62; unit = .ml; grams = true
                    syrupWater += amount; missing = !pantry.contains("sugar"); substitute = false
                } else if let ml = original.amount.millilitres, base.kind != .pantry {
                    amount = ml * count; unit = .ml
                }
                if ingredient.id == "sugar", !grams {
                    // Rounded kitchen planning measures: a teaspoon or a small cube is about four grams.
                    switch unit {
                    case .tsp, .barspoon, .cube, .piece: amount *= 4; grams = true; unit = .ml
                    default: break
                    }
                }
                let consumable = [.juice, .fruit, .herb, .soda, .dairy].contains(ingredient.kind)
                    || Batch.sparkling(ingredient.id, catalog: catalog) || grams
                let key = ingredient.id.rawValue + ":" + (grams ? "grams" : unit.rawValue)
                if var found = needs[key] {
                    found.amount += amount; found.missing = found.missing || missing
                    found.low = found.low || runningLow.contains(ingredient.id)
                    found.substituted = found.substituted || substitute
                    needs[key] = found
                } else {
                    needs[key] = Need(ingredient: ingredient, amount: amount, unit: unit, missing: missing,
                                      low: runningLow.contains(ingredient.id), consumable: consumable, substituted: substitute, grams: grams)
                }
            }
        }
        let rows = needs.sorted { $0.key < $1.key }.map { key, need in
            Line(id: key, ingredient: need.ingredient,
                 amount: Amount(need.unit == .piece ? need.amount.rounded(.up) : need.amount, need.unit),
                 missing: need.missing, runningLow: need.low, consumable: need.consumable, substituted: need.substituted,
                 grams: need.grams ? need.amount.rounded(.up) : nil)
        }
        let pounds = Int((ice * 2.20462).rounded(.up))
        // Whole common bags, even above one bag. This is ice for mixing/serving, not cooler storage.
        let bagged = pounds == 0 ? 0 : pounds <= 7 ? 7 : pounds <= 10 ? 10 : ((pounds + 19) / 20) * 20
        return Plan(guests: guests, perGuest: perGuest, drinks: drinks, ingredients: rows,
                    iceKG: (ice * 2).rounded(.up) / 2, icePounds: bagged, syrupWaterML: syrupWater)
    }

    /// The same fresh ingredient for a shopping list and a guide with a skipped garnish.
    public static func garnishItem(for garnish: Garnish) -> RecipeItem? {
        let pair: (IngredientID, Amount)? = switch garnish {
        case .lemonWheel, .lemonWedge, .lemonTwist: ("lemon", Amount(1, .slice))
        case .limeWheel, .limeWedge, .limeTwist: ("lime", Amount(1, .slice))
        case .orangeWheel, .orangeSlice, .orangeTwist: ("orange", Amount(1, .slice))
        case .grapefruitSlice, .grapefruitTwist: ("grapefruit", Amount(1, .slice))
        case .cherry: ("cocktail_cherry", Amount(1, .piece))
        case .olive: ("olives", Amount(1, .piece))
        case .mint: ("mint", Amount(1, .sprig))
        case .basil: ("basil", Amount(1, .sprig))
        case .coriander: ("cilantro", Amount(1, .sprig))
        case .chili: ("chili", Amount(1, .piece))
        case .passionFruit: ("passion_fruit", Amount(0.5, .piece))
        case .grapes: ("grapes", Amount(3, .piece))
        case .rosemary: ("rosemary", Amount(1, .sprig))
        case .cucumber: ("cucumber", Amount(1, .slice))
        case .strawberry: ("strawberry", Amount(1, .piece))
        case .pineapple: ("pineapple", Amount(1, .wedge))
        case .appleSlice: ("apple", Amount(1, .slice))
        case .lychee: ("lychee", Amount(1, .piece))
        case .cinnamon: ("cinnamon", Amount(1, .piece))
        case .nutmeg: ("nutmeg", Amount(1, .pinch))
        case .saltRim: ("salt", Amount(1, .pinch))
        case .sugarRim: ("sugar", Amount(1, .pinch))
        default: nil
        }
        return pair.map { RecipeItem($0.0, $0.1, optional: true) }
    }

    /// Explicit ingredient-list garnishes win. Decorations without a catalog ingredient remain written in the serving
    /// section; these grocery estimates add the common fruit and herbs that would otherwise be missed entirely.
    private static func garnishItems(for recipe: Recipe, catalog: Catalog) -> [RecipeItem] {
        var explicit = Set(recipe.items.map(\.ingredient))
        return recipe.garnish.compactMap { garnish in
            guard let item = garnishItem(for: garnish), catalog[item.ingredient] != nil,
                  explicit.insert(item.ingredient).inserted else { return nil }
            return item
        }
    }

}
