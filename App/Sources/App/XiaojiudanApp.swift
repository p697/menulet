import Catalog
import Engine
import Ink
import Screens
import SwiftData
import SwiftUI
import WidgetKit

@main
struct XiaojiudanApp: App {
    private let container: ModelContainer
    @State private var model: AppModel
    @State private var router = Router()
    @State private var plus = PlusStore()
    @AppStorage(AppAppearance.preferenceKey, store: L10n.defaults) private var appearance = AppAppearance.system
    @AppStorage(L10n.preferenceKey, store: L10n.defaults) private var language = "system"
    @AppStorage(VolumeUnit.preferenceKey, store: L10n.defaults) private var volume = VolumeUnit.automatic

    #if DEBUG
    private var isSchemaBootstrap: Bool {
        CloudKitSchemaBootstrap.requestedMode(arguments: ProcessInfo.processInfo.arguments) != nil
    }
    #endif

    init() {
        InkFonts.register()
        CupStills.serve { await AtelierGlass.still($0, width: $1) }
        // An export the system cut short (the app quit mid-way) leaves its folder; nothing is exporting yet.
        #if DEBUG
        let isSchemaBootstrap = CloudKitSchemaBootstrap.requestedMode(arguments: ProcessInfo.processInfo.arguments) != nil
        #else
        let isSchemaBootstrap = false
        #endif
        if !isSchemaBootstrap { DataExport.clear() }
        #if DEBUG
        let isUITesting = !isSchemaBootstrap && ProcessInfo.processInfo.arguments.contains("-ui-testing")
        if isUITesting {
            let arguments = ProcessInfo.processInfo.arguments
            func value(after flag: String) -> String? {
                arguments.firstIndex(of: flag).flatMap { arguments.indices.contains($0 + 1) ? arguments[$0 + 1] : nil }
            }
            if arguments.contains("-reset-coast") {
                L10n.defaults.removeObject(forKey: CoastSession.saveKey)
                L10n.defaults.removeObject(forKey: CoastPassport.key)
            }
            L10n.defaults.set(value(after: "-app-language") ?? "zh-Hans", forKey: L10n.preferenceKey)
            for key in ["hasPouredADrink", "hasColouredADay", AppModel.pickKey, LocalUserData.monthStylesKey, EverydayOffer.answeredKey] { L10n.defaults.removeObject(forKey: key) }
            // The gathering is kept outside the in-memory store: the last test's drinks would be missing from the next picker.
            UserDefaults.standard.removeObject(forKey: LocalUserData.partyDraftKey)
            if !arguments.contains("-keep-evening") { L10n.defaults.removeObject(forKey: PartyBook.key) }
            // Simulators default to a US region: tests read millilitres unless they ask for ounces.
            L10n.defaults.set(value(after: "-volume-unit") ?? VolumeUnit.millilitres.rawValue, forKey: VolumeUnit.preferenceKey)
        }
        // Unit tests are hosted by the app; keep them away from the real store and the real widget data.
        let isUnitTesting = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        #else
        let isUITesting = false
        let isUnitTesting = false
        #endif
        container = Store.makeContainer(inMemory: isUITesting || isUnitTesting || isSchemaBootstrap)
        let model = AppModel(container: container, publishesWidgetSnapshot: !isUnitTesting && !isSchemaBootstrap)
        if !isUITesting && !isUnitTesting && !isSchemaBootstrap {
            do { try model.addDefaultDrinkMenus() }
            catch { print("Default menus could not be saved; will retry next launch: \(error)") }
        }
        #if DEBUG
        if isUITesting { UITestSeed.apply(to: model, arguments: ProcessInfo.processInfo.arguments) }
        #endif
        if let first = model.picks.first?.recipe { PaintStage.shared.expect(first) }
        _model = State(initialValue: model)
    }

    var body: some Scene {
        WindowGroup {
            Group {
                #if DEBUG
                if isSchemaBootstrap { CloudKitSchemaBootstrapScreen() }
                else { application }
                #else
                application
                #endif
            }
        }
        .modelContainer(container)
    }

