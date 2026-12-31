import Catalog
import CoreData
import Engine
import Foundation
import Ink
import Observation
import os
import Screens
import SwiftData
import SwiftUI
import UIKit
import WidgetKit

/// Instruments' Points of Interest shows each commit, reload and next-bottle ranking.
private let signposter = OSSignposter(subsystem: "com.ziweiliu.xiaojiudan", category: .pointsOfInterest)

/// Single source of truth for the UI: reads stored data, derives the personal menu, applies user actions.
/// A write re-reads only the tables it touched, and the menu and suggestions rebuild only when what they are made from changed.
@MainActor
@Observable
final class AppModel {
    let baseCatalog: Catalog
    let practiceBook = CoastPassport()
    let party = PartyBook()
    /// Retained so the context stays valid for the model's whole lifetime.
    let container: ModelContainer
    private let context: ModelContext
    private let publishesWidgetSnapshot: Bool

    /// Bundled catalog plus the user's custom ingredients.
    private(set) var catalog: Catalog
    private(set) var pantry = Pantry()
    private(set) var cabinet: [CabinetEntry] = []
    /// Cabinet ids that are stored but not in this device's catalog yet (a custom ingredient still syncing,
    /// or a newer app version's catalog). Never shown, never deleted by editing the cabinet.
    private(set) var unknownCabinetIDs: Set<String> = []
    private(set) var shopping: [ShoppingEntry] = []
    private(set) var preferredVersions: [String: String] = [:]
    private(set) var favorites: Set<String> = []
    private(set) var favoriteRecipes: [Recipe] = []
    /// Journal entries, newest first. `photo` holds the small list thumbnail; see `fullPhoto(for:)`.
    private(set) var logs: [LogEntry] = [] {
        didSet {
            lastLikedRecipe = logs.first { $0.rating >= 4 && $0.snapshot != nil }?.snapshot
            markDays()
        }
    }
    /// What was poured, a row to a day, newest first.
    private(set) var pours: [Pour] = [] { didSet { markDays() } }
    /// Journal entries an evening with friends wrote. They are not what the reader drank.
    private(set) var served: Set<UUID> = []
    /// Every day something was poured or drunk. What was drunk speaks for its day; what friends were served only for an empty one.
    private(set) var days: [Day: DayMark] = [:]
    /// What each month was painted from, newest first.
    private(set) var months: [MonthPage] = []
    /// Today's drink and the next few days', today first.
    private(set) var picks: [DailyPick] = []
    /// What the journal says the reader has drunk, without what friends were served; these have their colour on the card (`ColourScreen`).
    private(set) var hadCocktails: Set<String> = []
    /// Journal writes already rebuild the date-ordered entries. Avoid searching
    /// them again on each home update, including while a postcard arrives.
    private(set) var lastLikedRecipe: RecipeSnapshot?
    private(set) var drinkMenus: [DrinkMenu] = [] { didSet { markDays() } }
    private(set) var menu: MenuBuilder.Menu
    /// The whole catalog sorted and grouped for 配方, plus off-menu drinks for search, rebuilt with `menu`.
    private(set) var menuPage: MenuScreen.Model
    /// Ranked off the main actor after the first time; see `rankInBackground`.
    private(set) var suggestions: [BottleSuggestion] = []
    /// How many more drinks the everyday things would make; nil while it is worked out.
    private(set) var everydayGain: Int?
    @ObservationIgnored private var everydayCount: Task<Void, Never>?
    /// 设置 › 每天那杯不含酒精: only the day's drink; every recipe is on the card either way. Kept on this device, like the volume unit.
    var dailyIsAlcoholFree: Bool {
        didSet {
            guard dailyIsAlcoholFree != oldValue else { return }
            L10n.defaults.set(dailyIsAlcoholFree, forKey: Self.dailyIsAlcoholFreeKey)
            planPicks(afresh: true)
            publishWidgetSnapshot()
        }
    }
    static let dailyIsAlcoholFreeKey = "daily.alcoholFree"
    /// True when there is anything the user made, here or synced from another device.
    var hasUserData: Bool {
        !practiceBook.seen.isEmpty || L10n.defaults.object(forKey: CoastSession.saveKey) != nil ||
            drinkMenus.contains { !DefaultDrinkMenus.isUnedited($0) } || !cabinet.isEmpty ||
            !unknownCabinetIDs.isEmpty || !logs.isEmpty || !pours.isEmpty || !shopping.isEmpty || catalog.recipes.contains(where: \.isPersonal)
    }

    /// The latest next-bottle ranking, running or done.
    @ObservationIgnored private(set) var ranking: Task<Void, Never>?
    @ObservationIgnored private var remoteChanges: Task<Void, Never>?
    @ObservationIgnored private var pendingReload: Task<Void, Never>?
    /// Counts this app's own writes, so a reload that read the store before one of them is not applied over it.
    @ObservationIgnored private var writes = 0
    /// The user's own ingredients and recipes as last read; `catalog` is rebuilt only when they change.
    @ObservationIgnored private var additions = Additions()
    /// Already in descending edit order. Only requested when opening the private volume.
    var creations: [Recipe] { additions.recipes }
    private(set) var recipeRevisions: [String: Date] = [:]

    /// readCatalog appends the private volume in publication order. Reuse
    /// its index when returning to a particular page from the counter.
    func creationPage(_ id: String) -> Int? {
        guard let offset = catalog.index(ofRecipe: id) else { return nil }
        let page = offset - baseCatalog.recipes.count
        return creations.indices.contains(page) && creations[page].id == id ? page : nil
    }
    /// What `menu` and `suggestions` were last derived from; see `derive()`.
    @ObservationIgnored private var menuInputs: MenuInputs?
    @ObservationIgnored private var suggestionInputs: SuggestionInputs?
    /// Decoded journal snapshots by entry; see `snapshot(of:from:)`.
    @ObservationIgnored private var snapshots: [UUID: (data: Data, snapshot: RecipeSnapshot?)] = [:]

    init(container: ModelContainer, catalog: Catalog = .shared, publishesWidgetSnapshot: Bool = true) {
        baseCatalog = catalog
        self.catalog = catalog
        self.container = container
        self.publishesWidgetSnapshot = publishesWidgetSnapshot
        context = container.mainContext
        menu = MenuBuilder.Menu(ready: [], almost: [], all: [])
        menuPage = MenuScreen.Model(drinks: [], catalog: catalog)
        dailyIsAlcoholFree = L10n.defaults.bool(forKey: Self.dailyIsAlcoholFreeKey)
        reload()
        if additions == Additions() { practiceBook.readLetters(in: catalog) }
        observeRemoteChanges()
    }

    // MARK: Reading

    /// A stored table. Each write names the ones it touched, so it re-reads only those.
    enum Table: CaseIterable {
        /// Custom ingredients and personal recipes, which extend the bundled catalog.
        case catalog
        case preferences, cabinet, shopping, favorites, journal, drinkMenus, pours
    }

