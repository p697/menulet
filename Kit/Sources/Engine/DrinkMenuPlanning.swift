import Catalog

public extension DrinkMenu {
    /// Event materials are explicit: sugar, water and ice are not silently borrowed from a home pantry.
    var pantry: Pantry { Pantry(owned: ingredientIDs, includesStaples: false) }

    func candidates(in catalog: Catalog) -> [DrinkSummary] {
        let catalog = self.catalog(merging: catalog)
        let builder = MenuBuilder(catalog: catalog)
        let menu = builder.menu(for: pantry, includesNonAlcoholic: true)
        var seen = Set<String>()
        let preferred = usesIngredients ? menu.ready + menu.almost + menu.all : menu.all
        let best = preferred.filter { seen.insert($0.recipe.cocktailID).inserted }
        let selected = Set(best.map(\.id))
        let personal = catalog.recipes.filter { $0.isPersonal && !selected.contains($0.id) }
            .map { builder.summary(for: $0, pantry: pantry) }
        return (best + personal).sorted {
            if usesIngredients && $0.neededCount != $1.neededCount { return $0.neededCount < $1.neededCount }
            if $0.usesSubstitute != $1.usesSubstitute { return !$0.usesSubstitute }
            return $0.recipe.name.localizedStandardCompare($1.recipe.name) == .orderedAscending
        }
    }
}

public extension DrinkMenu.Drink {
    /// Custom alcoholic ingredients without an ABV are unknown, not a promise of an alcohol-free drink.
    func strength(in catalog: Catalog) -> Strength? {
        let catalog = snapshot.catalog(merging: catalog)
        for item in snapshot.recipe.items {
            guard let ingredient = catalog[item.ingredient] else { return nil }
            if [.spirit, .liqueur, .wine, .bitters].contains(ingredient.kind),
               !catalog.lineage(of: ingredient.id).contains(where: { catalog[$0]?.abv != nil }) { return nil }
        }
        return StrengthEstimator(catalog: catalog).estimate(snapshot.recipe)
    }

    func composition(in catalog: Catalog, measures: Bool = false) -> String {
        let catalog = snapshot.catalog(merging: catalog)
        return snapshot.recipe.items.map { item in
            let name = catalog[item.ingredient]?.name ?? item.ingredient.rawValue
            return measures ? name + " " + Serving.text(for: item.amount) : name
        }.joined(separator: " · ")
    }
}