    private var application: some View {
        RootView()
            .refreshesFold()
            .preferredColorScheme(appearance == .system ? nil : appearance == .dark ? .dark : .light)
            .onChange(of: appearance) { _, _ in WidgetCenter.shared.reloadAllTimelines() }
            .environment(model)
            .environment(router)
            .environment(plus)
            .environment(\.ownsPlus, plus.hasPlus)
            .environment(\.locale, L10n.locale)
            .environment(\.layoutDirection, L10n.isRTL ? .rightToLeft : .leftToRight)
            // Every page re-reads its words and amounts.
            .id(language + volume.rawValue)
            .task { await RecipeIndex.shared.refresh() }
            .task {
                // Hosted StoreKit tests create their session before starting their own store.
                #if DEBUG
                guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return }
                #endif
                await plus.start()
            }
            .onChange(of: language) {
                WidgetCenter.shared.reloadAllTimelines()
            }
    }
}

#if DEBUG
/// Deterministic state for UI tests and screenshots, selected with launch arguments.
@MainActor
enum UITestSeed {
    /// `-seed-cabinet`: a typical home bar.
    static var cabinet: [IngredientID] {
        let common: [IngredientID] = ["gin", "white_rum", "vodka", "campari", "lime_juice", "soda_water", "tonic_water", "cola",
                                     "simple_syrup", "mint", "coffee_liqueur", "cream", "orange_juice", "grenadine", "tequila"]
        return common + (L10n.isChinese ? ["jasmine_tea", "vitamin_c_drink"] : ["bourbon", "lemon_juice"])
    }
    /// `-seed-shopping`.
    static var shopping: [(IngredientID, reason: String)] {
        [("sweet_vermouth", L10n.tr("为了{0}", Catalog.shared.recipe("negroni")!.name)),
         ("angostura_bitters", L10n.tr("为了{0}", Catalog.shared.recipe("old_fashioned")!.name))]
    }

    static func apply(to model: AppModel, arguments: [String]) {
        if arguments.contains("-seed-default-menus") { try? model.addDefaultDrinkMenus() }
        if arguments.contains("-seed-cabinet") { model.add(cabinet) }
        if arguments.contains("-seed-brand-bottles") {
            let sample: [BottleArtwork] = [.bombay_sapphire, .tanqueray_london_dry, .hendricks, .absolut, .bacardi_carta_blanca,
                                           .jack_daniels_old_no7, .makers_mark, .cointreau, .campari, .angostura_aromatic]
            for artwork in sample {
                if let product = model.catalog.products.first(where: { $0.id == artwork.rawValue }) {
                    model.addBottle(product.ingredient, brand: product.canonicalBrand)
                }
            }
        }
        if arguments.contains("-seed-all-brand-bottles") {
            for product in model.catalog.products where product.artwork != nil {
                model.addBottle(product.ingredient, brand: product.canonicalBrand)
            }
        }
        if let index = arguments.firstIndex(of: "-seed-brand-products"), index + 1 < arguments.count {
            let ids = Set(arguments[index + 1].split(separator: ",").map(String.init))
            for product in model.catalog.products where ids.contains(product.id) {
                model.addBottle(product.ingredient, brand: product.canonicalBrand)
            }
        }
        if arguments.contains("-seed-journal") { seedJournal(model) }
        if let index = arguments.firstIndex(of: "-seed-month"), index + 1 < arguments.count, let count = Int(arguments[index + 1]) { seedMonth(model, count) }
        if arguments.contains("-seed-menus") {
            var menu = DrinkMenu(title: L10n.isChinese ? "公司团建" : "Team gathering")
            for id in ["gin_tonic", "margarita", "negroni", "daiquiri"] {
                if let recipe = model.catalog.recipe(id) { menu.add(recipe, catalog: model.catalog) }
            }
            try? model.saveDrinkMenu(menu)
        }
        if arguments.contains("-seed-two-recipes"), let base = model.catalog.recipe("negroni") {
            for name in ["First", "Second"] { try? model.savePersonalRecipe(base.personalVersion(basedOn: name)) }
        }
        if arguments.contains("-seed-replay"), var recipe = model.catalog.recipe("negroni") {
            recipe.items[0] = RecipeItem("gin", Amount(25, .ml))
            recipe.versionName = L10n.tr("上次喜欢的比例")
            let snapshot = RecipeSnapshot(recipe: recipe, servings: 2, brands: ["gin": "Test Gin"], ingredients: recipe.items.compactMap { model.catalog[$0.ingredient] })
            model.log(recipe, title: recipe.name, draft: LogDraft(rating: 5, snapshot: snapshot))
        }
        if arguments.contains("-seed-shopping") {
            for (id, reason) in shopping { model.addToShoppingList(id, reason: reason) }
        }
        if arguments.contains("-skip-onboarding") || arguments.contains("-seed-cabinet") || arguments.contains("-seed-brand-bottles")
            || arguments.contains("-seed-all-brand-bottles") || arguments.contains("-seed-brand-products") {
            UserDefaults.standard.set(true, forKey: Preferences.onboarded)
        } else {
            UserDefaults.standard.set(false, forKey: Preferences.onboarded)
        }
    }
}