    /// Re-reads everything from the store, then rebuilds whatever depends on something that changed.
    func reload() { apply(StoreRead(writes: writes, journal: Self.journal(in: context))) }

    private func read(_ tables: Set<Table>) {
        if tables.contains(.catalog) { readCatalog() }
        if tables.contains(.drinkMenus) { readDrinkMenus() }
        if tables.contains(.preferences) { readPreferences() }
        // Cabinet and shopping entries carry their ingredient from the catalog.
        if tables.contains(.cabinet) || tables.contains(.catalog) { readCabinet() }
        if tables.contains(.shopping) || tables.contains(.catalog) { readShopping() }
        if tables.contains(.favorites) { update(\.favorites, to: Set(fetch(StoredFavorite.self).map(\.recipeID))) }
        // Resolve once per store change. Chapter switches and scrolling only access indexed rows.
        if tables.contains(.favorites) || tables.contains(.catalog) {
            update(\.favoriteRecipes, to: favorites.sorted().compactMap(catalog.recipe))
        }
        if tables.contains(.pours) { readPours() }
        if tables.contains(.journal) { readJournal(Self.journal(in: context)) }
    }

    private struct Additions: Equatable {
        var ingredients: [Ingredient] = []
        var recipes: [Recipe] = []
    }

    private func readCatalog() {
        let ingredients = fetch(StoredCustomIngredient.self).uniqued(by: \.identifier).map { stored -> Ingredient in
            let draft = CustomIngredientDraft(name: stored.name, kind: IngredientKind(rawValue: stored.kind) ?? .pantry,
                                              parent: stored.parentID.map { IngredientID($0) }, abv: stored.abv)
            return draft.makeIngredient(id: IngredientID(stored.identifier), catalog: baseCatalog)
        }
        let storedRecipes = fetch(StoredRecipe.self, sort: [SortDescriptor(\.modifiedAt, order: .reverse)]).uniqued(by: \.identifier)
        update(\.recipeRevisions, to: Dictionary(uniqueKeysWithValues: storedRecipes.map { ($0.identifier, $0.modifiedAt) }))
        let recipes = storedRecipes.compactMap {
            try? JSONDecoder().decode(Recipe.self, from: $0.payload)
        }
        let read = Additions(ingredients: ingredients, recipes: recipes)
        guard read != additions else { return }
        additions = read
        catalog = Catalog(ingredients: Array(baseCatalog.ingredients.values) + ingredients, products: baseCatalog.products,
                          recipes: baseCatalog.recipes + recipes)
        practiceBook.readLetters(in: catalog)
    }

    private func readPreferences() {
        update(\.preferredVersions, to: Dictionary(uniqueKeysWithValues: fetch(StoredRecipePreference.self, sort: [SortDescriptor(\.modifiedAt, order: .reverse)])
            .uniqued(by: \.cocktailID).map { ($0.cocktailID, $0.recipeID) }))
    }

    private func readCabinet() {
        var unknown = Set<String>()
        let grouped = Dictionary(grouping: fetch(StoredItem.self, sort: [SortDescriptor(\.addedAt)]), by: \.ingredientID)
        let entries = grouped.keys.sorted().compactMap { id -> CabinetEntry? in
            guard let ingredient = catalog[IngredientID(id)], let items = grouped[id], let first = items.first else {
                unknown.insert(id); return nil
            }
            let brands = Array(Set(items.compactMap(\.brand).filter { !$0.isEmpty })).sorted()
            let bottles = Dictionary(grouping: items, by: { ($0.brand ?? "").lowercased() })
                .sorted { $0.key < $1.key }.map { _, copies -> CabinetBottle in
                    let item = copies[0]
                    let product = catalog.product(brand: item.brand, ingredient: ingredient.id,
                                                  productID: copies.compactMap(\.productID).first)
                    return CabinetBottle(brand: item.brand, product: product, isRunningLow: copies.allSatisfy(\.isRunningLow))
                }
            return CabinetEntry(ingredient: ingredient, brand: brands.isEmpty ? nil : brands.joined(separator: " / "),
                                isRunningLow: items.allSatisfy(\.isRunningLow), addedAt: first.addedAt,
                                product: bottles.count == 1 ? bottles[0].product : nil, bottles: bottles)
        }
        update(\.cabinet, to: entries)
        update(\.unknownCabinetIDs, to: unknown)
        update(\.pantry, to: Pantry(owned: Set(entries.map(\.ingredient.id))))
    }

    private func readShopping() {
        update(\.shopping, to: fetch(StoredShoppingItem.self, sort: [SortDescriptor(\.addedAt)]).uniqued(by: \.ingredientID).compactMap { item in
            guard let ingredient = catalog[IngredientID(item.ingredientID)] else { return nil }
            return ShoppingEntry(ingredient: ingredient, reason: item.reason, addedAt: item.addedAt)
        })
    }

    /// A journal entry copied out of the store, so the journal can be read on any context. The snapshot is decoded later.
    fileprivate struct JournalRow: Sendable {
        var entry: LogEntry
        var snapshot: Data?

        init(_ log: StoredLog) {
            entry = LogEntry(id: log.identifier, recipeID: log.recipeID, title: log.title, date: log.date, rating: log.rating,
                             note: log.note, tags: log.tags, photo: log.thumbnail)
            snapshot = log.recipeSnapshot
        }
    }

    /// Newest first.
    nonisolated private static func journal(in context: ModelContext) -> [JournalRow] {
        ((try? context.fetch(FetchDescriptor<StoredLog>(sortBy: [SortDescriptor(\.date, order: .reverse)]))) ?? []).map(JournalRow.init)
    }

    @concurrent nonisolated private static func journal(in container: ModelContainer) async -> [JournalRow] {
        journal(in: ModelContext(container))
    }

    /// One entry per id.
    private func readJournal(_ rows: [JournalRow]) {
        var seen = Set<UUID>()
        let entries = rows.filter { seen.insert($0.entry.id).inserted }.map(entry)
        snapshots = snapshots.filter { seen.contains($0.key) }
        update(\.logs, to: entries)
    }

    /// After the app itself wrote one entry: reads just that entry back into its place, rather than the whole journal.
    private func readJournalEntry(_ id: UUID) {
        var entries = logs.filter { $0.id != id }
        if let row = storedLogs(id).first.map(JournalRow.init) {
            let entry = entry(row)
            entries.insert(entry, at: entries.firstIndex { $0.date < entry.date } ?? entries.endIndex)
        } else {
            snapshots[id] = nil
        }
        update(\.logs, to: entries)
    }

    private func entry(_ row: JournalRow) -> LogEntry {
        var entry = row.entry
        entry.snapshot = snapshot(of: entry.id, from: row.snapshot)
        return entry
    }

