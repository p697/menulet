import Catalog
import Engine
import Ink
import Screens
import SwiftUI

/// The evening under way. It is written down after every order, so a phone that dies at the party loses nothing.
@MainActor
@Observable
final class PartyBook {
    static let key = "party.night.v1"
    var night: PartyNight? {
        didSet { if night != oldValue { save() } }
    }
    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = L10n.defaults) {
        self.defaults = defaults
        night = defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(PartyNight.self, from: $0) }
    }

    private func save() {
        guard let night, let data = try? JSONEncoder().encode(night) else { defaults.removeObject(forKey: Self.key); return }
        defaults.set(data, forKey: Self.key)
    }
}

extension AppModel {
    /// Drinks picked from what is at home, on a page that can still be changed.
    func evening(seed: UInt64 = .random(in: 0 ... .max), count: Int = 5) -> [Recipe] {
        PartyPick.drinks(from: menu.all + menu.nonAlcoholic, count: count, seed: seed)
    }

    /// A menu for tonight: the one it was written for, or a fresh copy of one that has already had its evening.
    func night(from menu: DrinkMenu) -> PartyNight {
        var tonight = menu
        if menu.guests != nil || DefaultDrinkMenus.isUnedited(menu) {
            tonight = menu.duplicate()
            tonight.title = menu.title
        }
        tonight.date = nil
        var night = PartyNight(menu: tonight)
        night.stage = .ordering
        return night
    }

    /// Puts the evening away: the menu joins the others, each drink served joins the month, and the bottles that ran out
    /// leave the shelf. Nothing is taken off the shelf unless the menu was really saved.
    func keep(_ night: PartyNight, empty: Set<IngredientID>, on now: Date = .now, persist: (() throws -> Void)? = nil) throws {
        var menu = night.menu
        menu.date = now
        menu.guests = night.guests
        let names = night.guests, note = names.isEmpty ? "" : L10n.tr("和{0}", names.joined(separator: L10n.listSeparator))
        var had = Set(logs.filter { Day($0.date) == Day(now) }.compactMap { $0.recordedRecipe(in: catalog)?.id })
        try saveDrinkMenu(menu, with: night.served(in: catalog).filter { had.insert($0.drink.snapshot.recipe.id).inserted }.map { round in
            let recipe = round.drink.snapshot.recipe
            let log = StoredLog(recipeID: recipe.id, title: round.name, date: now)
            log.note = note
            log.recipeSnapshot = try? JSONEncoder().encode(snapshot(of: recipe, servings: round.count))
            return log
        }, persist: persist)
        let gone = empty.intersection(pantry.owned)
        if !gone.isEmpty { remove(gone) }
    }
}

extension View {
    /// Has friends over with a menu that already exists. An evening still under way is never thrown out without asking.
    func partyInvitation(_ menu: Binding<DrinkMenu?>) -> some View { modifier(PartyInvitation(menu: menu)) }
}

private struct PartyInvitation: ViewModifier {
    @Binding var menu: DrinkMenu?
    @State private var asking: DrinkMenu?
    @State private var locked: DrinkMenu?
    @Environment(AppModel.self) private var model
    @Environment(PlusStore.self) private var plus
    @Environment(Router.self) private var router

    func body(content: Content) -> some View {
        content
            .onChange(of: menu) { _, chosen in
                guard let chosen else { return }
                menu = nil
                invite(chosen)
            }
            .plusSheet($locked, menu: locked) { invite($0) }
            .confirmationDialog(L10n.tr("今晚的酒单还没收好"), isPresented: Binding(get: { asking != nil }, set: { if !$0 { asking = nil } }),
                                titleVisibility: .visible, presenting: asking) { chosen in
                Button(L10n.tr("接着今晚的酒单")) { go() }
                Button(L10n.tr("换成这张"), role: .destructive) {
                    model.party.night = model.night(from: chosen)
                    go()
                }
            }
    }

    private func invite(_ chosen: DrinkMenu) {
        guard PlusAccess.canHandOut(chosen, purchased: plus.hasPlus) else { locked = chosen; return }
        if let night = model.party.night, night.menu.id != chosen.id { asking = chosen } else {
            if model.party.night == nil { model.party.night = model.night(from: chosen) }
            go()
        }
    }

    private func go() { router.paths[.drinkMenus] = [.party] }
}

struct PartyContainer: View {
    @Environment(AppModel.self) private var model
    private var book: PartyBook { model.party }
    @Environment(Router.self) private var router
    @State private var browsing = false
    @State private var leaving = false
    @State private var locked: DrinkMenu?
    @Environment(PlusStore.self) private var plus
    @State private var error: String?
    @State private var candidates: [PartyScreen.Candidate] = []