extension UITestSeed {
    /// As many different drinks this month as asked for, one an evening up to today, and more on today when the days run out.
    static func seedMonth(_ model: AppModel, _ count: Int) {
        let calendar = Calendar.current, today = calendar.component(.day, from: .now)
        for (index, recipe) in model.catalog.drinks.prefix(count).enumerated() {
            guard let day = calendar.date(byAdding: .day, value: min(index + 1, today) - today, to: .now) else { continue }
            model.log(recipe, title: recipe.name, draft: LogDraft(rating: 4, date: day))
        }
    }

    /// A believable month of journal entries ending today.
    static func seedJournal(_ model: AppModel) {
        let entries: [(String, Int, Int, String, [String])] = [
            ("gin_tonic", 0, 4, "周六傍晚的第一杯。汤力水提前冰了一晚，气泡细得很。", ["刚刚好"]),
            ("negroni", 1, 4, "比例改成 30 / 25 / 30，苦味更利落。", ["刚刚好", "下次还调"]),
            ("espresso_martini", 1, 5, "咖啡放凉了再摇，泡沫厚得能立住三颗咖啡豆。", ["适合分享"]),
            (L10n.isChinese ? "jasmine_breeze" : "tom_collins", 4, 3, L10n.isChinese ? "茉莉花茶换成无糖的，柠檬多挤半个。" : "再酸一点", ["再酸一点"]),
            ("mojito", 7, 5, "适合分享", ["适合分享", "下次还调"]),
            ("cuba_libre", 7, 3, "可乐倒多了，喝起来就是可乐。", ["淡了"]),
            ("margarita", 9, 4, "第一次做盐边，只沾了半圈。", ["下次还调"]),
            ("white_russian", 12, 4, "下雨天，奶油浮在上面慢慢化开。", ["刚刚好"]),
        ]
        let calendar = Calendar.current
        for (id, daysAgo, rating, note, tags) in entries {
            guard let recipe = model.catalog.recipe(id) else { continue }
            let day = calendar.date(byAdding: .day, value: -daysAgo, to: .now) ?? .now
            let date = calendar.date(bySettingHour: 20 + daysAgo % 3, minute: 15, second: 0, of: day) ?? day
            model.log(recipe, title: recipe.name, draft: LogDraft(rating: rating, note: L10n.tr(note), tags: tags.map { L10n.tr($0) }, date: date))
        }
    }
}

#endif

enum Preferences {
    static let onboarded = "onboarded"
    private static var isTesting: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("-ui-testing") || ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        #else
        false
        #endif
    }

    /// Mirrors "has finished onboarding" through iCloud key-value storage, so a new device skips the welcome.
    @MainActor static var onboardedInICloud: Bool {
        get { isTesting ? false : NSUbiquitousKeyValueStore.default.bool(forKey: onboarded) }
        set {
            // Repeated first-launch tests must neither inherit nor change the owner's iCloud state.
            guard !isTesting else { return }
            NSUbiquitousKeyValueStore.default.set(newValue, forKey: onboarded)
            NSUbiquitousKeyValueStore.default.synchronize()
        }
    }
}