    /// A journal entry's recipe snapshot, decoded once for as long as its stored bytes stay the same.
    private func snapshot(of id: UUID, from data: Data?) -> RecipeSnapshot? {
        guard let data else { return nil }
        if let cached = snapshots[id], cached.data == data { return cached.snapshot }
        let snapshot = try? JSONDecoder().decode(RecipeSnapshot.self, from: data)
        snapshots[id] = (data, snapshot)
        return snapshot
    }

    /// Assigns only real changes, so views reading an unchanged value are left alone.
    private func update<Value: Equatable>(_ property: ReferenceWritableKeyPath<AppModel, Value>, to value: Value) {
        if self[keyPath: property] != value { self[keyPath: property] = value }
    }

    // MARK: Deriving

    private struct MenuInputs: Equatable {
        var additions: Additions
        var pantry: Pantry
        var preferred: [String: String]
        var day: Int
    }

    private struct SuggestionInputs: Equatable {
        var additions: Additions
        var pantry: Pantry
        var taste: [Flavor: Double]
    }

    /// Rebuilds the menu and the next-bottle suggestions, each only when what it is made from changed.
    /// The menu also rebuilds on a new day, since tonight's pick rotates daily.
    private func derive() {
        let now = Date.now
        let menuInputs = MenuInputs(additions: additions, pantry: pantry, preferred: preferredVersions, day: MenuBuilder.dayNumber(of: now))
        if menuInputs != self.menuInputs {
            self.menuInputs = menuInputs
            menu = MenuBuilder(catalog: catalog).menu(for: pantry, on: now, preferred: preferredVersions, includesNonAlcoholic: true)
            menuPage = MenuScreen.Model(drinks: menu.all, offMenu: menu.nonAlcoholic, catalog: catalog, cabinetMatches: menu.ready + menu.almost)
            planPicks()
            publishWidgetSnapshot()
            countEveryday()
        }
        let suggestionInputs = SuggestionInputs(additions: additions, pantry: pantry, taste: taste)
        if suggestionInputs != self.suggestionInputs {
            let isFirst = self.suggestionInputs == nil
            self.suggestionInputs = suggestionInputs
            let advisor = NextBottleAdvisor(catalog: catalog)
            // At launch the first screen comes up complete; later rankings must not hold up the tap that caused them.
            if isFirst {
                suggestions = Self.rank(advisor, for: pantry, taste: suggestionInputs.taste)
            } else {
                rankInBackground(advisor, for: pantry, taste: suggestionInputs.taste)
            }
        }
    }

    /// Until the new ranking arrives, the current one stays up minus what is now in the cabinet itself, so the list never
    /// blanks. What a purchase only covers (whiskey, once bourbon is in) leaves with the new ranking: dropping it now
    /// would show the old runner-up for a moment before the new first choice.
    private func rankInBackground(_ advisor: NextBottleAdvisor, for pantry: Pantry, taste: [Flavor: Double]) {
        update(\.suggestions, to: suggestions.filter { !pantry.owned.contains($0.ingredient) })
        ranking?.cancel()
        ranking = Task { [weak self, previous = ranking] in
            // One ranking at a time: a superseded one finishes unseen, and one superseded while waiting never starts.
            await previous?.value
            guard !Task.isCancelled else { return }
            let ranked = await Self.rankOffMain(advisor, for: pantry, taste: taste)
            guard !Task.isCancelled else { return }
            // Lands after the tap that asked for it, outside that tap's animation, so it brings its own: the cabinet's hand-over curve.
            withAnimation(.easeOut(duration: 0.35)) { self?.update(\.suggestions, to: ranked) }
        }
    }

    @concurrent nonisolated private static func rankOffMain(_ advisor: NextBottleAdvisor, for pantry: Pantry, taste: [Flavor: Double]) async -> [BottleSuggestion] {
        rank(advisor, for: pantry, taste: taste)
    }

    nonisolated private static func rank(_ advisor: NextBottleAdvisor, for pantry: Pantry, taste: [Flavor: Double]) -> [BottleSuggestion] {
        signposter.withIntervalSignpost("Next bottle", id: signposter.makeSignpostID()) {
            advisor.suggestions(for: pantry, limit: 6, includesNonAlcoholic: true, weight: weight(taste))
        }
    }

    /// Counted as the shelf counts, so the number that was promised is the one that is reached. Not worth it when the
    /// things are mostly there.
    private func countEveryday() {
        everydayCount?.cancel()
        let missing = Kitchen.items().filter { !pantry.owned.contains($0) }
        guard missing.count > 3 else { update(\.everydayGain, to: nil); return }
        var stocked = pantry
        stocked.owned.formUnion(missing)
        let builder = MenuBuilder(catalog: catalog), now = Set(menu.colourReady.map(\.recipe.swatchID)).count
        everydayCount = Task { [weak self] in
            let then = await Self.countReady(builder, for: stocked)
            guard !Task.isCancelled else { return }
            self?.update(\.everydayGain, to: max(0, then - now))
        }
    }

    @concurrent nonisolated private static func countReady(_ builder: MenuBuilder, for pantry: Pantry) async -> Int {
        Set(builder.menu(for: pantry, includesNonAlcoholic: true).colourReady.map(\.recipe.swatchID)).count
    }

    /// Tonight's pick rotates daily; call when the app comes back to the foreground.
    func refreshIfNewDay() {
        derive()
        if picks.first?.day != Day() { planPicks(); publishWidgetSnapshot() }
    }

    /// Today's drink stays for the day whatever else changes; the days after it follow what is known now. Only the choice of a day's
    /// drink without alcohol reaches today's too (`afresh`), as long as nobody has begun on it.
    private func planPicks(afresh: Bool = false) {
        let today = Day()
        var kept = picks.first { $0.day == today } ?? (publishesWidgetSnapshot ? Self.keptPick() : nil)
        if let pick = kept, !hasBegun(pick) {
            let isAlcoholFree = catalog.recipe(pick.recipe)?.isNonAlcoholic == true
            if afresh || dailyIsAlcoholFree && !isAlcoholFree { kept = nil }
        }
        let since = today.adding(-28)
        let recent = days.values.filter { $0.day >= since && $0.day < today }.compactMap { $0.recipe?.cocktailID }
        let last = days.values.filter { $0.isDrunk && $0.day < today }.max { $0.day < $1.day }
        let strength = last?.recipe.map { (day: last!.day, abv: self.strength(of: $0).abv) }
        let printed = menu.all.filter { PaintDrink.isPrinted($0.recipe) }
        if dailyIsAlcoholFree {
            let shown = ((publishesWidgetSnapshot ? Self.shownPicks : []) + picks).filter { $0.day < today && $0.day >= today.adding(-28) }
            let had = days.values.compactMap { mark in mark.recipe.map { (day: mark.day, cocktail: $0.cocktailID) } }
            let daily = DailyDrink.withoutAlcohol(catalog: catalog, drinks: printed, shown: shown, had: had, liked: favoriteRecipes, today: today)
            update(\.picks, to: daily.plan(from: today, days: 7, keeping: kept))
            if publishesWidgetSnapshot { Self.shownPicks = shown + picks }
        } else {
            let daily = DailyDrink(catalog: catalog, drinks: printed, recent: Set(recent), liked: favoriteRecipes, last: strength)
            update(\.picks, to: daily.plan(from: today, days: 7, keeping: kept))
        }
        guard publishesWidgetSnapshot, let first = picks.first, let data = try? JSONEncoder().encode(first) else { return }
        L10n.defaults.set(data, forKey: Self.pickKey)
    }

