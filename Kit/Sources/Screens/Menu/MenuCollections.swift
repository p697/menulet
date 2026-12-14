import Catalog
import Engine

/// A themed shelf of the menu. Membership is a rule over recipe facts, never a list of ids (the reader's favourites
/// aside), so collections grow and shrink with the catalog on their own. A shelf shows at most `limit` drinks,
/// closest to makeable first, so a title like "新手入门" stays true however big the catalog gets.
public struct MenuCollection: Identifiable, Sendable {
    public let id: String
    private let sourceTitle: String
    public var title: String { L10n.tr(sourceTitle) }
    public let english: String
    /// One line in the bartender's voice, shown on the collection's own page. It must stay true for every member.
    private let sourceNote: String
    public var note: String { L10n.tr(sourceNote) }
    /// The collection's own watercolour (an illustration colour, not a theme colour), so a row of covers
    /// reads as a palette chosen on purpose rather than whatever liquid happens to stand in front.
    /// Saturated on purpose: the night wash keeps only about a fifth of it, and pale tints turn to grey there.
    let wash: String
    /// A shelf whose words only fit drinks with alcohol ("微醺", a first pour, a round for friends) leaves alcohol-free
    /// drinks out, even when the menu shows them.
    private let withAlcoholOnly: Bool
    /// Lists every member, past `limit` and alcohol-free drinks kept off the menu too: the reader's favourites and the
    /// alcohol-free drinks are the way to all of them, not a short list to start from.
    let listsEveryDrink: Bool
    private let rule: @Sendable (DrinkSummary, Catalog) -> Bool

    init(id: String, title: String, english: String, note: String, wash: String, withAlcoholOnly: Bool = false,
         listsEveryDrink: Bool = false, rule: @escaping @Sendable (DrinkSummary, Catalog) -> Bool) {
        self.id = id
        self.sourceTitle = title
        self.english = english
        self.sourceNote = note
        self.wash = wash
        self.withAlcoholOnly = withAlcoholOnly
        self.listsEveryDrink = listsEveryDrink
        self.rule = rule
    }

    public func contains(_ drink: DrinkSummary, in catalog: Catalog) -> Bool {
        if withAlcoholOnly && drink.recipe.isNonAlcoholic { return false }
        return rule(drink, catalog)
    }

    /// A collection with fewer drinks than this is hidden rather than shown half empty.
    public static let minimumCount = 3
    /// A collection is a short list to start from, not a second menu.
    public static let limit = 8

    /// Cover order, which follows the system region (`Market`): the corner-store shelf was written for East Asian
    /// shelves, so elsewhere it comes last and the classics lead. Neighbouring washes differ in hue.
    public static func all(eastAsia: Bool = Market.isEastAsia) -> [MenuCollection] {
        eastAsia ? [starter, cornerStore, party, house, classics, gentle, afterDinner, winter, alcoholFree]
            : [starter, classics, party, gentle, afterDinner, house, winter, cornerStore, alcoholFree]
    }

    /// The drinks the reader hearted, by drink: a favourite version stands for its drink.
    static func favorites(_ cocktailIDs: Set<String>) -> MenuCollection {
        MenuCollection(id: favoritesID, title: "我的收藏", english: "Favorites", note: "收藏过的酒都在这儿，想喝了随时来翻。",
                       wash: "#8B62C6", listsEveryDrink: true) { drink, _ in
            cocktailIDs.contains(drink.recipe.cocktailID)
        }
    }

    public static let favoritesID = "favorites"

    public static let starter = MenuCollection(
        id: "starter", title: "新手入门", english: "First pours", note: "三样材料以内，倒进杯里就成。", wash: "#7CC242",
        withAlcoholOnly: true
    ) { drink, _ in
        drink.recipe.difficulty == 1 && drink.recipe.method == .build && drink.recipe.essentials.count <= 3
    }

    public static let cornerStore = MenuCollection(
        id: "corner-store", title: "便利店调酒", english: "Corner store", note: "除了基酒，别的楼下便利店都买得到。", wash: "#3FA7C9",
        withAlcoholOnly: true
    ) { drink, catalog in
        drink.recipe.isCornerStoreFriendly(in: catalog)
    }

    public static let house = MenuCollection(
        id: "house", title: "小酒单特调", english: "House specials", note: "小酒单自己写的配方，别处喝不到。", wash: "#E07A8F"
    ) { drink, _ in
        drink.recipe.source == .original
    }

    public static let classics = MenuCollection(
        id: "classics", title: "经典必会", english: "The classics", note: "国际调酒师协会认定的经典，先从这几杯练起。", wash: "#D9962B"
    ) { drink, _ in
        drink.recipe.source == .iba && drink.recipe.difficulty <= 2
    }

    public static let gentle = MenuCollection(
        id: "gentle", title: "低度微醺", english: "Low & light", note: "酒精度不到 10%，适合慢慢喝。", wash: "#EBCB3A",
        withAlcoholOnly: true
    ) { drink, _ in
        // The rounded figure printed on the menu, so a drink shown as "10%" is never called "under 10%".
        drink.strength.isKnown && drink.strength.percent < 10
    }

    public static let party = MenuCollection(
        id: "party", title: "朋友来了", english: "For a crowd", note: "好做也好分，一次多调几杯也不慌。", wash: "#C8364A",
        withAlcoholOnly: true
    ) { drink, _ in
        // "好做" holds only for easy drinks you pour or blend; shaken and muddled party drinks stay off this shelf.
        drink.recipe.occasions.contains(.party) && drink.recipe.difficulty == 1 && [.build, .blend].contains(drink.recipe.method)
    }

    public static let afterDinner = MenuCollection(
        id: "after-dinner", title: "餐后一杯", english: "After dinner", note: "吃饱了，来一杯甜一点或浓一点的。", wash: "#4F5BA6"
    ) { drink, _ in
        drink.recipe.flavors.contains(.coffee) || drink.recipe.occasions.contains(.afterDinner)
    }

    public static let alcoholFree = MenuCollection(
        id: "alcohol-free", title: "无酒精也好喝", english: "Zero-proof", note: "一滴酒都不放，味道一点不少。", wash: "#4DB88A",
        listsEveryDrink: true
    ) { drink, _ in
        drink.strength.confirmsAlcoholFree(drink.recipe)
    }

    // Not called "热饮": the catalog has no notion of a hot serve, and most winter drinks are on ice.
    public static let winter = MenuCollection(
        id: "winter", title: "冬夜小酌", english: "Winter nights", note: "天冷了，来一杯厚一点、暖一点的。", wash: "#C9732E"
    ) { drink, _ in
        drink.recipe.occasions.contains(.winter)
    }
}

extension Recipe {
    /// What actually has to be bought: optional garnishes and kitchen staples (water, ice) don't count.
    var essentials: [RecipeItem] {
        items.filter { !$0.optional && !Pantry.staples.contains($0.ingredient) }
    }

    /// Every essential is either a spirit or sold in an ordinary Chinese convenience store.
    func isCornerStoreFriendly(in catalog: Catalog) -> Bool {
        essentials.allSatisfy { item in
            guard let ingredient = catalog[item.ingredient] else { return false }
            return ingredient.convenienceStore || ingredient.kind == .spirit || item.ingredient == base
        }
    }
}
