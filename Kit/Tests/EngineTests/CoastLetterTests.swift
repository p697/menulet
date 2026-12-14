import Catalog
import Foundation
import Testing
@testable import Engine

struct CoastLetterTests {
    private let catalog = Catalog.shared

    @Test func everyVisitorExpressesTheirOwnPreference() {
        let letters = CoastLetter.all
        #expect(letters.count == 6)
        #expect(Set(letters.map(\.request)).count == letters.count)
        #expect(letters.allSatisfy { !$0.request.isEmpty && $0.request != $0.reply })
    }

    @Test func differentRecipesCanSatisfyTheSameWish() throws {
        let letters = CoastLetter.all
        #expect(Set(letters.map(\.id)).count == 6)
        for letter in letters {
            #expect(CoastOrder.guests.indices.contains(letter.guest))
            #expect(Set(letter.needs).count == 3)
            #expect(letter.tray.count == 5)
            #expect(!CoastLetterMatch(letter, cup: CoastCup(), catalog: catalog).ready)
            for key in letter.tray {
                #expect(Garnish(rawValue: key) != nil || catalog[IngredientID(key)].map(CoastCup.accepts) == true)
            }
            for alt in [false, true] {
                var cup = CoastCup(glass: letter.glass)
                let moves: [CoastCup.Move] = switch letter.id {
                case "petals":
                    [.pour(alt ? "pea_tea" : "jasmine_tea", 90), .pour(alt ? "tonic_water" : "soda_water", 45)]
                case "horizon":
                    [.ice(.cubes), .pour(alt ? "pineapple_juice" : "orange_juice", 80), .pour("grenadine", 15)]
                case "encore":
                    [.pour(alt ? "coffee" : "espresso", 50), .mix(.shake), .garnish(.coffeeBeans)]
                case "indigo":
                    [.pour("pea_tea", 75), .pour(alt ? "lime_juice" : "lemon_juice", 12), .garnish(.mint)]
                case "waltz":
                    [.ice(.cubes), .pour(alt ? "tonic_water" : "prosecco", 85), alt ? .pour("lemon_juice", 12) : .garnish(.orangeSlice)]
                case "postmark":
                    [.pour("espresso", 45), .pour(alt ? "milk" : "cream", 20), .mix(.stir)]
                default: []
                }
                for move in moves.dropLast() { try cup.apply(move, in: catalog) }
                let excluded = Set(letters.map(\.id)).subtracting([letter.id])
                #expect(CoastLetterMatch.visit(for: cup, catalog: catalog, answered: excluded, busy: { _ in false }) == .variation(letter),
                        "\(letter.id) • \(alt)")
                #expect(CoastLetterMatch.visit(for: cup, catalog: catalog, answered: excluded, busy: { _ in true }) == nil)
                try cup.apply(try #require(moves.last), in: catalog)
                #expect(CoastLetterMatch.visit(for: cup, catalog: catalog, answered: excluded, busy: { _ in false }) == .taste(letter))
                #expect(CoastLetterMatch(letter, cup: cup, catalog: catalog).ready, "\(letter.id) • \(alt)")
                if letter.needs.contains(.zero) {
                    try cup.apply(.pour("gin", 30), in: catalog)
                    #expect(!CoastLetterMatch(letter, cup: cup, catalog: catalog).ready)
                }
            }
        }
    }

    @Test func invitationsPreferAReadyGlassAndRespectCapacityAndPastWork() throws {
        let artist = try #require(CoastLetter.all.first { $0.id == "indigo" })
        let florist = try #require(CoastLetter.all.first { $0.id == "petals" })
        var cup = CoastCup(glass: .flute)
        func visitor(_ busy: Set<String> = []) -> CoastLetterMatch.Visit? {
            CoastLetterMatch.visit(for: cup, catalog: catalog, answered: [], busy: { busy.contains($0.id) })
        }
        try cup.apply(.pour("pea_tea", 30), in: catalog)
        #expect(visitor() == nil)
        try cup.apply(.pour("lemon_juice", 15), in: catalog)
        #expect(visitor() == .variation(artist))
        #expect(visitor(["indigo"]) == .variation(florist))
        #expect(visitor(["indigo", "petals"]) == nil)
        try cup.apply(.pour("soda_water", 60), in: catalog)
        #expect(visitor() == .taste(florist))
        cup = CoastCup(glass: .flute)
        try cup.apply(.pour("pea_tea", 121), in: catalog)
        #expect(visitor() == nil)
        try cup.apply(.measure("pea_tea", 120), in: catalog)
        #expect(visitor() == .variation(florist))
        for fruit in [Garnish.cherry, .pineapple, .berries] {
            try cup.apply(.garnish(fruit), in: catalog)
        }
        try cup.apply(.pour("lemon_juice", 15), in: catalog)
        #expect(visitor() == nil)
    }

