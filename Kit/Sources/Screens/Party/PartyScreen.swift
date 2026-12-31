import Catalog
import Engine
import Ink
import SwiftUI

/// 请客: one road from choosing the drinks to putting the evening away. The same phone goes round the table for the orders.
public struct PartyScreen: View {
    /// A drink that could take a place on the menu.
    public struct Candidate: Identifiable, Hashable, Sendable {
        public let recipe: Recipe
        /// The one thing it still needs.
        public let missing: Ingredient?
        public var id: String { recipe.id }
        public init(recipe: Recipe, missing: Ingredient?) { (self.recipe, self.missing) = (recipe, missing) }
    }

    public struct Actions {
        /// The menu is ready for the first friend.
        public var invite: () -> Void = {}
        /// Five other drinks from the shelf.
        public var shuffle: () -> Void = {}
        /// Every drink there is, to pick from.
        public var browse: () -> Void = {}
        public var follow: (PartyNight.Round) -> Void = { _ in }
        /// Puts the evening away. The bottles that ran out go with it.
        public var keep: (Set<IngredientID>) -> Void = { _ in }
        public init() {}
    }

    @Binding var night: PartyNight
    let candidates: [Candidate]
    let lacking: [Ingredient]
    let catalog: Catalog
    let actions: Actions
    @State private var way = PartyWay()
    @Environment(\.inkTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduced

    public init(night: Binding<PartyNight>, candidates: [Candidate], lacking: [Ingredient], catalog: Catalog, actions: Actions) {
        _night = night
        (self.candidates, self.lacking, self.catalog, self.actions) = (candidates, lacking, catalog, actions)
    }

    public var body: some View {
        let _ = way.goes(to: PartyNight.Stage.allCases.firstIndex(of: night.stage) ?? 0)
        ZStack {
            Group {
                switch night.stage {
                case .menu: PartyMenuPage(night: $night, candidates: candidates, lacking: lacking, catalog: catalog, actions: actions)
                case .ordering: PartyOrderPage(night: $night, catalog: catalog)
                case .bar: PartyBarPage(night: $night, catalog: catalog, follow: actions.follow)
                case .closing: PartyClosingPage(night: night, catalog: catalog, keep: actions.keep)
                }
            }
            .transition(PartyTurn(way: way))
        }
        .animation(reduced ? .easeOut(duration: 0.2) : .smooth(duration: 0.36), value: night.stage)
        .foregroundStyle(theme.ink)
        .background(PaperBackground())
    }
}

/// A row of one drink: its glass, its name, a line under it, and whatever stands at the end.
struct PartyRow<Mark: View>: View {
    let recipe: Recipe
    let name: String
    let line: String
    @ViewBuilder let mark: Mark
    @Environment(\.inkTheme) private var theme

    var body: some View {
        HStack(spacing: 14) {
            FolioDrink(recipe: recipe, wash: false).frame(width: 60, height: 78).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: name).font(InkFont.item(20))
                Text(verbatim: line).font(InkFont.body(14.5)).foregroundStyle(theme.inkSoft)
            }
            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            mark
        }
        .padding(.vertical, 8).frame(minHeight: 94).contentShape(.rect)
        .overlay(alignment: .bottom) { Rectangle().fill(theme.ink.opacity(0.1)).frame(height: 0.5) }
    }
}

struct PartyButton: View {
    let title: String
    let id: String
    var enabled = true
    let action: () -> Void

    var body: some View {
        Button(action: action) { Text(verbatim: title).frame(maxWidth: 420) }
            .buttonStyle(.ink).disabled(!enabled)
            .padding(.horizontal, 21).padding(.top, 8).padding(.bottom, 10)
            .accessibilityIdentifier(id)
    }
}

// MARK: The menu

private struct PartyMenuPage: View {
    @Binding var night: PartyNight
    let candidates: [PartyScreen.Candidate]
    let lacking: [Ingredient]
    let catalog: Catalog
    let actions: PartyScreen.Actions
    /// The place on the menu being filled: a drink to change, or a new one.
    @State private var place: Place?
    @Environment(\.inkTheme) private var theme
    @Environment(\.isOpenSpread) private var isOpenSpread
    @Environment(\.accessibilityReduceMotion) private var reduced

    private enum Place: Equatable { case drink(UUID), new }

    var body: some View {
        PaperSpread {
            GeometryReader { page in
                let bend = Fold.bend(in: page, leaving: 240)
                VStack(spacing: 0) {
                    title
                    if !isOpenSpread { picture.padding(.horizontal, 36).frame(maxHeight: bend.map { max(120, $0.lowerBound - 56) } ?? .infinity) }
                    if let bend { Color.clear.frame(height: bend.upperBound - bend.lowerBound) }
                    if isOpenSpread { Spacer(minLength: 0) }
                    controls
                    if isOpenSpread || bend != nil { Spacer(minLength: 0) }
                    PartyButton(title: L10n.tr("让朋友点"), id: "party.order", enabled: !night.menu.drinks.isEmpty) { actions.invite() }
                }
            }
        } facing: {
            picture.padding(28)
        }
    }

