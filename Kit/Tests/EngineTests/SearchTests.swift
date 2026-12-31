import Catalog
import Testing
@testable import Engine

@Suite struct SearchTests {
    let catalog = Catalog.shared
    let search = RecipeSearch(catalog: .shared)

    /// The search as it was before it read several words, kept to prove a single word still finds and ranks the same.
    private func legacy(_ query: String, in recipes: [Recipe]) -> [Recipe] {
        let needle = L10n.searchKey(query)
        guard !needle.isEmpty else { return recipes }
        func score(_ recipe: Recipe) -> Int {
            let names = [recipe.name, recipe.canonicalName, recipe.nameEn] + recipe.aliases
            if names.contains(where: { L10n.searchKey($0) == needle }) { return 100 }
            if names.contains(where: { L10n.searchKey($0).contains(needle) }) { return 50 }
            for item in recipe.items {
                for level in catalog.lineage(of: item.ingredient) {
                    guard let ingredient = catalog[level] else { continue }
                    let terms = [ingredient.name, ingredient.canonicalName, ingredient.nameEn] + ingredient.aliases
                    if terms.contains(where: { L10n.searchKey($0).contains(needle) }) { return 20 }
                }
            }
            if L10n.searchKey(recipe.tagline).contains(needle) { return 10 }
            if recipe.flavors.contains(where: { L10n.searchKey($0.name) == needle }) { return 10 }
            return 0
        }
        return recipes
            .map { recipe in (recipe, catalog.versions(of: recipe.cocktailID).map(score).max() ?? score(recipe)) }
            .filter { $0.1 > 0 }
            .sorted { $0.1 > $1.1 }
            .map(\.0)
    }

    private func ids(_ query: String) -> [String] { search.search(query, in: catalog.drinks).recipes.map(\.id) }

    @Test(arguments: ["zh-Hans", "en", "ja"])
    func oneWordFindsAndRanksAsBefore(language: String) {
        let queries = ["金酒", "青柠", "柠檬汁", "尼格罗尼", "内格罗尼", "古典", "果汁僵尸", "酸", "清爽", "微苦", "咖啡", "薄荷", "苏打",
                       "gin", "lime", "Negroni", "old fashioned", "Gin & Tonic", "G&T", "Hemingway Daiquiri", "sour", "cream",
                       "Crème", "ｇｉｎ", "Rye", "ジン", "桂花", "zzz"]
        L10n.$override.withValue(language) {
            for query in queries {
                #expect(ids(query) == legacy(query, in: catalog.drinks).map(\.id), "\(query) in \(language)")
            }
        }
    }

    @Test func compoundKeepsAWholeTaglineHitAndDeduplicatesSplitTerms() throws {
        var recipe = try #require(catalog.recipe("gimlet"))
        recipe.id = "personal_search"
        recipe.cocktailID = recipe.id
        recipe.tagline = "金酒青柠"
        L10n.$override.withValue("zh-Hans") {
            let hit = search.search("金酒青柠", in: [recipe])
            #expect(hit.terms == ["金酒青柠"])
            #expect(hit.recipes == [recipe])
            let split = search.search("金酒金酒青柠", in: catalog.drinks)
            #expect(split.terms == ["金酒", "青柠"])
            #expect(split.recipes.map(\.id) == ids("金酒 青柠"))
        }
    }

    @Test(arguments: ["zh-Hans", "en", "fr-FR", "ar", "de", "ja"])
    func withoutAlcoholFindsEveryOne(language: String) {
        L10n.$override.withValue(language) {
            let all = Set(catalog.drinks.filter(\.isNonAlcoholic).map(\.cocktailID))
            for words in [L10n.tr("无酒精"), "没有酒精", "mocktail"] {
                let found = search.search(words, in: catalog.drinks).recipes
                let ids = Set(found.map(\.cocktailID)), strong = found.filter { !$0.isNonAlcoholic }.map(\.id)
                #expect(all.isSubset(of: ids), "\(words) in \(language) finds \(found.count)")
                #expect(strong.isEmpty, "\(words) in \(language)")
            }
        }
    }

    @Test func everyWordMustMatch() {
        L10n.$override.withValue("zh-Hans") {
            let found = search.search("金酒 青柠", in: catalog.drinks)
            #expect(found.terms == ["金酒", "青柠"])
            #expect(found.recipes.contains { $0.id == "gimlet" })
            #expect(found.recipes.contains { $0.id == "gin_rickey" })
            #expect(!found.recipes.contains { $0.id == "negroni" }, "no lime")
            #expect(!found.recipes.contains { $0.id == "daiquiri" }, "no gin")
            #expect(found.recipes.count < ids("金酒").count)
            // Listing marks, full-width or not, and an ideographic space read the same.
            for query in ["金酒,青柠", "金酒，青柠", "金酒、青柠", "金酒+青柠", "金酒／青柠", "金酒 & 青柠", "金酒　青柠", "  金酒  青柠 "] {
                #expect(ids(query) == found.recipes.map(\.id), "\(query)")
            }
            #expect(ids("+").isEmpty)
            #expect(ids("金酒 不存在的东西").isEmpty)
        }
    }