    @Test func headingAndFinishedRecipeAgreeOnStrength() throws {
        for id in ["tequila_sunrise", "negroni", "cuba_libre", "espresso_martini", "spritz", "daiquiri"] {
            let source = try #require(catalog.recipe(id))
            let cup = CoastCup.remix(source, in: catalog).cup
            #expect(StrengthEstimator(catalog: catalog).estimate(source).percent ==
                Int((CoastPigment(cup, catalog: catalog).abv * 100).rounded()))
        }
    }
}

extension CoastLetterTests {
    @Test func everyCitrusDecorationAndPressedGreenMintCountForTheGuests() throws {
        let dance = try #require(CoastLetter.all.first { $0.id == "waltz" })
        for fruit: Garnish in [.orangeSlice, .orangeWheel, .orangeTwist, .lemonWheel, .lemonTwist, .lemonWedge,
                               .limeWheel, .limeTwist, .limeWedge, .grapefruitSlice, .grapefruitTwist] {
            var cup = CoastCup(ice: .cubes)
            try cup.apply(.pour("soda_water", 100), in: catalog)
            try cup.apply(.garnish(fruit), in: catalog)
            #expect(CoastLetterMatch(dance, cup: cup, catalog: catalog).ready)
        }
        let painter = try #require(CoastLetter.all.first { $0.id == "indigo" })
        var cup = CoastCup()
        try cup.apply(.leaves(5), in: catalog)
        try cup.apply(.muddle, in: catalog)
        try cup.apply(.pour("pea_tea", 90), in: catalog)
        try cup.apply(.pour("lime_juice", 15), in: catalog)
        #expect(CoastLetterMatch(painter, cup: cup, catalog: catalog).ready)
    }

    @Test func aMysterySpiritCannotBecomeAnAlcoholFreeDrinkOrOpenAZeroProofLetter() throws {
        let unknown = Ingredient(id: "custom_mystery", name: "A", nameEn: "A", kind: .spirit, vessel: .tallBottle, color: "#FFFFFF")
        let sameAsGin = Ingredient(id: "custom_standard", name: "B", nameEn: "B", kind: .spirit,
                                   parent: "gin", vessel: .tallBottle, color: "#FFFFFF")
        let local = Catalog(ingredients: Array(catalog.ingredients.values) + [unknown, sameAsGin], products: [], recipes: [])
        #expect(local.alcoholFraction(of: unknown.id) == nil)
        #expect(local.alcoholFraction(of: sameAsGin.id) == catalog["gin"]?.abv)
        #expect(local.alcoholFraction(of: "custom_missing") == nil)
        let letter = try #require(CoastLetter.all.first { $0.id == "petals" })
        var cup = CoastCup()
        try cup.apply(.pour("pea_tea", 90), in: local)
        try cup.apply(.pour("soda_water", 60), in: local)
        #expect(CoastLetterMatch(letter, cup: cup, catalog: local).ready)
        let first = try #require(cup.recipe(id: "personal_test", name: "A", catalog: local))
        #expect(first.isNonAlcoholic)
        try cup.apply(.pour(unknown.id, 15), in: local)
        let saved = try #require(cup.recipe(id: "personal_next", name: "B", catalog: local))
        #expect(!saved.isNonAlcoholic && !CoastLetterMatch(letter, cup: cup, catalog: local).ready)
        let snapshot = RecipeSnapshot(recipe: first).with(items: saved.items, catalog: local)
        #expect(!snapshot.recipe.isNonAlcoholic)
        let strength = StrengthEstimator(catalog: local).estimate(saved)
        #expect(!strength.isKnown && !Mood.gentle.matches(saved, strength: strength))
        #expect(CoastPigment(cup, catalog: local).strength.reading == L10n.tr("酒精度待确认"))
        var stale = saved
        stale.isNonAlcoholic = true
        let regular = try #require(catalog.recipe("negroni"))
        let party = PartyPrep.plan(recipes: [regular, stale], guests: 4, perGuest: 1, pantry: Pantry(),
                                   catalog: local, alcoholFreeGuests: 3)
        #expect(party.drinks.map(\.servings) == [1])
        #expect(party.drinks.first?.recipe.id == regular.id)

        var tiny = CoastCup()
        try tiny.apply(.pour("soda_water", 200), in: local)
        try tiny.apply(.pour("gin", 1), in: local)
        let trace = CoastPigment(tiny, catalog: local).strength
        #expect(trace.isKnown && trace.isTrace && trace.reading == "<1%" && trace.label == "<1%")
        #expect(tiny.recipe(id: "personal_trace", name: "Trace", catalog: local)?.isNonAlcoholic == false)
    }
}
