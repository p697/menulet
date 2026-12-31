import Catalog
import Engine
import Foundation

// Plain view models shared by screens. The app maps its stored data into these;
// screens never touch persistence directly.

/// Something the user has at home.
public struct CabinetEntry: Identifiable, Hashable, Sendable {
    public var id: IngredientID { ingredient.id }
    public var ingredient: Ingredient
    /// Recognised or chosen product, e.g. "孟买蓝宝石".
    public var brand: String?
    public var product: Product?
    /// Individual brands for the shelf; the parent entry still represents one recipe ingredient.
    public var bottles: [CabinetBottle]
    public var isRunningLow: Bool
    public var addedAt: Date

    public init(ingredient: Ingredient, brand: String? = nil, isRunningLow: Bool = false, addedAt: Date = .now,
                product: Product? = nil, bottles: [CabinetBottle] = []) {
        self.ingredient = ingredient
        self.brand = brand
        self.product = product
        self.bottles = bottles
        self.isRunningLow = isRunningLow
        self.addedAt = addedAt
    }

    public var displayName: String {
        if bottles.count > 1 { return ingredient.name }
        return product?.brand ?? brand.flatMap { $0.isEmpty ? nil : $0 } ?? ingredient.name
    }
    public var shelfID: String { ingredient.id.rawValue + "|" + (brand ?? "").lowercased() }
    public var shelfEntries: [CabinetEntry] {
        guard !bottles.isEmpty else { return [self] }
        return bottles.map {
            CabinetEntry(ingredient: ingredient, brand: $0.brand, isRunningLow: $0.isRunningLow,
                         addedAt: addedAt, product: $0.product)
        }
    }
}

public struct CabinetBottle: Hashable, Sendable {
    public var brand: String?
    public var product: Product?
    public var isRunningLow: Bool

    public init(brand: String?, product: Product?, isRunningLow: Bool) {
        self.brand = brand
        self.product = product
        self.isRunningLow = isRunningLow
    }
}

/// Something the user plans to buy.
public struct ShoppingEntry: Identifiable, Hashable, Sendable {
    public var id: IngredientID { ingredient.id }
    public var ingredient: Ingredient
    private var savedReason: ShoppingReason?
    /// Resolved when read, so a language change does not require a database write or reload.
    public var reason: String? {
        get { savedReason?.text }
        set { savedReason = newValue.map(ShoppingReason.custom) }
    }
    public var storedReason: String? { savedReason?.stored }
    public var addedAt: Date

    public init(ingredient: Ingredient, reason: String? = nil, addedAt: Date = .now) {
        self.ingredient = ingredient
        savedReason = reason.map { ShoppingReason(stored: $0) }
        self.addedAt = addedAt
    }
}

/// One drink the user made and wrote down.
public struct LogEntry: Identifiable, Hashable, Sendable {
    public var id: UUID
    /// Nil for drinks not in the catalog (free-form entries).
    public var recipeID: String?
    public var title: String
    public var date: Date
    /// 0 = not rated, 1–5.
    public var rating: Int
    public var note: String
    private var savedTags: [JournalTag]
    public var tags: [String] {
        get { savedTags.map(\.text) }
        set { savedTags = newValue.map(JournalTag.custom) }
    }
    /// Editing must carry identity, not the label currently displayed.
    public var storedTags: [String] { savedTags.map(\.stored) }
    /// JPEG data of the user's own photo, if any.
    public var photo: Data?
    public var snapshot: RecipeSnapshot?

    public init(id: UUID = UUID(), recipeID: String?, title: String, date: Date, rating: Int = 0, note: String = "", tags: [String] = [], photo: Data? = nil, snapshot: RecipeSnapshot? = nil) {
        self.id = id
        self.recipeID = recipeID
        self.title = title
        self.date = date
        self.rating = rating
        self.note = note
        savedTags = tags.map { JournalTag(stored: $0) }
        self.photo = photo
        self.snapshot = snapshot
    }

    /// The drink as poured, even if the editable recipe has changed or disappeared.
    public func recordedRecipe(in catalog: Catalog) -> Recipe? {
        snapshot?.recipe ?? recipeID.flatMap(catalog.recipe)
    }
}

/// Editable fields while logging a drink.
public struct LogDraft: Hashable, Sendable {
    public var rating: Int
    public var note: String
    public var tags: [String]
    public var date: Date
    public var photo: Data?
    public var snapshot: RecipeSnapshot?
    /// Keep what 尝一口 changed as the user's own version, made from then on.
    public var keepsTweaks: Bool

    public init(rating: Int = 0, note: String = "", tags: [String] = [], date: Date = .now, photo: Data? = nil, snapshot: RecipeSnapshot? = nil,
                keepsTweaks: Bool = false) {
        self.rating = rating
        self.note = note
        self.tags = tags.map { JournalTag(stored: $0).stored }
        self.date = date
        self.photo = photo
        self.snapshot = snapshot
        self.keepsTweaks = keepsTweaks
    }

    /// Quick taste notes offered as one-tap tags.
    public static var suggestedTags: [String] { JournalTag.suggested }
    /// Once 尝一口 has sweetened or soured the drink, that it wants more of either is no longer the question.
    public static func suggestedTags(adjusted: Bool) -> [String] {
        let settled = adjusted ? [JournalTag.preset(.sweeter), .preset(.moreSour)].map(\.stored) : []
        return suggestedTags.filter { !settled.contains($0) }
    }
}

/// A bottle found by label scanning or in an imported list, awaiting the user's confirmation.
public struct ScanCandidate: Identifiable, Hashable, Sendable {
    /// Unique within one review: the ingredient for a label scan, which reads each once; per bottle elsewhere, since a
    /// photo or a list may hold two gins.
    public var id: String
    /// Nil when the bottle was read but not what it is: the user picks a category before it can go in.
    public var ingredient: Ingredient?
    public var brand: String?
    /// Matching evidence. Photo reviews keep label text internal; list imports may show the original line.
    public var evidence: String
    public var alreadyOwned: Bool
    /// The reading is unsure: the review says so and asks for a look.
    public var needsReview: Bool

    public init(id: String? = nil, ingredient: Ingredient?, brand: String?, evidence: String, alreadyOwned: Bool,
                needsReview: Bool = false) {
        self.id = id ?? ingredient?.id.rawValue ?? evidence
        self.ingredient = ingredient
        self.brand = brand
        self.evidence = evidence
        self.alreadyOwned = alreadyOwned
        self.needsReview = needsReview
    }
}
