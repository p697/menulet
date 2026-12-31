import Catalog
import Engine
import Ink
import SwiftUI

/// What a friend holds: the menu itself, and a place for a name. A touch on a glass circles it. Nothing here changes the menu.
struct PartyOrderPage: View {
    /// What was just ordered, and what to put back if it was not meant.
    private struct Taken { let order: PartyNight.Order, name: String, wasMade: Bool }

    @Binding var night: PartyNight
    let catalog: Catalog
    @State private var name = ""
    @State private var choice: UUID?
    @State private var taken: Taken?
    @State private var foot: CGFloat = 170
    @State private var way = PartyWay()
    @FocusState private var writing: Bool
    @Environment(\.inkTheme) private var theme
    @Environment(\.isOpenSpread) private var isOpenSpread
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        ZStack {
            if let taken, let drink = night.menu.drinks.first(where: { $0.id == taken.order.drink }) {
                thanks(taken, drink).transition(PartyTurn(way: way))
            } else {
                page.transition(PartyTurn(way: way))
            }
        }
        .animation(reduced ? .easeOut(duration: 0.2) : .smooth(duration: 0.36), value: taken?.order.id)
        .sensoryFeedback(.selection, trigger: choice)
        .sensoryFeedback(.success, trigger: taken?.order.id) { _, new in new != nil }
    }

    /// The older prints do not know where their drinks are, and letters in a painting do not grow.
    private var isPainted: Bool { night.menu.selectedPosterStyle.isPainting && !typeSize.isAccessibilitySize }

    private var chosen: DrinkMenu.Drink? { night.menu.drinks.first { $0.id == choice } }

    private var page: some View {
        PaperSpread {
            if isPainted {
                ZStack(alignment: .bottom) {
                    GeometryReader { page in
                        let bend = Fold.bend(in: page, leaving: 200), room = bend?.lowerBound ?? page.size.height - (isOpenSpread ? 0 : foot)
                        PartyPainting(menu: night.menu, catalog: catalog, room: CGSize(width: page.size.width, height: max(1, room)), choice: picked)
                    }
                    // The keyboard only comes up over the painting. What was picked is written above the name.
                    .ignoresSafeArea(.keyboard)
                    if !isOpenSpread {
                        VStack(spacing: 0) {
                            line.padding(.horizontal, 21).padding(.top, 6)
                            entry
                        }
                        .frame(maxWidth: .infinity)
                        .background { PaperBackground().ignoresSafeArea() }
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { foot = $0 }
                    }
                }
            } else {
                VStack(spacing: 0) {
                    list
                    // A row picked further up is out of sight once the keyboard is there.
                    if writing, chosen != nil { line.padding(.horizontal, 21).padding(.top, 6) }
                    entry
                }
            }
        } facing: {
            if isPainted {
                VStack(spacing: 0) {
                    beside.frame(maxHeight: .infinity)
                    entry
                }
            } else {
                MenuPicture(menu: night.menu, catalog: catalog).padding(28).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .inkToolbar {
            ToolbarItem(placement: .automatic) {
                if !night.orders.isEmpty {
                    Button(L10n.tr("都点好了")) { night.stage = .bar }.font(InkFont.item(17)).accessibilityIdentifier("party.done")
                }
            }
        }
    }

    /// Touched again, a drink is let go.
    private var picked: Binding<UUID?> {
        Binding { choice } set: { id in
            choice = choice == id ? nil : id
            writing = false
        }
    }

    /// What was picked, with its picture: the keyboard may cover the painting, but not this. Before that, what to do with the page.
    private var line: some View {
        HStack(spacing: 12) {
            if let chosen {
                FolioDrink(recipe: chosen.snapshot.recipe, wash: false).frame(width: 38, height: 48)
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: night.menu.drinkName(chosen)).font(InkFont.item(18)).lineLimit(1)
                    Text(verbatim: chosen.snapshot.recipe.tagline).font(InkFont.body(14)).foregroundStyle(theme.inkSoft).lineLimit(1)
                }
                Spacer(minLength: 0)
            } else {
                Text(verbatim: hint).font(InkFont.body(16)).foregroundStyle(theme.inkSoft).multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }
        }
        .minimumScaleFactor(0.8).frame(maxWidth: 420, minHeight: 52)
        // The circled glass has said it already.
        .accessibilityHidden(chosen != nil)
    }

    /// The host still holds the phone when the page first opens.
    private var hint: String { night.orders.isEmpty ? L10n.tr("把手机给朋友，想喝哪杯就点哪杯") : L10n.tr("想喝哪杯就点哪杯") }

    /// Open, the drink that was picked lies beside the menu.
    private var beside: some View {
        VStack(spacing: 10) {
            if let chosen {
                FolioDrink(recipe: chosen.snapshot.recipe).frame(maxHeight: 300).accessibilityHidden(true)
                Text(verbatim: night.menu.drinkName(chosen)).font(InkFont.display(27))
                Text(verbatim: chosen.snapshot.recipe.tagline).font(InkFont.body(16)).foregroundStyle(theme.inkSoft)
            } else {
                Text(verbatim: night.menu.displayTitle).font(InkFont.display(29)).accessibilityAddTraits(.isHeader)
                Text(verbatim: hint).font(InkFont.body(16)).foregroundStyle(theme.inkSoft)
            }
        }
        .multilineTextAlignment(.center).padding(28)
    }

    private var list: some View {
        InkScroll {
            VStack(alignment: .leading, spacing: 0) {
                if !isOpenSpread {
                    Text(verbatim: night.menu.displayTitle).font(InkFont.display(29)).accessibilityAddTraits(.isHeader).accessibilityIdentifier("party.menu")
                    Text(verbatim: hint).font(InkFont.body(16)).foregroundStyle(theme.inkSoft).fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 4).padding(.bottom, 8)
                }
                ForEach(night.menu.drinks) { drink in
                    let chosen = choice == drink.id
                    Button { picked.wrappedValue = drink.id } label: {
                        PartyRow(recipe: drink.snapshot.recipe, name: night.menu.drinkName(drink), line: drink.snapshot.recipe.tagline) {
                            HandCheck(color: theme.accent, progress: chosen ? 1 : 0).frame(width: 26, height: 26)
                        }
                    }
                    .buttonStyle(.plain).accessibilityElement(children: .combine).accessibilityAddTraits(chosen ? .isSelected : [])
                    .accessibilityIdentifier("party.want.\(drink.snapshot.recipe.id)")
                }
            }
            .frame(maxWidth: 640).frame(maxWidth: .infinity)
            .padding(.horizontal, 21).padding(.top, 10).padding(.bottom, 20)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    /// Beside the button, where the keyboard never covers it.
    private var entry: some View {
        VStack(spacing: 0) {
            TextField(L10n.tr("怎么称呼你"), text: $name).font(InkFont.body(19)).focused($writing).submitLabel(.done)
                #if os(iOS)
                .textContentType(.nickname)
                #endif
                .autocorrectionDisabled()
                .frame(minHeight: 48).overlay(alignment: .bottom) { Rectangle().fill(theme.ink.opacity(0.35)).frame(height: 0.8) }
                .frame(maxWidth: 420).padding(.horizontal, 21).padding(.bottom, 6).accessibilityIdentifier("party.name")
            PartyButton(title: L10n.tr("就要这杯"), id: "party.confirm", enabled: choice != nil) {
                guard let drink = chosen else { return }
                let wasMade = night.made.contains(drink.id)
                night.order(drink, for: name)
                way.goes(to: 1)
                taken = night.orders.last.map { Taken(order: $0, name: name, wasMade: wasMade) }
                name = ""
                choice = nil
            }
        }
    }

    private func thanks(_ taken: Taken, _ drink: DrinkMenu.Drink) -> some View {
        PaperSpread {
            VStack(spacing: 14) {
                Spacer(minLength: 0)
                if !isOpenSpread { FolioDrink(recipe: drink.snapshot.recipe).frame(maxHeight: 240) }
                Text(verbatim: L10n.tr("{0}的{1}", taken.order.guest, night.menu.drinkName(drink))).font(InkFont.display(27))
                    .multilineTextAlignment(.center).accessibilityAddTraits(.isHeader).accessibilityIdentifier("party.thanks")
                Text(L10n.tr("记下了，把手机给下一位")).font(InkFont.body(17)).foregroundStyle(theme.inkSoft).multilineTextAlignment(.center)
                Spacer(minLength: 0)
                HStack(spacing: 34) {
                    word(L10n.tr("换一杯"), "party.change") { takeBack(taken) }
                    word(L10n.tr("都点好了"), "party.all") { night.stage = .bar }
                }
                PartyButton(title: L10n.tr("下一位"), id: "party.next") {
                    // The menu goes on to someone else, not back.
                    way.goes(to: 2)
                    self.taken = nil
                    way.starts()
                }
            }
            .padding(.horizontal, 24).frame(maxWidth: .infinity)
        } facing: {
            FolioDrink(recipe: drink.snapshot.recipe).padding(50).frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func word(_ title: String, _ id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(verbatim: title).font(InkFont.item(18)).foregroundStyle(theme.accent).frame(minHeight: 48).contentShape(.rect) }
            .buttonStyle(.plain).accessibilityIdentifier(id)
    }

    /// The menu as it was a moment ago, with the drink still circled and the name still written.
    private func takeBack(_ taken: Taken) {
        way.goes(to: 0)
        night.cancel(taken.order)
        if taken.wasMade { night.made.insert(taken.order.drink) }
        name = taken.name
        choice = taken.order.drink
        self.taken = nil
    }
}

// MARK: The painting

/// Every page of a painted menu, whole where it fits and one under the other where there are more.
private struct PartyPainting: View {
    let menu: DrinkMenu
    let catalog: Catalog
    let room: CGSize
    @Binding var choice: UUID?
    @State private var heights: [Int: CGFloat] = [:]

    var body: some View {
        let pages = menu.artworkPages(in: catalog), wide = min(600, room.width - 36), high = room.height - 20
        InkScroll {
            VStack(spacing: 18) {
                ForEach(pages.indices, id: \.self) { page in
                    let tall = (heights[page] ?? 634) / DrinkMenuArtPage.size.width, fit = min(wide, high / tall)
                    // A long image shrunk to one screen could not be read; it scrolls. Any other page stands whole above the fold.
                    let width = max(1, tall > 2.2 && fit < wide * 0.62 ? wide : fit)
                    MenuPicture(menu: menu, catalog: catalog, page: page, measured: { heights[page] = $0 })
                        .overlayPreferenceValue(MenuNameFrames.self) { frames in
                            MenuGlasses(menu: menu, drinks: pages[page], frames: frames, choice: $choice)
                        }
                        .frame(width: width, height: width * tall)
                }
            }
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: room.height)
            // Named on the scroll view itself, the name would take the place of the drinks inside.
            .accessibilityElement(children: .contain)
            .accessibilityLabel(menu.displayTitle)
            .accessibilityIdentifier("party.menu")
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(width: room.width, height: room.height)
    }
}
