import Catalog
import Engine
import Testing
@testable import Screens

/// Search on the menu: moods and occasions mean what they say, even among other words.
struct MenuSearchTests {
    let catalog = Catalog.shared
    let model: MenuScreen.Model

    init() {
        let pantry = Pantry(owned: ["gin", "campari", "lime_juice", "soda_water"])
        model = MenuScreen.Model(drinks: MenuBuilder(catalog: catalog).menu(for: pantry).all, catalog: catalog)
    }

    private func ids(_ query: String) -> [String] { model.search(query).drinks.map(\.id) }

    /// The drinks a mood keeps among those a text search finds, in the search's order.
    private func both(_ mood: Mood, _ text: String) -> [String] {
        let kept = Set(model.drinks.filter { mood.matches($0.recipe, strength: $0.strength) }.map(\.id))
        return ids(text).filter(kept.contains)
    }

    @Test func aMoodOrOccasionAloneMeansItself() {
        L10n.$override.withValue("zh-Hans") {
            #expect(ids("有气泡") == model.drinks.filter { Mood.fizzy.matches($0.recipe, strength: $0.strength) }.map(\.id))
            #expect(ids("夏天") == model.drinks.filter { $0.recipe.occasions.contains(.summer) }.map(\.id))
        }
    }

    @Test func aMoodAmongOtherWordsNarrowsThem() {
        L10n.$override.withValue("zh-Hans") {
            for mood in [Mood.fizzy, .strong, .sweetSour, .refreshing] {
                let found = ids(mood.name + " 金酒")
                #expect(!found.isEmpty, "\(mood.name)")
                #expect(found == both(mood, "金酒"), "\(mood.name)")
                #expect(ids("金酒 " + mood.name) == found)
            }
            // Written together, a name in characters still reads as one.
            #expect(ids("有气泡金酒") == ids("有气泡 金酒"))
            let summerGin = ids("夏天 金酒")
            #expect(!summerGin.isEmpty)
            #expect(summerGin.allSatisfy { catalog.recipe($0)?.occasions.contains(.summer) == true })
            #expect(ids("夏天金酒") == summerGin)
            // A mood and an occasion together.
            #expect(ids("夏天 清爽") == ids("夏天").filter(Set(ids("清爽")).contains))
        }
    }

    @Test func englishMoodsReadInAnyCaseAndWithSpaces() {
        L10n.$override.withValue("en") {
            #expect(ids("fizzy") == ids("Fizzy"))
            #expect(!ids("summer gin").isEmpty)
            #expect(ids("summer gin") == ids("Summer Gin"))
            #expect(ids("Fizzy gin") == both(.fizzy, "gin"))
            #expect(ids("Low alcohol, gin") == both(.gentle, "gin"))
            #expect(ids("date night gin").allSatisfy { catalog.recipe($0)?.occasions.contains(.date) == true })
            // A word that only starts like one is text: "summery" is not "summer".
            #expect(ids("summery") != ids("summer"))
        }
    }

    /// A name with a mood or an occasion in it is a name: fresh ginger is not "refreshing" ginger.
    @Test func aNameHoldingAMoodIsAName() {
        L10n.$override.withValue("fr-FR") { #expect(ids("Gingembre frais").contains("penicillin")) }
        L10n.$override.withValue("es") { #expect(ids("Cocchi Aperitivo Americano").contains("yuzu_negroni")) }
        // The mood alone, though part of a name ("과일 향 탄산수"), still means the mood.
        L10n.$override.withValue("ko") {
            #expect(ids(Mood.fruity.name) == model.drinks.filter { Mood.fruity.matches($0.recipe, strength: $0.strength) }.map(\.id))
        }
    }

    /// A line that matched by something it doesn't print says so.
    @Test func linesSayWhyTheyMatched() {
        L10n.$override.withValue("zh-Hans") {
            let salt = model.search("盐")
            #expect(salt.drinks.contains { $0.id == "margarita" })
            #expect(salt.hints["margarita"] == .optional(["盐"]))
            let starter = model.search("入门")
            #expect(starter.drinks.contains { $0.id == "gin_tonic" })
            #expect(starter.hints["gin_tonic"] == .tagline)
            #expect(model.search("金酒").hints["negroni"] == nil, "the gin is printed on the line")
        }
    }

    @Test func aBaseSpiritListsItsSectionFirst() {
        L10n.$override.withValue("zh-Hans") {
            let gin = ids("金酒")
            let section = model.sections.first { $0.family == .gin }!.drinks.map(\.id)
            #expect(Array(gin.prefix(section.count)) == section)
            // Narrowed by a mood, the section keeps only what the mood keeps.
            let fizzyGin = ids("有气泡 金酒")
            #expect(fizzyGin.allSatisfy { gin.contains($0) })
        }
    }
}