    private var title: some View {
        TextField(L10n.tr("酒单名称"), text: Binding(get: { night.menu.title }, set: { words in
            guard words != night.menu.title else { return }
            night.menu.title = String(words.prefix(40))
            // The line under it named the old title.
            night.menu.subtitle = ""
        }))
        .font(InkFont.display(24)).multilineTextAlignment(.center).submitLabel(.done).lineLimit(1)
        .frame(maxWidth: 420, minHeight: 48).padding(.horizontal, 56)
        .accessibilityIdentifier("party.title")
    }

    private var picture: some View {
        MenuPicture(menu: night.menu, catalog: catalog)
            .frame(maxWidth: 600).frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.vertical, 8)
    }

    private var controls: some View {
        VStack(spacing: 0) {
            HStack(spacing: 18) {
                Text(verbatim: hint).font(InkFont.body(15)).foregroundStyle(theme.inkSoft).lineLimit(2).minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity, alignment: .leading).accessibilityIdentifier("party.hint")
                switch place {
                case nil:
                    word(L10n.tr("换一组"), "party.shuffle", action: actions.shuffle)
                case .drink(let id):
                    if night.menu.drinks.count > 1 {
                        word(L10n.tr("拿掉"), "party.drop") {
                            settle { $0.drinks.removeAll { $0.id == id } }
                        }
                    }
                    word(L10n.tr("算了"), "party.cancel") { place = nil }
                case .new:
                    word(L10n.tr("全部"), "party.browse") { place = nil; actions.browse() }
                    word(L10n.tr("算了"), "party.cancel") { place = nil }
                }
            }
            .padding(.horizontal, 21).frame(minHeight: 48)
            InkScroll(.horizontal) {
                LazyHStack(alignment: .bottom, spacing: 4) {
                    if place == nil {
                        ForEach(night.menu.drinks) { drink in
                            cup(drink.snapshot.recipe, name: night.menu.drinkName(drink), id: "party.cup.") { place = .drink(drink.id) }
                        }
                        if night.menu.drinks.count < PartyPick.most { add }
                    } else {
                        ForEach(offered) { candidate in
                            cup(candidate.recipe, name: candidate.missing.map { L10n.tr("还差{0}", $0.name) } ?? candidate.recipe.name, id: "party.swap.",
                                far: candidate.missing != nil) { take(candidate.recipe) }
                                .accessibilityLabel(candidate.recipe.name).accessibilityValue(candidate.missing.map { L10n.tr("还差{0}", $0.name) } ?? "")
                        }
                    }
                }
                .padding(.horizontal, 15)
            }
            .frame(height: 104)
            .id(place == nil)
            ScrollViewReader { row in
                InkScroll(.horizontal) { styles }
                    .onAppear { row.scrollTo(night.menu.selectedPosterStyle, anchor: .center) }
            }
            .padding(.top, 4)
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private var styles: some View {
        HStack(spacing: 22) {
            ForEach(DrinkMenu.PosterStyle.paintings, id: \.self) { style in
                let chosen = night.menu.selectedPosterStyle == style
                Button { withAnimation(reduced ? nil : .easeInOut(duration: 0.28)) { night.menu.selectedPosterStyle = style } } label: {
                    PlusName(style, chosen: chosen)
                        .overlay(alignment: .bottom) { if chosen { PaintStroke(RGB(hex: "#AE4028"), seed: 57).frame(height: 5).offset(y: 6) } }
                        .frame(minHeight: 44).contentShape(.rect)
                }
                .buttonStyle(.plain).accessibilityAddTraits(chosen ? .isSelected : []).accessibilityIdentifier("party.style.\(style.rawValue)")
            }
        }
        .padding(.horizontal, 21)
    }

    private var hint: String {
        switch place {
        case .drink(let id): night.menu.drinks.first { $0.id == id }.map { L10n.tr("把{0}换成", night.menu.drinkName($0)) } ?? ""
        case .new: L10n.tr("加一杯")
        case nil: lacking.isEmpty ? L10n.tr("都是家里能调的") : L10n.tr("还差{0}", lacking.prefix(3).map(\.name).joined(separator: L10n.listSeparator))
        }
    }

    private var offered: [PartyScreen.Candidate] {
        let here = Set(night.menu.drinks.map { $0.snapshot.recipe.cocktailID })
        return candidates.filter { !here.contains($0.recipe.cocktailID) }
    }

    private func take(_ recipe: Recipe) {
        settle { menu in
            var one = DrinkMenu()
            one.add(recipe, catalog: catalog)
            guard let drink = one.drinks.first else { return }
            if case .drink(let id) = place, let index = menu.drinks.firstIndex(where: { $0.id == id }) { menu.drinks[index] = drink }
            else { menu.drinks.append(drink) }
        }
    }

    private func settle(_ change: (inout DrinkMenu) -> Void) {
        change(&night.menu)
        night.reconcile()
        place = nil
    }

    private func word(_ title: String, _ id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(verbatim: title).font(InkFont.body(16)).foregroundStyle(theme.accent).frame(minHeight: 44).contentShape(.rect) }
            .buttonStyle(.plain).fixedSize().accessibilityIdentifier(id)
    }

    private func cup(_ recipe: Recipe, name: String, id: String, far: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                FolioDrink(recipe: recipe, wash: false).frame(width: 58, height: 68).opacity(far ? 0.4 : 1)
                Text(verbatim: name).font(InkFont.body(13)).foregroundStyle(far ? theme.inkSoft : theme.ink).lineLimit(1).minimumScaleFactor(0.75)
            }
            .frame(width: 76).frame(minHeight: 96, alignment: .bottom).contentShape(.rect)
        }
        .buttonStyle(.plain).accessibilityIdentifier(id + recipe.id)
    }

    private var add: some View {
        Button { place = .new } label: {
            VStack(spacing: 4) {
                Image(systemName: "plus").font(.system(size: 24, weight: .ultraLight)).frame(height: 68)
                Text(L10n.tr("加一杯")).font(InkFont.body(13)).lineLimit(1).minimumScaleFactor(0.75)
            }
            .frame(width: 76).frame(minHeight: 96, alignment: .bottom).contentShape(.rect)
        }
        .buttonStyle(.plain).accessibilityIdentifier("party.add")
    }
}

