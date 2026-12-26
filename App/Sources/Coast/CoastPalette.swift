import Catalog
import Engine
import Foundation
import Ink

/// Indexed once per visit. A finger move never scans the cabinet or catalogue.
struct CoastPalette {
    enum Item: Hashable, Identifiable {
        case ice, leaves, sugarCube, sugarSpoon
        case drink(IngredientID)
        case garnish(Garnish)

        static func solid(_ key: String?) -> Self? {
            switch key {
            case "mintLeaves": .leaves
            case "sugarCube": .sugarCube
            case "sugarSpoon": .sugarSpoon
            default: nil
            }
        }

        var id: String {
            switch self {
            case .ice: "ice"
            case .leaves: "mintLeaves"
            case .sugarCube: "sugarCube"
            case .sugarSpoon: "sugarSpoon"
            case .drink(let id): id.rawValue
            case .garnish(let garnish): garnish.rawValue
            }
        }

        func label(_ catalog: Catalog) -> String {
            switch self {
            case .ice: CoastOrder.tr("加冰")
            case .leaves: CoastOrder.tr("薄荷叶")
            case .sugarCube: CoastOrder.tr("方糖")
            case .sugarSpoon: CoastOrder.tr("砂糖")
            case .drink(let id): catalog[id]?.name ?? id.rawValue
            case .garnish(let garnish): garnish.name
            }
        }

        @MainActor func illustration(_ catalog: Catalog) -> String? {
            switch self {
            case .ice: return "ice-bigCube"
            case .leaves, .sugarCube, .sugarSpoon: return "tool-" + id
            case .drink(let id): return CoastArt.ingredient(id, in: catalog)
            case .garnish(let garnish):
                return switch garnish {
                case .orangeSlice: "tool-orange"
                case .orangeTwist: "tool-twist"
                case .limeWheel: "tool-lime"
                case .limeWedge: "tool-wedge"
                case .lemonWheel: "tool-lemon"
                case .mint: "i15"
                case .cherry: "i16"
                case .coffeeBeans: "tool-beans"
                case .saltRim: "tool-salt"
                case .lemonTwist, .lemonWedge, .orangeWheel, .sugarRim, .olive, .onion, .candiedGinger, .pineapple, .berries,
                     .limeTwist, .grapefruitTwist, .grapefruitSlice: "tool-" + garnish.rawValue
                default: nil
                }
            }
        }
    }

    private static let usual: [IngredientID] = [
        "gin", "white_rum", "vodka", "tequila", "bourbon", "campari", "sweet_vermouth", "aperol",
        "triple_sec", "coffee_liqueur", "prosecco", "lemon_juice", "lime_juice", "orange_juice", "grapefruit_juice",
        "pineapple_juice", "cranberry_juice", "pea_tea", "soda_water", "tonic_water", "cola", "jasmine_tea",
        "espresso", "cream", "grenadine", "simple_syrup", "honey_syrup"
    ]
    let all: [Item]
    let pans: [Item]
    let shelves: [CoastSession.Shelf: [Item]]
    let words: [Item: String]

