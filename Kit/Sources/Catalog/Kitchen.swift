import Foundation

/// What most kitchens already have that opens up drinks: citrus, sugar, a carton of juice, a can of soda.
/// 翻翻冰箱 offers these before any purchase, and a next buy that is one of them comes from the grocery store.
public enum Kitchen {
    /// Laid out the way the fridge draws them, four to a shelf: fresh things, then cartons and the pantry, then cans.
    /// Outside East Asia, an American kitchen; in East Asia, the corner store's drinks stand in for cranberry juice,
    /// tonic and ginger ale. All are catalog ids.
    public static func items(region: String? = Market.region) -> [IngredientID] {
        Market.isEastAsia(region) ? eastAsia : elsewhere
    }

    private static let elsewhere: [IngredientID] = [
        "lemon", "lime", "mint", "sugar",
        "orange_juice", "cranberry_juice", "pineapple_juice", "honey",
        "soda_water", "cola", "tonic_water", "ginger_ale",
    ]

    private static let eastAsia: [IngredientID] = [
        "lemon", "lime", "mint", "sugar",
        "orange_juice", "pineapple_juice", "green_tea", "honey",
        "soda_water", "cola", "lemon_lime_soda", "tonic_water",
    ]
}

extension Catalog {
    /// Whether `id` is something from the kitchen list, or what one of them gives you (lemon juice from lemons):
    /// bought at the grocery store rather than the liquor store.
    public func isKitchenStaple(_ id: IngredientID, region: String? = Market.region) -> Bool {
        Kitchen.items(region: region).contains { $0 == id || self[$0]?.provides.contains(id) == true }
    }
}
