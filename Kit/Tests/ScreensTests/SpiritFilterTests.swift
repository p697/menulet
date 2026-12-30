import Catalog
import Engine
import Testing
@testable import Screens

struct SpiritFilterTests {
    let catalog = Catalog.shared

    private func spirit(_ id: String) -> DrinkFamily { DrinkFamily.of(catalog.recipe(id)!, in: catalog).spirit }

    @Test func baseSpiritFollowsTheIngredientLineage() {
        #expect(spirit("negroni") == .gin)
        #expect(spirit("manhattan") == .whiskey, "rye whiskey is a whiskey")
        #expect(spirit("margarita") == .agave)
        #expect(spirit("sidecar") == .brandy)
        // Flavoured and overproof bottles are not children of the plain spirit, but their drinks are still its drinks.
        #expect(spirit("porn_star_martini") == .vodka)
        #expect(spirit("nuclear_daiquiri") == .rum)
        // Everything without one of the six spirits as its base is 其他.
        #expect(spirit("spritz") == .other)
        #expect(spirit("amaretto_sour") == .other)
        #expect(spirit("caipirinha") == .other)
        #expect(spirit("sake_tonic") == .other)
        #expect(Set(catalog.drinks.map { DrinkFamily.of($0, in: catalog).spirit }).isSubset(of: DrinkFamily.spirits))
    }
}
