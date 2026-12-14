import Catalog
import Engine
import Testing
@testable import Screens

struct DrinkAlbumTests {
    static let unlocked = page(includeZero: true)
    private static func page(includeZero: Bool) -> MenuScreen.Model {
        let menu = MenuBuilder(catalog: .shared).menu(for: Pantry(), includesNonAlcoholic: includeZero)
        return MenuScreen.Model(drinks: menu.all, offMenu: menu.nonAlcoholic, catalog: .shared)
    }

    private func pages(_ book: DrinkAlbum, _ topic: DrinkAlbum.Topic, wide: Bool, small: Bool) -> [[String]] {
        let first = book.spread(topic: topic, position: 0, wide: wide, small: small)
        return (0..<first.count).map { n in
            book.spread(topic: topic, position: first.position(for: n), wide: wide, small: small).ids
        }
    }

    @Test func unlistedAndPrivateRecipesNeverLeakIntoTheAlbum() throws {
        let catalog = Catalog.shared
        let menu = Self.page(includeZero: false)
        let book = DrinkAlbum(menu: menu, allowsAlcoholFreeShelf: true)
        let listed = catalog.recipes.filter { !$0.isNonAlcoholic }
        #expect(Set(book.numbers.keys) == Set(listed.map(\.id)))
        #expect(!book.topics.contains(.nonAlcoholic))
        #expect(!book.topics.contains(.practiced))

        let original = try #require(catalog.recipe("mojito"))
        let privateEdition = original.personalVersion(basedOn: "Personal notes")
        let builder = MenuBuilder(catalog: catalog)
        let preferred = builder.summary(for: privateEdition, pantry: Pantry())
        let only = MenuScreen.Model(drinks: [preferred], catalog: catalog)
        let subset = DrinkAlbum(menu: only, practiced: ["mojito", "negroni", privateEdition.id], allowsAlcoholFreeShelf: true)
        #expect(Set(subset.numbers.keys) == ["mojito", "mojito_sugar"])
        #expect(subset.practiced == ["mojito"])
        #expect(!subset.numbers.keys.contains(privateEdition.id))

        let edited = Catalog(ingredients: [], products: [], recipes: [privateEdition])
        let blank = DrinkAlbum(menu: MenuScreen.Model(drinks: [preferred], catalog: edited), allowsAlcoholFreeShelf: true)
        #expect(blank.topics.isEmpty)
        #expect(blank.spread(topic: .all, position: .max, wide: false, small: false).ids.isEmpty)
    }

    @Test func theDedicatedAlcoholFreeShelfRequiresItsEntitlement() {
        let locked = DrinkAlbum(menu: Self.unlocked, allowsAlcoholFreeShelf: false)
        let normal = DrinkAlbum(menu: Self.unlocked, allowsAlcoholFreeShelf: true)
        #expect(!locked.topics.contains(.nonAlcoholic))
        #expect(locked.spread(topic: .nonAlcoholic, position: 3, wide: false, small: false).topic == .all)
        #expect(locked.numbers == normal.numbers)
        let zero = pages(normal, .nonAlcoholic, wide: false, small: false).flatMap { $0 }
        #expect(Set(zero) == Set(Catalog.shared.recipes.filter(\.isNonAlcoholic).map(\.id)))
    }

    @Test func everyPlateIsReachableOnceInEachLayout() {
        let book = DrinkAlbum(menu: Self.unlocked, allowsAlcoholFreeShelf: true)
        let expected = Set(Catalog.shared.recipes.map(\.id))
        for wide in [false, true] {
            for small in [false, true] {
                let spreads = pages(book, .all, wide: wide, small: small)
                let ids = spreads.flatMap { $0 }
                #expect(ids.count == expected.count)
                #expect(Set(ids) == expected)
                #expect(spreads.allSatisfy { $0.count <= (small ? (wide ? 12 : 6) : (wide ? 5 : 3)) })
                #expect(ids.prefix(5) == ["tequila_sunrise", "mojito", "espresso_martini", "blue_hawaiian", "negroni"])
                #expect(book.spread(topic: .all, position: .max, wide: wide, small: small).ids == spreads.last)
                let early = book.spread(topic: .all, position: -3, wide: wide, small: small)
                #expect(early.page == 0)
                #expect(early.randomPage() != early.page)
            }
        }
        let fizzy = pages(book, .fizzy, wide: true, small: false).flatMap { $0 }
        #expect(Set(fizzy) == Set(Catalog.shared.recipes.filter { $0.flavors.contains(.fizzy) }.map(\.id)))
    }

    @Test func eachVersionIsComparedWithItsSiblingsUsingTheirActualRecipes() {
        let book = L10n.$override.withValue("zh-Hans") {
            VolumeUnit.$override.withValue(.millilitres) {
                DrinkAlbum(menu: Self.unlocked, allowsAlcoholFreeShelf: true)
            }
        }
        let families = Dictionary(grouping: Catalog.shared.recipes, by: \.cocktailID).values.filter { $0.count > 1 }
        #expect(book.versions == Set(families.flatMap { $0.map(\.id) }))
        #expect(book.differences["mojito"] == "糖浆 15 ml")
        #expect(book.differences["mojito_sugar"] == "白砂糖 2 茶匙")
        for wide in [false, true] {
            for small in [false, true] {
                let spreads = pages(book, .variants, wide: wide, small: small)
                #expect(Set(spreads.flatMap { $0 }) == book.versions)
                #expect(spreads.allSatisfy { $0.count <= (small ? (wide ? 12 : 6) : 4) })
                for family in families {
                    let ids = Set(family.map(\.id))
                    #expect(spreads.count { ids.isSubset(of: $0) } == 1)
                    #expect(Set(family.compactMap { book.differences[$0.id] }).count == family.count)
                }
            }
        }
    }
    @Test func smallPagesAndLargeTextPreserveTheAnchorAndComparisonGroups() {
        let book = DrinkAlbum(menu: Self.unlocked, practiced: ["mojito"], favorites: ["mojito_sugar", "private"],
                              allowsAlcoholFreeShelf: true)
        #expect(book.spread(topic: .favorites, position: 0, wide: true, small: false).ids == ["mojito_sugar"])
        let first = book.spread(topic: .all, position: 0, wide: false, small: false)
        let next = book.spread(topic: .all, position: first.position(for: 1), wide: false, small: false)
        let index = next.position(for: next.page)
        let contact = book.spread(topic: .all, position: index, wide: false, small: true)
        #expect(contact.ids.count == 6)
        #expect(contact.ids.suffix(next.ids.count) == next.ids[...])
        #expect(book.spread(topic: .all, position: index, wide: false, small: false, largeText: true).ids == Array(next.ids.prefix(1)))
        let pair = book.spread(topic: .variants, position: 0, wide: false, small: false, largeText: true)
        #expect(pair.ids == ["mojito", "mojito_sugar"])
        let last = book.spread(topic: .variants, position: .max, wide: false, small: false, largeText: true)
        #expect(Set(last.ids) == ["perroquet", "perroquet_mauresque", "perroquet_tomate"])
        #expect(book.spread(topic: .variants, position: last.position(for: last.page), wide: true, small: true).ids
            .contains("perroquet_tomate"))
    }

}