    init(catalog: Catalog, owned: Set<IngredientID>) {
        var groups: [CoastSession.Shelf: [Item]] = [:]
        groups[.garnish] = CoastCup.decorations.map(Item.garnish)
        let solids: [Item] = [.leaves, .sugarCube, .sugarSpoon]
        groups[.flavor] = solids
        let preferred = Dictionary(uniqueKeysWithValues: Self.usual.enumerated().map { ($1, $0) })
        let ingredients = catalog.ingredients.values.filter(CoastCup.accepts).sorted {
            let a = preferred[$0.id] ?? .max
            let b = preferred[$1.id] ?? .max
            return a == b ? $0.id < $1.id : a < b
        }
        var index = [Item: String]()
        for ingredient in ingredients {
            let section: CoastSession.Shelf = switch ingredient.kind {
            case .spirit, .liqueur, .wine: .spirits
            case .juice: .juice
            case .soda, .tea, .dairy, .pantry: .mixers
            default: .flavor
            }
            let item = Item.drink(ingredient.id)
            groups[section, default: []].append(item)
            if owned.contains(ingredient.id) { groups[.cabinet, default: []].append(item) }
            index[item] = L10n.searchKey(ingredient.searchNames.joined(separator: " "))
        }
        for item in solids {
            let id: IngredientID = item == .leaves ? "mint" : "sugar"
            index[item] = L10n.searchKey(([item.label(catalog)] + (catalog[id]?.searchNames ?? [])).joined(separator: " "))
            if owned.contains(id) { groups[.cabinet, default: []].append(item) }
        }
        for item in groups[.garnish] ?? [] { index[item] = L10n.searchKey(item.label(catalog)) }
        self.all = ingredients.map { .drink($0.id) } + solids + (groups[.garnish] ?? [])
        // Column pairs keep the three Negroni ingredients and the first
        // alcohol-free experiment within a thumb's reach, even on a small phone.
        let first: [IngredientID] = [
            "lime_juice", "lemon_juice", "simple_syrup", "gin", "pea_tea", "campari",
            "soda_water", "sweet_vermouth", "angostura_bitters", "orange_juice",
            "triple_sec", "vodka", "pineapple_juice", "white_rum"
        ]
        let featured = Set(first)
        let rest = ingredients.lazy.map(\.id).filter { !featured.contains($0) }
        self.pans = first.filter { index[.drink($0)] != nil }.map(Item.drink) + rest.map(Item.drink) + solids
        self.shelves = groups
        self.words = index
    }

    func tray(for order: CoastOrder?, practice: CoastPractice?, letter: CoastLetter?, draft: CoastSession.Draft) -> [Item] {
        var items: [Item] = []
        func put(_ item: Item) {
            guard !items.contains(item), items.count < 15 else { return }
            items.append(item)
        }
        if let letter {
            for key in letter.tray {
                if let garnish = Garnish(rawValue: key) { put(.garnish(garnish)) }
                else { put(.drink(IngredientID(key))) }
            }
        } else if let steps = order?.steps ?? practice?.steps {
            for step in steps {
                if let solid = Item.solid(step.key) { put(solid) }
                else if step.ml != nil { put(.drink(IngredientID(step.key))) }
                else if let ornament = Garnish(rawValue: step.key) { put(.garnish(ornament)) }
            }
            if let start = order?.start { put(.drink(IngredientID(start.key))) }
            // Returning guests leave a little more to discover. In memory mode the
            // shelf stops spelling out the recipe and includes plausible alternatives.
            if draft.blind {
                for id in Self.usual.prefix(7) { put(.drink(id)) }
                items.sort { $0.id < $1.id }
            }
        } else {
            // In freestyle the tray stays put, even when the first pour is the fifth bottle.
            // An imported glass keeps all of its own ingredients at hand.
            if draft.template != nil {
                if draft.cup.mint != nil { put(.leaves) }
                if let item = Item.solid(draft.cup.sugar?.key) { put(item) }
                for row in draft.cup.measures { put(.drink(row.id)) }
            }
            if items.isEmpty {
                // Put the touch-first free set on the first four-slot page.
                put(.drink("lemon_juice"))
                put(.drink("soda_water"))
                put(.garnish(.mint))
                for id: IngredientID in ["pea_tea", "orange_juice", "grenadine",
                                         "gin", "campari", "sweet_vermouth", "tonic_water"] { put(.drink(id)) }
                put(.garnish(.limeWheel))
                put(.sugarCube)
                put(.drink("angostura_bitters"))
                put(.drink("bourbon"))
                put(.garnish(.orangeTwist))
            }
        }
        if order == nil && letter == nil { put(.leaves) }
        for item: Item in [.drink("lemon_juice"), .drink("soda_water"), .garnish(.mint), .drink("orange_juice"),
                           .drink("grenadine"), .drink("gin"), .drink("tonic_water"), .garnish(.limeWheel),
                           .drink("white_rum"), .drink("simple_syrup")] {
            put(item)
        }
        return items
    }
}