    /// Poured, drunk, or with something in the glass already.
    private func hasBegun(_ pick: DailyPick) -> Bool {
        if let mark = days[pick.day], !mark.isServed { return true }
        return PaintStage.shared.drink?.id == pick.recipe && PaintStage.shared.poured > 0
    }

    /// The days' drinks as they were planned, for as long as they should not come back.
    private static var shownPicks: [DailyPick] {
        get { L10n.defaults.data(forKey: LocalUserData.shownPicksKey).flatMap { try? JSONDecoder().decode([DailyPick].self, from: $0) } ?? [] }
        set { L10n.defaults.set(try? JSONEncoder().encode(newValue), forKey: LocalUserData.shownPicksKey) }
    }

    private static var monthStyles: [String: String] { L10n.defaults.dictionary(forKey: LocalUserData.monthStylesKey) as? [String: String] ?? [:] }

    func repaint(_ month: MonthPage, _ style: DrinkMenu.PosterStyle) {
        guard let index = months.firstIndex(where: { $0.id == month.id }) else { return }
        var styles = Self.monthStyles
        styles[String(month.id)] = style == .window ? nil : style.rawValue
        L10n.defaults.set(styles, forKey: LocalUserData.monthStylesKey)
        months[index].style = style
    }

    static let pickKey = "today.pick.v1"
    private static func keptPick() -> DailyPick? {
        let kept = L10n.defaults.data(forKey: pickKey).flatMap { try? JSONDecoder().decode(DailyPick.self, from: $0) }, today = Day()
        // On a new day it is the one the widget shows and the reminder has already named.
        return kept?.day == today ? kept : TonightSnapshot.load().picks?.first { $0.day == today } ?? kept
    }

