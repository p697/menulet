import Catalog
import CoreGraphics
import Testing
import Vision
@testable import Scan

/// Lists from other apps and pasted text, read against the catalog that ships.
@Suite struct ListMatchingTests {
    private func read(_ lines: [String]) -> ListReading {
        L10n.$override.withValue("en") { LabelMatcher(catalog: .shared).matchList(lines) }
    }

    private func ingredients(_ lines: [String]) -> [IngredientID] { read(lines).matches.map(\.ingredient) }

    // MARK: One line, one thing

    @Test func aLineThatIsJustANameCountsWhateverItNames() {
        #expect(ingredients(["Limes", "Fresh Mint", "Eggs", "Cocktail Cherries", "Sugar", "Mint leaves"])
            == ["lime", "mint", "egg", "cocktail_cherry", "sugar"])
        #expect(ingredients(["金酒", "伏特加", "青柠"]) == ["gin", "vodka", "lime"])
    }

    @Test func aCategoryReadFromMoreThanItsNameIsForTheUserToCheck() {
        let reading = read(["Hometown Craft Vodka", "London Dry Gin", "Jameson"])
        #expect(reading.matches.map(\.ingredient) == ["vodka", "london_dry_gin", "irish_whiskey"])
        #expect(reading.matches.map(\.isConfident) == [false, true, true])
        // A bare brand is its usual bottle; with words of its own it may be another one.
        let brands = read(["Grey Goose", "Absolut Pear"])
        #expect(brands.matches.map(\.product?.id) == ["grey_goose", "absolut"])
        #expect(brands.matches.map(\.isConfident) == [true, false])
    }

    @Test func listMarksAreNotPartOfTheName() {
        #expect(ingredients(["• Limes ×3", "2. Campari", "☑ Simple Syrup", "- Orgeat (2)"]) == ["lime", "campari", "simple_syrup", "orgeat"])
    }

    // MARK: Around the list

    @Test(arguments: ["9:41", "5G", "100%", "My Bar", "Edit", "43 Ingredients", "You can make 87 cocktails", "Home Cocktails My Bar Shopping",
                      "Spirits", "Wine & Vermouth", "Tap the + button to add the bottles you have at home", "Margarita", "Gin Basil Smash",
                      "我的酒柜", "共 41 样"])
    func theAppsOwnWordsAreLeftOut(_ line: String) {
        #expect(read([line]) == ListReading())
    }

    @Test func somethingUnknownIsShownAsWritten() {
        #expect(read(["Bittermens Xocolatl Mole", "Bittermens Xocolatl Mole"]).unread == ["Bittermens Xocolatl Mole"])
    }

    // MARK: Captions, headings, repeats

    @Test func aCategoryNextToABottleOfItIsItsCaption() {
        #expect(ingredients(["Hendrick's", "Gin", "Grey Goose", "Vodka", "Campari"]) == ["gin", "vodka", "campari"])
        #expect(ingredients(["Whiskey", "Bourbon", "Rye Whiskey"]) == ["bourbon", "rye_whiskey"])
        // Spiced rum is not a kind of rum, but "Rum" under it is still its caption.
        #expect(ingredients(["Sailor Jerry Spiced", "Rum", "Beer"]) == ["spiced_rum", "beer"])
        #expect(ingredients(["Gin", "Vodka"]) == ["gin", "vodka"])
        // A bottle read only as far as its category is a bottle of its own, not a caption.
        #expect(ingredients(["Bacardi Superior", "Plantation 3 Stars"]) == ["rum", "white_rum"])
    }

    @Test func overlappingScreenshotsAddEachThingOnce() {
        let first = ["My Bar", "Tanqueray London Dry Gin", "Hendrick's Gin", "Vodka", "Campari"]
        let second = ["My Bar", "Vodka", "Campari", "Aperol", "Absolut"]
        let reading = read(first + second)
        // Two gins are two bottles; the vodka read without a brand is the Absolut read later.
        #expect(reading.matches.map(\.ingredient) == ["london_dry_gin", "gin", "campari", "aperol", "vodka"])
        #expect(reading.matches.last?.product?.id == "absolut")
    }

    // MARK: Regression lists

    @Test func anAmericanHomeBarList() {
        let score = Self.score(read(Self.homeBar.lines), against: Self.homeBar.expected)
        #expect(score.recall >= 0.95, "missed \(score.missed)")
        #expect(score.wrong.isEmpty, "wrong \(score.wrong)")
        #expect(score.unread.count <= 1, "unread \(score.unread)")
    }

    @Test func aBottleGridWithCaptions() {
        let score = Self.score(read(Self.bottleGrid.lines), against: Self.bottleGrid.expected)
        #expect(score.recall >= 0.95, "missed \(score.missed)")
        #expect(score.wrong.isEmpty, "wrong \(score.wrong)")
        #expect(score.unread.isEmpty, "unread \(score.unread)")
    }

    struct Score {
        var recall: Double
        var missed: [IngredientID]
        var wrong: [IngredientID]
        var unread: [String]
    }

    /// How many of the things a list names were read as one of the ingredients it may mean, and what else was read.
    static func score(_ reading: ListReading, against expected: [Set<IngredientID>]) -> Score {
        let found = Set(reading.matches.map(\.ingredient))
        let missed = expected.filter { $0.isDisjoint(with: found) }
        let wrong = found.filter { id in !expected.contains { $0.contains(id) } }.sorted()
        return Score(recall: 1 - Double(missed.count) / Double(expected.count), missed: missed.compactMap(\.first), wrong: wrong,
                     unread: reading.unread)
    }

    /// A list of what is in each line, with nil for the app's own words.
    struct Sample {
        let entries: [(String, Set<IngredientID>?)]
        var lines: [String] { entries.map(\.0) }
        /// One set per thing, of the ingredients it may be read as; the same thing listed twice counts once.
        var expected: [Set<IngredientID>] {
            var seen = Set<Set<IngredientID>>()
            return entries.compactMap(\.1).filter { seen.insert($0).inserted }
        }
    }

    /// A keen home bartender's cabinet in a list app, grouped by kind.
    static let homeBar = Sample(entries: [
        ("9:41", nil), ("My Bar", nil), ("Edit", nil), ("48 Ingredients", nil),
        ("Spirits", nil),
        ("Tanqueray London Dry Gin", ["london_dry_gin"]), ("Hendrick's Gin", ["gin"]), ("Hometown Craft Vodka", ["vodka"]),
        ("Absolut Vodka", ["vodka"]), ("Bacardi Superior", ["white_rum", "rum"]), ("Plantation 3 Stars", ["white_rum"]),
        ("Bulleit Bourbon", ["bourbon"]), ("Bulleit Rye", ["rye_whiskey"]), ("Maker's Mark", ["bourbon"]),
        ("Johnnie Walker Black Label", ["blended_scotch"]), ("Espolòn Blanco", ["blanco_tequila"]),
        ("Del Maguey Vida Mezcal", ["mezcal"]), ("Hennessy V.S", ["cognac"]),
        ("Liqueurs", nil),
        ("Cointreau", ["triple_sec"]), ("Campari", ["campari"]), ("Aperol", ["aperol"]), ("Luxardo Maraschino", ["maraschino_liqueur"]),
        ("St-Germain", ["elderflower_liqueur"]), ("Kahlúa", ["coffee_liqueur"]), ("Baileys Irish Cream", ["irish_cream"]),
        ("Disaronno Amaretto", ["amaretto"]), ("Green Chartreuse", ["green_chartreuse"]),
        ("Wine & Vermouth", nil),
        ("Carpano Antica Formula", ["sweet_vermouth"]), ("Dolin Dry Vermouth", ["dry_vermouth"]), ("Lillet Blanc", ["lillet_blanc"]),
        ("Mionetto Prosecco", ["prosecco"]),
        ("Bitters", nil),
        ("Angostura Aromatic Bitters", ["angostura_bitters"]), ("Peychaud's Bitters", ["peychauds_bitters"]),
        ("Regans' Orange Bitters No. 6", ["orange_bitters"]),
        ("Mixers", nil),
        ("Fever-Tree Indian Tonic Water", ["tonic_water"]), ("Club Soda", ["soda_water"]), ("Coca-Cola", ["cola"]),
        ("Ginger Beer", ["ginger_beer"]), ("Ginger Ale", ["ginger_ale"]), ("Cranberry Juice", ["cranberry_juice"]),
        ("Pineapple Juice", ["pineapple_juice"]), ("Grapefruit Juice", ["grapefruit_juice"]), ("Simple Syrup", ["simple_syrup"]),
        ("Honey Syrup", ["honey_syrup"]), ("Grenadine", ["grenadine"]), ("Orgeat", ["orgeat"]), ("Agave Nectar", ["agave_syrup"]),
        ("Fresh", nil),
        ("Limes", ["lime"]), ("Lemons", ["lemon"]), ("Oranges", ["orange"]), ("Mint", ["mint"]), ("Eggs", ["egg"]),
        ("Heavy Cream", ["cream"]), ("Cocktail Cherries", ["cocktail_cherry"]), ("Sugar", ["sugar"]),
        ("You can make 87 cocktails", nil),
    ])

    /// Bottles in a grid, each with its kind written under it.
    static let bottleGrid = Sample(entries: [
        ("9:41", nil), ("Inventory", nil),
        ("Hendrick's", ["gin"]), ("Gin", nil), ("Tanqueray No. Ten", ["gin"]), ("Gin", nil),
        ("Grey Goose", ["vodka"]), ("Vodka", nil), ("Ketel One", ["vodka"]), ("Vodka", nil),
        ("Diplomático Reserva Exclusiva", ["aged_rum"]), ("Rum", nil), ("Sailor Jerry Spiced", ["spiced_rum"]), ("Rum", nil),
        ("Woodford Reserve", ["bourbon"]), ("Bourbon", nil), ("Sazerac Rye", ["rye_whiskey"]), ("Whiskey", nil),
        ("Jameson", ["irish_whiskey"]), ("Irish Whiskey", nil), ("Patrón Silver", ["blanco_tequila"]), ("Tequila", nil),
        ("Casamigos Blanco", ["blanco_tequila"]), ("Tequila", nil), ("Grand Marnier", ["grand_marnier"]), ("Liqueur", nil),
        ("Campari", ["campari"]), ("Bitter", nil), ("Martini Rosso", ["sweet_vermouth"]), ("Vermouth", nil),
        ("Lillet Blanc", ["lillet_blanc"]), ("Aperitif", nil), ("Angostura Aromatic Bitters", ["angostura_bitters"]), ("Bitters", nil),
        ("Fever-Tree Ginger Beer", ["ginger_beer"]), ("Mixer", nil), ("Ocean Spray Cranberry", ["cranberry_juice"]), ("Juice", nil),
        ("Monin Grenadine", ["grenadine"]), ("Syrup", nil),
    ])
}