// MARK: Behind the bar

private struct PartyBarPage: View {
    @Binding var night: PartyNight
    let catalog: Catalog
    let follow: (PartyNight.Round) -> Void
    @State private var ticks = 0
    @Environment(\.inkTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.isOpenSpread) private var isOpenSpread

    var body: some View {
        let rounds = night.rounds(in: catalog), next = rounds.first { !night.made.contains($0.id) }
        PaperSpread {
            VStack(spacing: 0) {
                InkScroll {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(verbatim: L10n.count("{0} 杯", night.orders.count)).font(InkFont.display(29)).accessibilityAddTraits(.isHeader).accessibilityIdentifier("party.count")
                        if rounds.count > 1 {
                            Text(L10n.tr("一样的放一起，淡的先调")).font(InkFont.body(16)).foregroundStyle(theme.inkSoft).padding(.top, 3)
                        }
                        Color.clear.frame(height: 8)
                        ForEach(rounds) { round in row(round) }
                        HStack(spacing: 26) {
                            word(L10n.tr("再点一杯"), "party.more") { night.stage = .ordering }
                            if next != nil { word(L10n.tr("散场"), "party.close") { night.stage = .closing } }
                        }
                        .padding(.top, 10)
                        if !isOpenSpread { supplies(rounds).padding(.top, 22) }
                    }
                    .frame(maxWidth: 640).frame(maxWidth: .infinity)
                    .padding(.horizontal, 21).padding(.top, 10).padding(.bottom, 24)
                }
                if let next {
                    PartyButton(title: night.made.isEmpty ? L10n.tr("开调") : L10n.tr("接着调{0}", next.name), id: "party.mix") { follow(next) }
                } else {
                    PartyButton(title: L10n.tr("散场"), id: "party.close", enabled: !rounds.isEmpty) { night.stage = .closing }
                }
            }
        } facing: {
            InkScroll { supplies(rounds).padding(28).frame(maxWidth: .infinity, alignment: .leading) }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: ticks)
    }

    private func row(_ round: PartyNight.Round) -> some View {
        let done = night.made.contains(round.id)
        return HStack(spacing: 4) {
            Button { follow(round) } label: {
                PartyRow(recipe: round.drink.snapshot.recipe, name: round.name, line: round.orders.map(\.guest).joined(separator: L10n.listSeparator)) {
                    Text(verbatim: "×\(round.count)").font(.custom(InkFont.hand, size: 25)).foregroundStyle(theme.accent)
                }
                .opacity(done ? 0.45 : 1)
            }
            .buttonStyle(.plain).accessibilityElement(children: .combine).accessibilityIdentifier("party.round.\(round.drink.snapshot.recipe.id)")
            Button {
                ticks += 1
                withAnimation(reduced ? nil : .easeOut(duration: 0.24)) { if done { night.made.remove(round.id) } else { night.made.insert(round.id) } }
            } label: {
                TickCircle(isOn: done).frame(width: 48, height: 60).contentShape(.rect)
            }
            .buttonStyle(.plain).accessibilityLabel(L10n.tr("调好了")).accessibilityValue(round.name).accessibilityAddTraits(done ? .isSelected : [])
            .accessibilityIdentifier("party.made.\(round.drink.snapshot.recipe.id)")
        }
    }

    private func supplies(_ rounds: [PartyNight.Round]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L10n.tr("一共要用")).font(InkFont.body(17)).foregroundStyle(theme.inkSoft).accessibilityAddTraits(.isHeader)
            ForEach(PartyNight.supplies(for: rounds, catalog: catalog)) { supply in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(verbatim: supply.name).font(InkFont.body(16)).frame(maxWidth: .infinity, alignment: .leading)
                    Text(amounts: Serving.text(for: supply.amount), size: 16).font(InkFont.body(16)).monospacedDigit()
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("party.supply.\(supply.id.ingredient.rawValue)")
            }
        }
    }

    private func word(_ title: String, _ id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(verbatim: title).font(InkFont.body(17)).foregroundStyle(theme.accent).frame(minHeight: 44).contentShape(.rect) }
            .buttonStyle(.plain).accessibilityIdentifier(id)
    }
}

