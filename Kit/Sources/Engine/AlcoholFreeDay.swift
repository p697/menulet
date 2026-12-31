import Catalog

extension DailyDrink {
    /// The day's drink for somebody who wants it without alcohol. There are only a couple of dozen, so what was merely shown counts as
    /// had as well, or the same few would come round every week. `drinks` may hold any; those with alcohol are left out.
    /// `had` is what was poured or drunk on earlier days.
    public static func withoutAlcohol(catalog: Catalog, drinks: [DrinkSummary], climate: Climate = Self.climate(), shown: [DailyPick], had: [(day: Day, cocktail: String)],
                                      liked: [Recipe] = [], today: Day) -> DailyDrink {
        let few = drinks.filter(\.recipe.isNonAlcoholic)
        let names = Set(few.map(\.recipe.cocktailID))
        var last: [String: Day] = [:]
        for pick in shown where pick.day < today {
            if let id = catalog.recipe(pick.recipe)?.cocktailID, names.contains(id) { last[id] = max(last[id] ?? pick.day, pick.day) }
        }
        for one in had where one.day < today && names.contains(one.cocktail) { last[one.cocktail] = max(last[one.cocktail] ?? one.day, one.day) }
        // A week is planned at once, and there has to be a choice on its last day too.
        let resting = last.sorted { ($0.value, $0.key) > ($1.value, $1.key) }.prefix(max(0, names.count - 9)).map(\.key)
        return DailyDrink(catalog: catalog, drinks: few, climate: climate, recent: Set(resting), liked: liked)
    }
}