    /// Keeps the home-screen widget in step with the cabinet.
    private func publishWidgetSnapshot() {
        guard publishesWidgetSnapshot else { return }
        remind()
        let snapshot = TonightSnapshot(readyIDs: MenuBuilder.naturalOrder(menu.ready).map(\.recipe.id),
                                       swapCount: menu.ready.count(where: \.usesSubstitute), cabinetCount: cabinet.count, updatedAt: .now,
                                       picks: picks, poured: pours.first.flatMap { $0.day == Day() ? $0.recipeID : nil },
                                       isAlcoholFree: dailyIsAlcoholFree)
        let previous = TonightSnapshot.load()
        guard previous.readyIDs != snapshot.readyIDs || previous.swapCount != snapshot.swapCount
                || previous.cabinetCount != snapshot.cabinetCount || previous.picks != snapshot.picks
                || previous.poured != snapshot.poured || previous.isAlcoholFree != snapshot.isAlcoholFree else { return }
        snapshot.save()
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// Asks for the coming days' reminders again, or takes them back.
    func remind() {
        guard publishesWidgetSnapshot else { return }
        DailyReminder.schedule(picks, poured: pours.first?.day == Day(), catalog: catalog)
    }

    /// Flavours of what the user logged highly or saved, counted.
    private var taste: [Flavor: Double] {
        var taste: [Flavor: Double] = [:]
        for log in logs.prefix(60) where log.rating >= 4 {
            for flavor in log.recipeID.flatMap(catalog.recipe)?.flavors ?? [] { taste[flavor, default: 0] += 1 }
        }
        for id in favorites {
            for flavor in catalog.recipe(id)?.flavors ?? [] { taste[flavor, default: 0] += 1 }
        }
        return taste
    }

    /// Favours drinks that share flavours with the user's taste.
    nonisolated private static func weight(_ taste: [Flavor: Double]) -> (Recipe) -> Double {
        let total = max(taste.values.reduce(0, +), 1)
        return { recipe in 1 + recipe.flavors.reduce(0) { $0 + (taste[$1] ?? 0) } / total }
    }

    /// How many drinks a hypothetical cabinet could make; used for the picker's live count.
    func readyCount(owning ids: Set<IngredientID>) -> Int {
        let matcher = Matcher(catalog: catalog)
        let index = matcher.index(for: Pantry(owned: ids))
        return Set(catalog.recipes.filter { matcher.match($0, index: index).canMake }.map(\.cocktailID)).count
    }

    /// Something at home that already does this ingredient's job ("你有伦敦干金酒，可以直接用"), when it is not owned itself.
    func coveringIngredient(for id: IngredientID) -> Ingredient? {
        guard !pantry.owned.contains(id),
              let owned = Matcher(catalog: catalog).index(for: pantry).covering(id), owned != id else { return nil }
        return catalog[owned]
    }

    func lines(for recipe: Recipe) -> [LineMatch] { Matcher(catalog: catalog).match(recipe, pantry: pantry).lines }

    func strength(of recipe: Recipe) -> Strength { StrengthEstimator(catalog: catalog).estimate(recipe) }

    var onShoppingList: Set<IngredientID> { Set(shopping.map(\.ingredient.id)) }

    // MARK: Cabinet

    /// Adds ingredients. Never removes anything, so it is safe to call over data still arriving from iCloud.
    func add(_ ids: some Sequence<IngredientID>, brands: [IngredientID: String] = [:], purchased: Bool = true) {
        let ids = Set(ids)
        let owned = pantry.owned
        for id in ids where !owned.contains(id) && catalog[id] != nil {
            context.insert(StoredItem(ingredientID: id.rawValue, brand: brands[id],
                                      productID: catalog.product(brand: brands[id], ingredient: id)?.id))
        }
        // Marking an ingredient on a swatch says nothing about a planned purchase.
        guard purchased else { commit([.cabinet]); return }
        // Buying something removes it from the shopping list, and a restocked bottle is no longer running low.
        let added = Set(ids.map(\.rawValue))
        for item in fetch(StoredShoppingItem.self) where added.contains(item.ingredientID) { context.delete(item) }
        for item in fetch(StoredItem.self) where added.contains(item.ingredientID) && item.isRunningLow { item.isRunningLow = false }
        commit([.cabinet, .shopping])
    }

    struct Bottle: Identifiable {
        var ingredient: IngredientID
        var brand: String
        var isRunningLow: Bool
        var id: String { ingredient.rawValue + "|" + brand.lowercased() }
    }

    func bottles(for ingredient: IngredientID) -> [Bottle] {
        var seen = Set<String>()
        return fetch(StoredItem.self, sort: [SortDescriptor(\.addedAt)]).compactMap { item in
            guard item.ingredientID == ingredient.rawValue else { return nil }
            let bottle = Bottle(ingredient: ingredient, brand: item.brand ?? "", isRunningLow: item.isRunningLow)
            return seen.insert(bottle.id).inserted ? bottle : nil
        }
    }

    /// Confirmation is explicit in the scan review. Several brands of one material can coexist.
    func addBottle(_ id: IngredientID, brand: String) {
        guard catalog[id] != nil else { return }
        let name = brand.trimmingCharacters(in: .whitespacesAndNewlines)
        let items = fetch(StoredItem.self).filter { $0.ingredientID == id.rawValue }
        if let existing = items.first(where: { ($0.brand ?? "").localizedCaseInsensitiveCompare(name) == .orderedSame }) {
            existing.isRunningLow = false
            existing.productID = existing.productID ?? catalog.product(brand: name, ingredient: id)?.id
        } else if let unnamed = items.first(where: { ($0.brand ?? "").isEmpty }) {
            unnamed.brand = name.isEmpty ? nil : name; unnamed.isRunningLow = false
            unnamed.productID = catalog.product(brand: name, ingredient: id)?.id
        } else {
            context.insert(StoredItem(ingredientID: id.rawValue, brand: name.isEmpty ? nil : name,
                                      productID: catalog.product(brand: name, ingredient: id)?.id))
        }
        for item in fetch(StoredShoppingItem.self) where item.ingredientID == id.rawValue { context.delete(item) }
        commit([.cabinet, .shopping])
    }

    func setBottle(_ bottle: Bottle, state: Int) {
        for item in fetch(StoredItem.self) where item.ingredientID == bottle.ingredient.rawValue &&
            (item.brand ?? "").localizedCaseInsensitiveCompare(bottle.brand) == .orderedSame {
            if state == 2 { context.delete(item) } else { item.isRunningLow = state == 1 }
        }
        commit([.cabinet])
    }

    /// Applies an edit made in the picker: removes only what the user un-circled, adds what they circled.
    /// Anything the picker never showed (synced meanwhile, or unknown to this catalog) is left alone.
    func applyCabinetEdit(from initial: Set<IngredientID>, to selection: Set<IngredientID>, brands: [IngredientID: String] = [:]) {
        let removed = Set(initial.subtracting(selection).map(\.rawValue))
        for item in fetch(StoredItem.self) where removed.contains(item.ingredientID) { context.delete(item) }
        add(selection.subtracting(initial), brands: brands)
    }

    /// Takes every brand of these out of the cabinet.
    func remove(_ ids: some Sequence<IngredientID>) {
        let removed = Set(ids.map(\.rawValue))
        for item in fetch(StoredItem.self) where removed.contains(item.ingredientID) { context.delete(item) }
        commit([.cabinet])
    }

    /// Marks every brand of these as running low, or not.
    func setRunningLow(_ ids: some Sequence<IngredientID>, _ isRunningLow: Bool) {
        let marked = Set(ids.map(\.rawValue))
        for item in fetch(StoredItem.self) where marked.contains(item.ingredientID) { item.isRunningLow = isRunningLow }
        commit([.cabinet])
    }

    /// Flips the mark as the cabinet shows it: running low only when every brand is.
    func toggleRunningLow(_ id: IngredientID) {
        setRunningLow([id], !(cabinet.first { $0.id == id }?.isRunningLow ?? false))
    }

    /// Drinks makeable now that would not be without these.
    func drinksLost(removing ids: Set<IngredientID>) -> Int {
        readyCount(owning: pantry.owned) - readyCount(owning: pantry.owned.subtracting(ids))
    }

    // MARK: Shopping list

    /// `allowOwned` lets a bottle that is running low go on the list for restocking.
    func addToShoppingList(_ id: IngredientID, reason: String? = nil, allowOwned: Bool = false, updatingReason: Bool = false) {
        let saved = reason.map(ShoppingReason.storing)
        if onShoppingList.contains(id) {
            guard updatingReason else { return }
            for item in fetch(StoredShoppingItem.self) where item.ingredientID == id.rawValue { item.reason = saved }
        } else {
            guard allowOwned || !pantry.owned.contains(id) else { return }
            context.insert(StoredShoppingItem(ingredientID: id.rawValue, reason: saved))
        }
        commit([.shopping])
    }

    func removeFromShoppingList(_ id: IngredientID) {
        for item in fetch(StoredShoppingItem.self) where item.ingredientID == id.rawValue { context.delete(item) }
        commit([.shopping])
    }

    /// "Bought it": moves these from the list into the cabinet, in one write.
    func markBought(_ ids: Set<IngredientID>) { add(ids) }

    // MARK: Favourites

    func isFavorite(_ recipeID: String) -> Bool { favorites.contains(recipeID) }

    func toggleFavorite(_ recipeID: String) {
        let existing = fetch(StoredFavorite.self).filter { $0.recipeID == recipeID }
        if existing.isEmpty { context.insert(StoredFavorite(recipeID: recipeID)) } else { existing.forEach(context.delete) }
        commit([.favorites])
    }

    // MARK: Journal

    @discardableResult
    func log(_ recipe: Recipe?, title: String, draft: LogDraft, editing id: UUID? = nil) -> UUID {
        saveLog(recipe, title: title, draft: draft, editing: id).id
    }

    struct LogSaveResult { let id: UUID; let saved: Bool }

    /// Reports the actual local save result. A failed write restores only this entry, never the whole shared context.
    /// The optional writer lets the failure path be exercised without filling the device's disk.
    func saveLog(_ recipe: Recipe?, title: String, draft: LogDraft, editing id: UUID? = nil, keeping version: Recipe? = nil,
                 persist: (() throws -> Void)? = nil) -> LogSaveResult {
        let stored: StoredLog
        let previous: LogWrite?
        if let id, let existing = storedLogs(id).first {
            stored = existing
            previous = LogWrite(existing)
        } else {
            previous = nil
            stored = StoredLog(recipeID: recipe?.id, title: title, date: draft.date)
            context.insert(stored)
        }
        // Old entries without snapshots remain explicitly historical; editing notes never invents a recipe. What one tap put
        // down has only the recipe as printed, and takes the drink as it was really made.
        let isTap = id != nil && id == tapped
        if id == nil || isTap {
            stored.recipeSnapshot = draft.snapshot.flatMap { try? JSONEncoder().encode($0) }
        }
        stored.recipeID = recipe?.id
        stored.title = title
        stored.date = draft.date
        stored.rating = draft.rating
        stored.note = draft.note.trimmingCharacters(in: .whitespacesAndNewlines)
        stored.tags = draft.tags.map { JournalTag(stored: $0).stored }
        // Only touch the photo when it changed, so a text edit does not re-upload it to iCloud.
        if stored.photo != draft.photo {
            stored.photo = draft.photo
            stored.thumbnail = draft.photo.flatMap { UIImage(data: $0)?.journalJPEG(maxDimension: 360) }
        }
        let identifier = stored.identifier
        var versionWrite: PersonalRecipeWrite?
        do {
            // Logging and “make it this way next time” are one save: a failure must leave neither a ghost entry
            // nor a silently missing favourite ratio. This also makes a retry create exactly one of each.
            if let version { versionWrite = try stagePersonalRecipe(version, prefer: true) }
            if let persist { try persist() } else { try context.save() }
            refresh {
                if versionWrite != nil { read([.catalog, .preferences]) }
                readJournalEntry(identifier)
            }
            if previous == nil { ProductAnalytics.capture(.journal) }
            // Opened and saved, it is the reader's own entry, whatever they wrote.
            if isTap { (tapped, justDrunk) = (nil, nil) }
            return LogSaveResult(id: identifier, saved: true)
        } catch {
            versionWrite?.restore(in: context)
            if let previous { previous.restore(stored) } else { context.delete(stored) }
            return LogSaveResult(id: identifier, saved: false)
        }
    }

    private struct LogWrite {
        let recipeID: String?, title: String, date: Date, rating: Int, note: String
        let tags: [String], photo: Data?, thumbnail: Data?, recipeSnapshot: Data?
        init(_ log: StoredLog) {
            recipeID = log.recipeID; title = log.title; date = log.date; rating = log.rating; note = log.note
            tags = log.tags; photo = log.photo; thumbnail = log.thumbnail; recipeSnapshot = log.recipeSnapshot
        }
        func restore(_ log: StoredLog) {
            log.recipeID = recipeID; log.title = title; log.date = date; log.rating = rating; log.note = note
            log.tags = tags; log.photo = photo; log.thumbnail = thumbnail; log.recipeSnapshot = recipeSnapshot
        }
    }

    /// The original journal photo, read from the store only when a page needs it.
    func fullPhoto(for id: UUID) -> Data? { storedLogs(id).first?.photo }

    /// The entry with its full-size photo, for sharing.
    func fullEntry(_ entry: LogEntry) -> LogEntry {
        var full = entry
        full.photo = fullPhoto(for: entry.id) ?? entry.photo
        return full
    }

    func deleteLog(_ id: UUID) {
        for log in storedLogs(id) { context.delete(log) }
        commit { readJournalEntry(id) }
    }

    /// Every stored copy of an entry (sync can duplicate one), newest first as the journal reads them.
    private func storedLogs(_ id: UUID) -> [StoredLog] {
        let descriptor = FetchDescriptor<StoredLog>(predicate: #Predicate { $0.identifier == id }, sortBy: [SortDescriptor(\.date, order: .reverse)])
        return (try? context.fetch(descriptor)) ?? []
    }

    // MARK: The day's glass

    struct Pour: Equatable, Sendable {
        var day: Day, recipeID: String, title: String, colors: [String]
    }

    private func readPours() {
        let rows = fetch(StoredPour.self, sort: [SortDescriptor(\.pouredAt, order: .reverse)]).uniqued(by: \.day)
        update(\.pours, to: rows.compactMap { row in
            Day(row.day).map { Pour(day: $0, recipeID: row.recipeID, title: row.title, colors: row.colors) }
        }.sorted { $0.day > $1.day })
    }

    private func markDays() {
        let poured = pours.map { DayMark(day: $0.day, title: $0.title, recipe: catalog.recipe($0.recipeID), colors: $0.colors, isDrunk: false) }
        update(\.served, to: LogEntry.served(in: logs, menus: drinkMenus))
        let logged = logs.map { log in
            let recipe = log.recordedRecipe(in: catalog)
            return DayMark(day: Day(log.date), title: log.title, recipe: recipe, colors: recipe?.look.colors ?? [], isDrunk: true, isServed: served.contains(log.id),
                           note: log.id)
        }
        update(\.hadCocktails, to: Set(logged.lazy.filter { !$0.isServed }.compactMap { $0.recipe?.swatchID }))
        update(\.days, to: DayMark.days(poured: poured, logged: logged))
        let styles = Self.monthStyles
        update(\.months, to: MonthPage.pages(of: poured + logged).map { page in
            guard let style = styles[String(page.id)].flatMap(DrinkMenu.PosterStyle.init) else { return page }
            var page = page
            page.style = style
            return page
        })
    }

    /// A glass was filled by hand: it is the day's, until another one is.
    func pour(_ recipe: Recipe, on day: Day = Day()) {
        guard pours.first(where: { $0.day == day })?.recipeID != recipe.id else { return }
        let rows = fetch(StoredPour.self).filter { $0.day == day.key }
        if let row = rows.first {
            (row.recipeID, row.title, row.colors, row.pouredAt) = (recipe.id, recipe.name, recipe.look.colors, .now)
            rows.dropFirst().forEach(context.delete)
        } else {
            context.insert(StoredPour(day: day.key, recipeID: recipe.id, title: recipe.name, colors: recipe.look.colors))
        }
        commit([.pours])
        publishWidgetSnapshot()
    }

    /// Today's entry for a drink, if the reader already said they had it, in whichever version they made it.
    func drunkToday(_ recipe: Recipe) -> LogEntry? {
        let today = Day()
        return logs.first { Day($0.date) == today && !served.contains($0.id) && $0.recordedRecipe(in: catalog)?.cocktailID == recipe.cocktailID }
    }

    /// The entry one tap made for the glass that is now being written about: the same drink, at about the same time, with
    /// nothing in it yet. Every other entry is a glass of its own, and is left as it is.
    func awaitsWords(_ recipe: Recipe, at date: Date) -> LogEntry? {
        guard let tapped, let entry = logs.first(where: { $0.id == tapped }), !served.contains(tapped),
              entry.recordedRecipe(in: catalog)?.cocktailID == recipe.cocktailID, abs(entry.date.timeIntervalSince(date)) < 3 * 3600,
              entry.rating == 0, entry.note.isEmpty, entry.tags.isEmpty, entry.photo == nil else { return nil }
        return entry
    }

    static let tapKey = "today.tap.v1"
    /// Which entry was made by one tap, and nobody has written in since. The next launch still knows.
    private(set) var tapped: UUID? {
        get { L10n.defaults.string(forKey: Self.tapKey).flatMap(UUID.init) }
        set { L10n.defaults.set(newValue?.uuidString, forKey: Self.tapKey) }
    }

    /// "真喝了一杯": one entry, to which a photo or a line can be added later.
    @discardableResult func drink(_ recipe: Recipe) -> Bool {
        guard drunkToday(recipe) == nil else { return true }
        let result = saveLog(recipe, title: recipe.name, draft: LogDraft(snapshot: snapshot(of: recipe)))
        justDrunk = result.saved ? logs.first { $0.id == result.id } : nil
        tapped = justDrunk?.id
        return result.saved
    }

    /// The entry one tap has just made, as it was made. A curious tap can be taken back until anything is written into it
    /// or an evening is put away, for which the same entry may stand.
    var justDrunk: LogEntry?

    func canTakeBack(_ recipe: Recipe) -> Bool {
        guard let justDrunk, justDrunk.recipeID == recipe.id else { return false }
        return drunkToday(recipe) == justDrunk
    }

    func takeBack(_ recipe: Recipe) {
        guard canTakeBack(recipe), let id = justDrunk?.id else { return }
        (tapped, justDrunk) = (nil, nil)
        deleteLog(id)
    }

    // MARK: Custom ingredients

    func addCustomIngredient(name: String, kind: IngredientKind, parent: IngredientID?, abv: Double? = nil) -> IngredientID {
        let id = IngredientID.customPrefix + UUID().uuidString.prefix(8).lowercased()
        context.insert(StoredCustomIngredient(identifier: id, name: name, kind: kind.rawValue, parentID: parent?.rawValue, abv: abv))
        commit([.catalog])
        return IngredientID(id)
    }

    // MARK: Recipe versions

    func preferredRecipe(for id: String) -> Recipe? {
        guard let original = catalog.recipe(id) else { return nil }
        if let selected = preferredVersions[original.cocktailID].flatMap(catalog.recipe), selected.cocktailID == original.cocktailID { return selected }
        return catalog.recipe(original.cocktailID) ?? original
    }

    func selectVersion(_ recipe: Recipe) {
        storePreference(recipe)
        commit([.preferences])
    }

    private func storePreference(_ recipe: Recipe) {
        let stored = fetch(StoredRecipePreference.self).first { $0.cocktailID == recipe.cocktailID }
        if let stored { stored.recipeID = recipe.id; stored.modifiedAt = .now }
        else { context.insert(StoredRecipePreference(cocktailID: recipe.cocktailID, recipeID: recipe.id)) }
    }

    func savePersonalRecipe(_ recipe: Recipe, prefer: Bool = true, persist: (() throws -> Void)? = nil) throws {
        let write = try stagePersonalRecipe(recipe, prefer: prefer)
        do {
            try signposter.withIntervalSignpost("Commit") {
                if let persist { try persist() } else { try context.save() }
                refresh { read([.catalog, .preferences]) }
            }
        } catch {
            write.restore(in: context)
            throw error
        }
    }

    /// Stages only these two rows, retaining their pre-write values. Never roll back the shared context, which
    /// can contain another screen's pending work.
    private func stagePersonalRecipe(_ recipe: Recipe, prefer: Bool) throws -> PersonalRecipeWrite {
        guard recipe.isPersonal, !recipe.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !recipe.items.isEmpty, !recipe.steps.isEmpty,
              recipe.items.allSatisfy({ catalog[$0.ingredient] != nil && $0.amount.value.isFinite && $0.amount.value > 0 }) else {
            throw CocoaError(.validationMissingMandatoryProperty)
        }
        let data = try JSONEncoder().encode(recipe)
        let existing = fetch(StoredRecipe.self).first { $0.identifier == recipe.id }
        let stored = existing ?? StoredRecipe(identifier: recipe.id, payload: data)
        let priorPreference = prefer ? fetch(StoredRecipePreference.self).first { $0.cocktailID == recipe.cocktailID } : nil
        let preference = prefer ? (priorPreference ?? StoredRecipePreference(cocktailID: recipe.cocktailID, recipeID: recipe.id)) : nil
        let write = PersonalRecipeWrite(recipe: stored, previousRecipe: existing.map { ($0.payload, $0.modifiedAt) },
                                        preference: preference, previousPreference: priorPreference.map { ($0.recipeID, $0.modifiedAt) })
        if existing == nil { context.insert(stored) }
        stored.payload = data
        stored.modifiedAt = .now
        if let preference {
            if priorPreference == nil { context.insert(preference) }
            preference.recipeID = recipe.id
            preference.modifiedAt = .now
        }
        return write
    }

    private struct PersonalRecipeWrite {
        let recipe: StoredRecipe
        let previousRecipe: (payload: Data, modifiedAt: Date)?
        let preference: StoredRecipePreference?
        let previousPreference: (recipeID: String, modifiedAt: Date)?

        func restore(in context: ModelContext) {
            if let previousRecipe {
                recipe.payload = previousRecipe.payload
                recipe.modifiedAt = previousRecipe.modifiedAt
            } else { context.delete(recipe) }
            if let preference {
                if let previousPreference {
                    preference.recipeID = previousPreference.recipeID
                    preference.modifiedAt = previousPreference.modifiedAt
                } else { context.delete(preference) }
            }
        }
    }

    func deletePersonalRecipe(_ recipe: Recipe) {
        guard recipe.isPersonal else { return }
        for stored in fetch(StoredRecipe.self) where stored.identifier == recipe.id { context.delete(stored) }
        for pref in fetch(StoredRecipePreference.self) where pref.recipeID == recipe.id { context.delete(pref) }
        for favorite in fetch(StoredFavorite.self) where favorite.recipeID == recipe.id { context.delete(favorite) }
        commit([.catalog, .preferences, .favorites])
    }

    func snapshot(of recipe: Recipe, servings: Int = 1) -> RecipeSnapshot {
        let brands = Dictionary(cabinet.compactMap { entry -> (String, String)? in
            bottles(for: entry.ingredient.id).count == 1 ? entry.brand.map { (entry.ingredient.id.rawValue, $0) } : nil
        }, uniquingKeysWith: { first, _ in first })
        let baseline = SpecDiff.reference(for: recipe, in: catalog).map { reference in
            RecipeBaseline(recipe: reference, brands: brands, ingredients: reference.items.compactMap { catalog[$0.ingredient] })
        }
        return RecipeSnapshot(recipe: recipe, servings: servings, brands: brands,
                              ingredients: recipe.items.compactMap { catalog[$0.ingredient] }, baseline: baseline)
    }

    // MARK: Saved menus

    /// Launch-only, additive setup for new and upgrading users. Missing rows get one complete default; existing
    /// rows (including deletion receipts) are never rewritten. Failure removes only this operation's inserts.
    func addDefaultDrinkMenus(persist: (() throws -> Void)? = nil) throws {
        let known = Set(try context.fetch(FetchDescriptor<StoredDrinkMenu>()).map(\.identifier))
        let rows = try DefaultDrinkMenus.allCases.filter { !known.contains($0.id) }.map { preset in
            guard let menu = preset.make(catalog: baseCatalog) else { throw CocoaError(.validationMissingMandatoryProperty) }
            return StoredDrinkMenu(identifier: menu.id, payload: try JSONEncoder().encode(menu), modifiedAt: menu.modifiedAt)
        }
        guard !rows.isEmpty else { return }
        rows.forEach(context.insert)
        do {
            if let persist { try persist() } else { try context.save() }
            refresh { readDrinkMenus() }
        } catch {
            rows.forEach(context.delete)
            throw error
        }
    }

    private func readDrinkMenus() {
        update(\.drinkMenus, to: StoredDrinkMenu.visible(in: fetch(StoredDrinkMenu.self)).compactMap { row in
            guard var menu = try? JSONDecoder().decode(DrinkMenu.self, from: row.payload), menu.isValid,
                  menu.id == row.identifier else { return nil }
            menu.modifiedAt = row.modifiedAt
            return menu
        })
    }

    /// A failed write restores only this menu, leaving other pending user work untouched. `drinks` are journal entries of the
    /// same evening: either all of it is written, or none.
    func saveDrinkMenu(_ menu: DrinkMenu, with drinks: [StoredLog] = [], persist: (() throws -> Void)? = nil) throws {
        guard menu.isValid else { throw CocoaError(.validationMissingMandatoryProperty) }
        var menu = menu
        menu.modifiedAt = .now
        let payload = try JSONEncoder().encode(menu)
        let rows = try context.fetch(FetchDescriptor<StoredDrinkMenu>())
        guard !StoredDrinkMenu.deletedDefaultIDs(in: rows).contains(menu.id) else { throw CocoaError(.validationMissingMandatoryProperty) }
        let stored = StoredDrinkMenu.visible(in: rows).first { $0.identifier == menu.id }
        let row = stored ?? StoredDrinkMenu(identifier: menu.id, payload: payload, modifiedAt: menu.modifiedAt)
        let previous = stored.map { ($0.payload, $0.modifiedAt) }
        if stored == nil { context.insert(row) }
        row.payload = payload; row.modifiedAt = menu.modifiedAt
        drinks.forEach(context.insert)
        do {
            if let persist { try persist() } else { try context.save() }
            refresh { read(drinks.isEmpty ? [.drinkMenus] : [.drinkMenus, .journal]) }
            for _ in drinks { ProductAnalytics.capture(.journal) }
        } catch {
            if let previous { row.payload = previous.0; row.modifiedAt = previous.1 }
            else { context.delete(row) }
            drinks.forEach(context.delete)
            throw error
        }
    }

    func deleteDrinkMenu(_ id: UUID, persist: (() throws -> Void)? = nil) throws {
        let rows = try context.fetch(FetchDescriptor<StoredDrinkMenu>()).filter { $0.identifier == id }
        if DefaultDrinkMenus.ids.contains(id) {
            guard !rows.contains(where: \.isDefaultDeletion) else { return }
            let receipt = StoredDrinkMenu.deletion(ofDefault: id)
            context.insert(receipt)
            rows.forEach(context.delete)
            do {
                if let persist { try persist() } else { try context.save() }
                refresh { readDrinkMenus() }
            } catch { context.delete(receipt); rows.forEach(context.insert); throw error }
            return
        }
        for row in rows { context.delete(row) }
        do {
            if let persist { try persist() } else { try context.save() }
            refresh { readDrinkMenus() }
        }
        catch { for row in rows { context.insert(row) }; throw error }
    }

    // MARK: Data management

    /// "导出我的数据": a zip of everything the user made, built off the main thread (`DataExport`).
    func exportArchive(progress: @escaping @Sendable (Double) -> Void) async throws -> URL {
        let names = Dictionary(uniqueKeysWithValues: catalog.ingredients.map { ($0.key.rawValue, $0.value.name) })
        return try await DataExport.archive(from: container, names: names, app: AppInfo.title, progress: progress)
    }

    /// Deletes object by object (not a batch delete) so CloudKit mirrors the deletions to other devices.
    func deleteEverything() {
        LocalUserData.clear()
        practiceBook.clear()
        party.night = nil
        fetch(StoredItem.self).forEach(context.delete)
        fetch(StoredShoppingItem.self).forEach(context.delete)
        fetch(StoredFavorite.self).forEach(context.delete)
        fetch(StoredLog.self).forEach(context.delete)
        fetch(StoredPour.self).forEach(context.delete)
        fetch(StoredCustomIngredient.self).forEach(context.delete)
        fetch(StoredRecipe.self).forEach(context.delete)
        fetch(StoredRecipePreference.self).forEach(context.delete)
        let menus = fetch(StoredDrinkMenu.self)
        let deleted = StoredDrinkMenu.deletedDefaultIDs(in: menus)
        menus.filter { !$0.isDefaultDeletion }.forEach(context.delete)
        for id in DefaultDrinkMenus.ids.subtracting(deleted) { context.insert(StoredDrinkMenu.deletion(ofDefault: id)) }
        commit(Set(Table.allCases))
    }

    // MARK: Plumbing

    private func fetch<T: PersistentModel>(_ type: T.Type, sort: [SortDescriptor<T>] = []) -> [T] {
        (try? context.fetch(FetchDescriptor<T>(sortBy: sort))) ?? []
    }

    /// Saves, re-reads the tables the write touched, and rebuilds whatever depends on them.
    private func commit(_ tables: Set<Table>) { commit { read(tables) } }

    private func commit(reading read: () -> Void) {
        signposter.withIntervalSignpost("Commit") {
            do { try context.save() } catch { print("Save failed: \(error)") }
            refresh(read)
        }
    }

    /// After a save: brings back in what it touched and rebuilds whatever depends on that.
    func refresh(_ read: () -> Void) {
        writes += 1
        read()
        derive()
    }

    /// CloudKit imports arrive as bursts of remote-change notifications, and every save of this app's own echoes back
    /// as one too; reload once each burst settles.
    private func observeRemoteChanges() {
        remoteChanges = Task { [weak self] in
            for await _ in NotificationCenter.default.notifications(named: .NSPersistentStoreRemoteChange) {
                self?.scheduleReload()
            }
        }
    }

    private func scheduleReload() {
        pendingReload?.cancel()
        pendingReload = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            await self?.reloadFromStore()
        }
    }

    /// `reload`, with the journal, the one big table, read off the main actor. Usually nothing changed (the
    /// notification was this app's own save), and then nothing is reassigned or rebuilt.
    func reloadFromStore() async {
        let stored = await readStore()
        // Superseded by a newer reload.
        guard !Task.isCancelled else { return }
        apply(stored)
    }

    /// The journal as stored, and how many of this app's own writes had happened when it was read.
    struct StoreRead: Sendable {
        fileprivate let writes: Int
        fileprivate let journal: [JournalRow]
    }

    /// Reads the journal off the main actor.
    func readStore() async -> StoreRead {
        let writes = self.writes
        return StoreRead(writes: writes, journal: await Self.journal(in: container))
    }

    /// Reads the other, small tables and rebuilds from what changed; unless the app wrote since `stored` was read,
    /// when applying it would undo that write, so it reads again instead.
    func apply(_ stored: StoreRead) {
        guard stored.writes == writes else { return scheduleReload() }
        signposter.withIntervalSignpost("Reload") {
            read(Set(Table.allCases).subtracting([.journal]))
            readJournal(stored.journal)
            derive()
        }
    }
}