private let visionReadsEnglish = RecognizeTextRequest().supportedRecognitionLanguages.contains { $0.languageCode == .english }

/// The home-bar list as screenshots: a long list scrolled through in three overlapping shots, in light and dark mode.
/// Real on-device text recognition, so this guards what the import actually reads.
@Suite(.enabled(if: visionReadsEnglish, "Vision text recognition is not available here"))
struct ListScreenshotTests {
    @Test(arguments: [false, true])
    func readsAScrolledListFromScreenshots(dark: Bool) async throws {
        let lines = ListMatchingTests.homeBar.lines
        // The status bar and the title on every shot, and each shot repeating the last rows of the one before.
        let pages = [0..<24, 20..<44, 40..<lines.count].map { ["9:41", "My Bar"] + lines[$0] }
        var read: [String] = []
        var perPage: [Int] = []
        for page in pages {
            let image = try #require(LabelScannerTests.render(page, dark: dark))
            let text = try await LabelScanner().recognizeText(in: image).map(\.text)
            read += text
            let score = L10n.$override.withValue("en") {
                ListMatchingTests.score(LabelMatcher(catalog: .shared).matchList(text), against: ListMatchingTests.homeBar.expected)
            }
            perPage.append(score.wrong.count)
        }
        let score = L10n.$override.withValue("en") {
            ListMatchingTests.score(LabelMatcher(catalog: .shared).matchList(read), against: ListMatchingTests.homeBar.expected)
        }
        #expect(score.recall >= 0.95, "missed \(score.missed), read \(read)")
        #expect(perPage.allSatisfy { $0 <= 1 }, "wrong per shot \(perPage): \(score.wrong)")
    }
}