// MARK: Closing

/// The one time the app asks what is left.
private struct PartyClosingPage: View {
    let night: PartyNight
    let catalog: Catalog
    let keep: (Set<IngredientID>) -> Void
    @State private var empty: Set<IngredientID> = []
    @State private var putting = false
    @Environment(\.inkTheme) private var theme

    private var bottles: [Ingredient] {
        var seen = Set<IngredientID>()
        return night.served(in: catalog).flatMap { $0.drink.snapshot.recipe.items }.compactMap { catalog[$0.ingredient] }
            .filter { [.spirit, .liqueur, .bitters, .wine].contains($0.kind) && seen.insert($0.id).inserted }
    }

    var body: some View {
        let bottles = bottles
        PaperSpread {
            VStack(spacing: 0) {
                InkScroll {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(verbatim: L10n.count("今晚调了 {0} 杯", night.served(in: catalog).reduce(0) { $0 + $1.count })).font(InkFont.display(29))
                            .fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader).accessibilityIdentifier("party.total")
                        Text(bottles.isEmpty ? L10n.tr("收好，留个纪念。") : L10n.tr("哪瓶见底了，点一下。没有就直接收好。"))
                            .font(InkFont.body(17)).foregroundStyle(theme.inkSoft).fixedSize(horizontal: false, vertical: true).padding(.top, 5).padding(.bottom, 20)
                        PanGrid(ingredients: bottles, pointed: nil, isWet: { !empty.contains($0.id) }) { bottle in
                            if empty.remove(bottle.id) == nil { empty.insert(bottle.id) }
                        }
                        .padding(.horizontal, -14)
                    }
                    .frame(maxWidth: 640).frame(maxWidth: .infinity)
                    .padding(.horizontal, 21).padding(.top, 14).padding(.bottom, 20)
                }
                PartyButton(title: L10n.tr("收好"), id: "party.keep", enabled: !putting) {
                    putting = true
                    // Writing it all down takes a moment. The button answers first.
                    Task {
                        try? await Task.sleep(for: .milliseconds(50))
                        keep(empty)
                        putting = false
                    }
                }
            }
        } facing: {
            MenuPicture(menu: night.menu, catalog: catalog).padding(28).frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .sensoryFeedback(.impact(weight: .light), trigger: empty)
    }
}

// MARK: From step to step

/// Which way the evening is going. The page that leaves was laid out before anyone knew, so both ask here as they move.
@MainActor final class PartyWay {
    private(set) var forward = true
    private var at: Int?
    func goes(to step: Int) {
        if let at, at != step { forward = step > at }
        at = step
    }
    /// The same road once more, for the next friend.
    func starts() { at = 0 }
}

/// The next step comes in from the side it lies on, a little way; the paper under it stays.
struct PartyTurn: Transition {
    let way: PartyWay

    func body(content: Content, phase: TransitionPhase) -> some View { content.modifier(Shift(way: way, phase: phase)) }

    private struct Shift: ViewModifier {
        let way: PartyWay
        let phase: TransitionPhase
        @Environment(\.layoutDirection) private var direction
        @Environment(\.isOpenSpread) private var isOpenSpread
        @Environment(\.accessibilityReduceMotion) private var reduced

        func body(content: Content) -> some View {
            // An open book has its fold where it is; only what is on the pages changes.
            let still = reduced || isOpenSpread, side = phase == .willAppear ? 1.0 : phase == .didDisappear ? -1 : 0
            content
                .offset(x: still ? 0 : side * (way.forward == (direction == .leftToRight) ? 72 : -72))
                .opacity(phase.isIdentity ? 1 : 0)
        }
    }
}
