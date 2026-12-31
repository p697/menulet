import Catalog
import Engine
import Foundation
import Testing

struct DailyDrinkTests {
    private let catalog = Catalog.shared
    private func daily(_ owned: Set<IngredientID> = [], climate: DailyDrink.Climate = .north, recent: Set<String> = [], liked: [String] = [],
                       last: (day: Day, abv: Double)? = nil) -> DailyDrink {
        let menu = MenuBuilder(catalog: catalog).menu(for: Pantry(owned: owned), includesNonAlcoholic: true)
        return DailyDrink(catalog: catalog, drinks: menu.all, climate: climate, recent: recent, liked: liked.compactMap(catalog.recipe), last: last)
    }

    @Test func daysReadBackAndKnowTheirMonth() throws {
        let day = try #require(Day("2026-12-30"))
        #expect(day.key == "2026-12-30" && day.adding(2).key == "2027-01-01")
        #expect(day.wholeMonth.count == 31 && Day(year: 2028, month: 2, day: 1).wholeMonth.count == 29)
        #expect(Day("2026-13-01") == nil && Day("today") == nil)
        #expect(day.weekday == 4)
        #expect(try JSONDecoder().decode(Day.self, from: JSONEncoder().encode(day)) == day)
    }

    @Test func aPlanIsSettledVariedAndExplained() throws {
        let start = Day(year: 2026, month: 12, day: 1), owned: Set<IngredientID> = ["gin", "campari", "sweet_vermouth", "tonic_water", "lime_juice", "white_rum", "simple_syrup"]
        let plan = daily(owned).plan(from: start, days: 31)
        #expect(plan == daily(owned).plan(from: start, days: 31))
        #expect(plan.count == 31 && Set(plan.map(\.recipe)).count == 31, "No drink twice in a month")
        #expect(Set(plan.map { String(describing: $0.reason).prefix(6) }).count >= 5)
        for pick in plan { #expect(catalog.recipe(pick.recipe) != nil) }
        #expect(plan.last?.reason == .yearEnd && plan[23].reason == .christmas)
    }

    @Test func reasonsAreTrue() throws {
        let owned: Set<IngredientID> = ["gin", "tonic_water", "campari", "soda_water", "lime_juice"]
        let menu = MenuBuilder(catalog: catalog).menu(for: Pantry(owned: owned), includesNonAlcoholic: true)
        let byID = Dictionary(uniqueKeysWithValues: menu.all.map { ($0.id, $0) })
        for month in 1...12 {
            for pick in daily(owned, liked: ["negroni"]).plan(from: Day(year: 2027, month: month, day: 1), days: 28) {
                let drink = try #require(byID[pick.recipe])
                switch pick.reason {
                case .atHome: #expect(drink.canMake)
                case .oneShort(let id): #expect(drink.missing.map(\.id) == [id] && drink.needsConfirmation.isEmpty)
                case .winterHot: #expect(drink.recipe.ice == .hot && (month == 12 || month < 3))
                case .summer: #expect((6...8).contains(month))
                case .like(let id): #expect(id == "negroni")
                default: break
                }
            }
        }
    }

    @Test func seasonsTurnOverSouthOfTheLine() {
        let january = Day(year: 2027, month: 1, day: 5)
        #expect(!daily(climate: .south).plan(from: january, days: 20).contains { $0.reason == .winterHot || $0.reason == .winter })
        #expect(!daily(climate: .tropics).plan(from: january, days: 20).contains { $0.reason == .winterHot || $0.reason == .winter })
        #expect(DailyDrink.climate(region: "AU") == .south && DailyDrink.climate(region: "SG") == .tropics && DailyDrink.climate(region: "CN") == .north)
    }

    @Test func todayStaysWhateverChanges() {
        let today = Day(year: 2026, month: 11, day: 11)
        let kept = DailyPick(day: today, recipe: "mojito", reason: .friday)
        let plan = daily(["gin"]).plan(from: today, days: 3, keeping: kept)
        #expect(plan.first == kept && !plan.dropFirst().contains { $0.recipe == "mojito" })
        #expect(daily().plan(from: today.adding(1), days: 1, keeping: kept).first != kept)
        // A drink that is no longer in the catalog can't be kept.
        #expect(daily().plan(from: today, days: 1, keeping: DailyPick(day: today, recipe: "gone", reason: .known)).first?.recipe != "gone")
    }

    @Test func aLightOneFollowsAStrongNight() {
        let today = Day(year: 2026, month: 11, day: 11)
        #expect(daily(last: (today.adding(-1), 0.3)).plan(from: today, days: 1).first?.reason == .lighter)
        #expect(daily(last: (today.adding(-3), 0.3)).plan(from: today, days: 1).first?.reason != .lighter)
    }

    /// Sixty days, opened anew each morning, with a glass poured now and then. A day keeps what was announced for it the day before.
    @Test(arguments: [Set<IngredientID>(), ["lime_juice", "mint", "soda_water", "simple_syrup", "coffee", "ginger_beer", "cola", "grenadine"]], [DailyDrink.Climate.north, .tropics])
    func withoutAlcoholTheDaysStillVaryAndTellTheTruth(owned: Set<IngredientID>, climate: DailyDrink.Climate) throws {
        let menu = MenuBuilder(catalog: catalog).menu(for: Pantry(owned: owned), includesNonAlcoholic: true)
        let byID = Dictionary(uniqueKeysWithValues: menu.all.map { ($0.id, $0) }), start = Day(year: 2026, month: 12, day: 1)
        var shown: [DailyPick] = [], had: [(day: Day, cocktail: String)] = [], promised: [DailyPick] = []
        for offset in 0..<60 {
            let today = start.adding(offset)
            let daily = DailyDrink.withoutAlcohol(catalog: catalog, drinks: menu.all, climate: climate, shown: shown, had: had, liked: [], today: today)
            let plan = daily.plan(from: today, days: 7, keeping: promised.first { $0.day == today })
            #expect(plan.count == 7 && Set(plan.map(\.recipe)).count == 7)
            let pick = plan[0], drink = try #require(byID[pick.recipe])
            #expect(plan.allSatisfy { catalog.recipe($0.recipe)?.isNonAlcoholic == true })
            for earlier in shown.suffix(10) { #expect(earlier.recipe != pick.recipe, "\(pick.recipe) again on \(today.key), last on \(earlier.day.key)") }
            switch pick.reason {
            case .atHome: #expect(drink.canMake)
            case .oneShort(let id): #expect(drink.missing.map(\.id) == [id])
            case .winterHot: #expect(drink.recipe.ice == .hot && climate == .north && (today.month == 12 || today.month < 3))
            case .winter: #expect(climate == .north && (today.month == 12 || today.month < 3))
            case .summer: #expect(climate == .tropics)
            case .lighter: Issue.record("Nothing without alcohol is said to be lighter")
            default: break
            }
            #expect(promised.isEmpty || promised[1] == pick)
            promised = plan
            shown.append(pick)
            if offset % 5 == 0 { had.append((today, offset % 10 == 0 ? drink.recipe.cocktailID : "mojito")) }
        }
        #expect(Set(shown.map(\.recipe)).count >= 16)
    }
}
