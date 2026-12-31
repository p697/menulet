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
        /// Every drink there is, to pick from: for the place of one, or for the end of the menu.
        public var browse: (UUID?) -> Void = { _ in }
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
    /// What of the menu is in hand: a drink to change, a place for one more, or its words.
    @State private var hold: MenuHold?
    @State private var asked = 0
    @State private var written: CGRect?
    @Environment(\.inkTheme) private var theme
    @Environment(\.isOpenSpread) private var isOpenSpread
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        PaperSpread {
            GeometryReader { page in
                let bend = Fold.bend(in: page, leaving: 240)
                VStack(spacing: 0) {
                    if isTitled { title }
                    if !isOpenSpread { picture.padding(.horizontal, 30).frame(maxHeight: bend.map { max(120, $0.lowerBound - (isTitled ? 56 : 8)) } ?? .infinity) }
                    if let bend { Color.clear.frame(height: bend.upperBound - bend.lowerBound) }
                    if isOpenSpread { Spacer(minLength: 0) }
                    controls
                    if isOpenSpread || bend != nil { Spacer(minLength: 0) }
                    PartyButton(title: L10n.tr("让朋友点"), id: "party.order", enabled: !night.menu.drinks.isEmpty) { actions.invite() }
                }
            }
            .modifier(MenuDesk(hold: $hold, menu: night.menu, written: isOpenSpread ? nil : written, change: change))
        } facing: {
            picture.padding(28)
        }
        // Changed for another, also from the wall of all drinks, it is not in hand any more. One moved still is.
        .onChange(of: Set(night.menu.drinks.map(\.id))) { hold = nil }
        .sensoryFeedback(.selection, trigger: hold) { $1 != nil }
    }

    /// The title is written on the painting. It stands above only where it cannot be read or touched there.
    private var isTitled: Bool { typeSize.isAccessibilitySize || !night.menu.printsTitle || night.menu.drinks.isEmpty }

    private var title: some View {
        Button { hold = .words(.title) } label: {
            Text(verbatim: night.menu.displayTitle).font(InkFont.display(24)).lineLimit(1).minimumScaleFactor(0.6)
                .frame(maxWidth: 420, minHeight: 48).padding(.horizontal, 21).contentShape(.rect)
        }
        .buttonStyle(.plain).accessibilityIdentifier("party.title")
    }

    private var picture: some View {
        MenuPicture(menu: night.menu, catalog: catalog)
            .overlayPreferenceValue(MenuNameFrames.self) { frames in
                ZStack {
                    Button { if hold == nil { asked += 1 } else { hold = nil } } label: { Color.clear.contentShape(.rect) }
                        .buttonStyle(.plain).accessibilityHidden(true)
                    MenuGlasses(menu: night.menu, drinks: night.menu.artworkPages(in: catalog).first ?? [], frames: frames,
                                choice: Binding { hold?.drink } set: { hold = hold?.drink == $0 ? nil : $0.map(MenuHold.drink) },
                                words: MenuWords(write: { hold = .words($0) }, lift: { hold = .sticker($0) }, hold: hold, seen: { written = $0 }), asked: asked, id: "party.glass.")
                }
            }
            .frame(maxWidth: 600).frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.vertical, 8)
    }

    @ViewBuilder private var controls: some View {
        switch hold {
        case nil, .words: resting
        default:
            MenuHand(hold: $hold, menu: night.menu, candidates: candidates, catalog: catalog, change: change, browse: actions.browse)
                .frame(minHeight: 48 + 104 + 48, alignment: .top)
        }
    }

    private var resting: some View {
        VStack(spacing: 0) {
            HStack(spacing: 18) {
                Text(verbatim: lacking.isEmpty ? L10n.tr("都是家里能调的") : L10n.tr("还差{0}", lacking.prefix(3).map(\.name).joined(separator: L10n.listSeparator)))
                    .font(InkFont.body(15)).foregroundStyle(theme.inkSoft).lineLimit(2).minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity, alignment: .leading).accessibilityIdentifier("party.hint")
                MenuWord(L10n.tr("换一组"), "party.shuffle", action: actions.shuffle)
            }
            .padding(.horizontal, 21).frame(minHeight: 48)
            InkScroll(.horizontal) {
                MenuCupRow {
                    ForEach(night.menu.drinks) { drink in
                        MenuCup(drink.snapshot.recipe, name: night.menu.drinkName(drink), id: "party.cup.") { hold = .drink(drink.id) }
                    }
                    if night.menu.drinks.count < PartyPick.most { MenuCupButton(L10n.tr("加一杯"), icon: "plus", id: "party.add") { hold = .more } }
                }
            }
            .frame(height: 104)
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

    private func change(_ edit: (inout DrinkMenu) -> Void) {
        edit(&night.menu)
        night.plan()
        night.reconcile()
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

    private var total: String {
        let glasses = night.served(in: catalog).reduce(0) { $0 + $1.count }
        return night.isOver() ? night.name + " · " + L10n.count("{0} 杯", glasses) : L10n.count("今晚调了 {0} 杯", glasses)
    }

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
                        Text(verbatim: total).font(InkFont.display(29))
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