    var body: some View {
        Group {
            if let night = book.night {
                PartyScreen(night: Binding(get: { book.night ?? night }, set: { book.night = $0 }), candidates: candidates,
                            lacking: lacking(night.menu), catalog: night.menu.catalog(merging: model.catalog), actions: actions)
                    .inkToolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            switch night.stage {
                            case .menu:
                                Button(L10n.tr("不请了"), systemImage: "trash") { leaving = true }.accessibilityIdentifier("party.discard")
                                    .confirmationDialog(L10n.tr("不留这张酒单？"), isPresented: $leaving, titleVisibility: .visible) {
                                        Button(L10n.tr("不请了"), role: .destructive) { close(); book.night = nil }
                                    }
                            // The phone is in a friend's hands. The host goes back to change the menu.
                            case .ordering: EmptyView()
                            case .bar:
                                Button(L10n.tr("编辑酒单")) { book.night?.stage = .menu }.font(InkFont.item(17)).accessibilityIdentifier("party.edit")
                            case .closing:
                                Button(L10n.tr("再点一杯")) { book.night?.stage = .ordering }.font(InkFont.item(17)).accessibilityIdentifier("party.again")
                            }
                        }
                    }
            } else {
                bare
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .paperBack(action: isUnordered ? { book.night?.stage = .menu } : nil)
        .toolbarBackground(.hidden, for: .navigationBar)
        .onAppear(perform: begin)
        .task(id: model.pantry) { candidates = offered() }
        .onChange(of: router.served) { _, drink in
            guard let drink else { return }
            router.served = nil
            book.night?.made.insert(drink)
        }
        .sheet(isPresented: $browsing) {
            if let menu = book.night?.menu {
                MenuRecipePicker(menu: menu, choose: { recipes in
                    for recipe in recipes { book.night?.menu.add(recipe, catalog: model.catalog) }
                    return true
                })
            }
        }
        .plusSheet($locked, menu: locked) { _ in book.night?.invite() }
        .menuSaveError($error)
    }

    /// Handed round, and nobody has ordered yet.
    private var isUnordered: Bool { book.night.map { $0.stage == .ordering && $0.orders.isEmpty } ?? false }

    /// Too little at home to write a menu from.
    private var bare: some View {
        VStack(spacing: 12) {
            Text(L10n.tr("手边的材料还少")).font(InkFont.display(27))
            Text(L10n.tr("至少能调三杯，才好配一张酒单。先去酒架上点几瓶。")).font(InkFont.body(17)).multilineTextAlignment(.center)
            Button { router.openShelf() } label: { Text(L10n.tr("去酒架")).frame(maxWidth: 280) }.buttonStyle(.ink).padding(.top, 14)
                .accessibilityIdentifier("party.shelf")
            Button { browsing = false; begin(with: DrinkMenu(title: L10n.tr("今晚"))) } label: {
                Text(L10n.tr("自己挑")).font(InkFont.body(17)).frame(minHeight: 44).contentShape(.rect)
            }
            .buttonStyle(.plain).accessibilityIdentifier("party.byhand")
        }
        .padding(30).frame(maxWidth: .infinity, maxHeight: .infinity).background(PaperBackground())
    }

    private var actions: PartyScreen.Actions {
        var actions = PartyScreen.Actions()
        actions.invite = {
            guard let menu = book.night?.menu else { return }
            if PlusAccess.canHandOut(menu, purchased: plus.hasPlus) { book.night?.invite() } else { locked = menu }
        }
        actions.shuffle = {
            guard let menu = book.night?.menu else { return }
            let drinks = model.evening(count: max(PartyPick.fewest, menu.drinks.count))
            guard drinks.count >= PartyPick.fewest else { return }
            fill(drinks)
        }
        actions.browse = { browsing = true }
        actions.follow = { round in
            router.follow(recipeID: round.drink.snapshot.recipe.id, servings: round.count, snapshot: round.snapshot, serving: round.id)
        }
        actions.keep = { empty in
            guard let night = book.night else { return }
            do {
                let t0 = CACurrentMediaTime()
                try model.keep(night, empty: empty)
                NSLog("DECKTIME keep %.3f", CACurrentMediaTime() - t0)
                DispatchQueue.main.async { NSLog("DECKTIME next turn %.3f", CACurrentMediaTime() - t0) }
                InkFeedback.saved()
                let today = Day()
                router.paths[.drinkMenus] = [.month(today.year, today.month)]
                book.night = nil
            } catch { self.error = L10n.tr("这次没能保存，请重试。刚才填写的内容还在。") }
        }
        return actions
    }

    private func close() { router.paths[.drinkMenus]?.removeAll { $0 == .party } }

    private func begin() {
        guard book.night == nil else { return }
        let drinks = model.evening()
        guard drinks.count >= PartyPick.fewest else { return }
        begin(with: DrinkMenu(title: L10n.tr("今晚")))
        fill(drinks)
    }

    private func begin(with menu: DrinkMenu) {
        var menu = menu
        if L10n.showsEnglishEcho("Tonight", title: menu.title) { menu.subtitle = "Tonight" }
        menu.selectedPosterStyle = .window
        book.night = PartyNight(menu: menu)
    }

    private func fill(_ drinks: [Recipe]) {
        guard var night = book.night else { return }
        night.menu.drinks = []
        for recipe in drinks { night.menu.add(recipe, catalog: model.catalog) }
        night.reconcile()
        book.night = night
    }

    private func offered() -> [PartyScreen.Candidate] {
        let all = model.menu.all + model.menu.nonAlcoholic
        var seen = Set<String>()
        let ready = all.filter { $0.canMake && seen.insert($0.recipe.cocktailID).inserted }
        let near = all.filter { $0.neededCount == 1 && $0.missing.count == 1 && seen.insert($0.recipe.cocktailID).inserted }
        return ready.map { .init(recipe: $0.recipe, missing: nil) } + near.prefix(12).map { .init(recipe: $0.recipe, missing: $0.missing.first) }
    }

    /// What the menu asks for that is not at home.
    private func lacking(_ menu: DrinkMenu) -> [Ingredient] {
        let matcher = Matcher(catalog: menu.catalog(merging: model.catalog))
        var seen = Set<IngredientID>()
        return menu.drinks.flatMap { matcher.match($0.snapshot.recipe, pantry: model.pantry).missing }.filter { seen.insert($0).inserted }.compactMap { matcher.catalog[$0] }
    }
}