    @Test func chineseWithoutSpacesIsCutAtIngredientNames() {
        L10n.$override.withValue("zh-Hans") {
            let together = search.search("金酒青柠", in: catalog.drinks)
            #expect(together.terms == ["金酒", "青柠"])
            #expect(together.recipes.map(\.id) == ids("金酒 青柠"))
            #expect(search.search("白朗姆可乐青柠汁", in: catalog.drinks).recipes.contains { $0.id == "cuba_libre" })
            // Text that is not all ingredient names stays one word.
            #expect(search.search("金酒好喝", in: catalog.drinks).terms == ["金酒好喝"])
        }
    }

    @Test func englishWordsAddUp() {
        L10n.$override.withValue("en") {
            let found = ids("gin, lime")
            #expect(found.contains("gimlet"))
            #expect(!found.contains("negroni"))
            #expect(ids("rum + cola").contains("cuba_libre"))
            // A word in the name outranks one only among the ingredients: Gimlet (gin 20 + "gimlet" 100) leads.
            #expect(ids("gimlet lime").first == "gimlet")
            // Words that join the others are not searched for.
            #expect(ids("gin and lime") == found)
            #expect(ids("gin with lime") == found)
            #expect(ids("vodka and cranberry") == ids("vodka cranberry"))
            #expect(ids("Dark and Stormy").contains("dark_n_stormy"))
            #expect(ids("Blood and Sand").first == "blood_and_sand")
            #expect(search.search("gin or vodka", in: catalog.drinks).terms == ["gin", "or", "vodka"], "or is not a list")
            // Nothing but joining words is searched as it is.
            #expect(search.search("and with", in: catalog.drinks).terms == ["and", "with"])
            // A word said twice counts once.
            #expect(search.search("gin gin lime", in: catalog.drinks).terms == ["gin", "lime"])
        }
    }

    /// What American bars call things finds the drinks too.
    @Test func americanNamesFindTheirDrinks() {
        L10n.$override.withValue("en") {
            #expect(ids("club soda").contains("gin_fizz"))
            #expect(ids("seltzer").contains("gin_fizz"))
            #expect(ids("Coke").contains("cuba_libre"))
            #expect(ids("heavy cream").contains("white_russian"))
            for query in ["rum and coke", "Rum & Coke"] { #expect(ids(query).first == "cuba_libre", "\(query)") }
            #expect(ids("Jack and Coke").first == "whisky_cola")
        }
    }

    @Test func chineseJoinsAndBeginningsOfNames() {
        L10n.$override.withValue("zh-Hans") {
            // The start of a name ("蔓越莓" of "蔓越莓汁", "汤力" of "汤力水") cuts like the whole name.
            #expect(ids("伏特加蔓越莓") == ids("伏特加 蔓越莓"))
            #expect(!ids("伏特加蔓越莓").isEmpty)
            #expect(ids("金酒汤力") == ids("金酒 汤力"))
            #expect(ids("金酒汤力").contains("gin_tonic"))
            // Joining characters and joining words.
            for query in ["金酒和青柠", "金酒加青柠", "金酒 和 青柠", "金酒配青柠"] {
                #expect(ids(query) == ids("金酒 青柠"), "\(query)")
            }
            // A name's own character comes first: 伏特加 is not 伏特 + 加.
            #expect(search.search("伏特加青柠", in: catalog.drinks).terms == ["伏特加", "青柠"])
            // Single characters alone say too little to be a list.
            #expect(ids("橙水").isEmpty)
            #expect(search.search("金酒好喝", in: catalog.drinks).terms == ["金酒好喝"])
        }
    }

    /// Search runs on every keystroke, reading the catalog once.
    @Test func searchingTheWholeCatalogStaysQuick() {
        let clock = ContinuousClock()
        let search = RecipeSearch(catalog: catalog)
        var elapsed = Duration.zero
        L10n.$override.withValue("zh-Hans") {
            _ = search.search("金酒", in: catalog.drinks)
            for query in ["金酒", "金酒 青柠", "金酒青柠", "a", "gin and lime"] {
                elapsed += clock.measure { _ = search.search(query, in: catalog.drinks) }
            }
        }
        print("search: \(elapsed)")
        #if DEBUG
        let budget = Duration.seconds(1)
        #else
        let budget = Duration.milliseconds(60)
        #endif
        #expect(elapsed < budget, "Searching took \(elapsed)")
    }

    @Test func segmentationPrefersLongWordsButBacktracks() {
        let words: Set<String> = ["ab", "abc", "cd", "金酒", "青柠", "青柠汁"]
        #expect(RecipeSearch.segment("abcd", into: words) == ["ab", "cd"])
        #expect(RecipeSearch.segment("金酒青柠汁", into: words) == ["金酒", "青柠汁"])
        #expect(RecipeSearch.segment("金酒x", into: words) == nil)
        #expect(RecipeSearch.segment("金酒和青柠", into: words) == ["金酒", "青柠"])
        #expect(RecipeSearch.segment("和金酒", into: words) == nil, "a joining character joins two words")
        #expect(RecipeSearch.segment("金酒和", into: words) == nil)
    }

    /// Letters a pinyin keyboard has not made words of yet are one word, not a drink that has them all somewhere.
    @Test func lettersSetApartAreReadTogether() {
        #expect(search.search("q q z z x x k k q", in: catalog.recipes).recipes.isEmpty)
        #expect(search.search("g i n", in: catalog.recipes).recipes.map(\.id) == search.search("gin", in: catalog.recipes).recipes.map(\.id))
    }
}
