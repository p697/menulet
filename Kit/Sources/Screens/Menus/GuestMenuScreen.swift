import Catalog
import Engine
import Ink
import SwiftUI

/// Pass the phone around without exposing the host's editing and sharing tools.
public struct GuestMenuScreen: View {
    let menu: DrinkMenu
    let catalog: Catalog
    @Binding var order: HouseOrder
    let open: (() -> Void)?
    let manage: (() -> Void)?
    let close: (() -> Void)?
    let follow: (RecipeSnapshot) -> Void
    @State private var ticket: HouseOrder.Ticket?
    @Environment(\.inkTheme) private var theme

    public init(menu: DrinkMenu, catalog: Catalog, order: Binding<HouseOrder>, close: (() -> Void)? = nil, manage: (() -> Void)? = nil,
                open: (() -> Void)? = nil, follow: @escaping (RecipeSnapshot) -> Void) {
        self.menu = menu
        self.catalog = catalog
        _order = order
        self.manage = manage
        self.open = open
        self.close = close
        self.follow = follow
    }

    public var body: some View {
        if let close {
            NavigationStack {
                page.sheetCloseButton(close, identifier: "guest.close")
                    .navigationTitle(L10n.tr("点单"))
                    #if os(iOS)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbarBackground(.hidden, for: .navigationBar)
                    #endif
            }
        } else { page }
    }

    private var page: some View {
        VStack(spacing: 0) {
            InkScroll {
                LazyVStack(spacing: 0) {
                    if let open {
                        Button(action: open) {
                            invitation.contentShape(.rect)
                                .overlay(alignment: .topTrailing) {
                                    Image(systemName: "paintpalette")
                                        .font(.system(size: 19))
                                        .frame(width: 40, height: 40)
                                        .background(theme.paper, in: Circle())
                                        .padding(8)
                                }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(menu.displayTitle)
                        .accessibilityHint(L10n.tr("酒单设计"))
                        .accessibilityIdentifier("menus.open.\(menu.id)")
                    } else { invitation }
                    ForEach(menu.drinks) { drink in
                        GuestMenuLine(drink: drink, menu: menu, catalog: catalog, count: Binding(
                            get: { order[drink] }, set: { order[drink] = $0 }
                        ))
                        Divider()
                    }
                    if let manage {
                        Button(L10n.tr("管理酒单"), action: manage).font(InkFont.body(16))
                            .foregroundStyle(theme.accent).frame(minHeight: 52)
                            .accessibilityIdentifier("menus.manage")
                    }
                }
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 19).padding(.bottom, 16)
            }
            if close != nil || order.total > 0 {
                review.padding(.horizontal, 19).padding(.vertical, 9)
            }
        }
        .background(PaperBackground())
        .sensoryFeedback(.selection, trigger: order.total)
        .navigationDestination(isPresented: Binding(get: { ticket != nil }, set: { if !$0 { ticket = nil } })) {
            if let ticket {
                OrderSlip(menu: menu, ticket: ticket, count: order.total, follow: follow) {
                    order = HouseOrder()
                    self.ticket = nil
                }.paperBack()
            }
        }
        .foregroundStyle(theme.ink)
        .onChange(of: menu) {
            order.reconcile(with: menu)
            if ticket != nil { ticket = order.total == 0 ? nil : order.ticket(for: menu, catalog: catalog) }
        }
    }

    private var invitation: some View {
        VStack(spacing: 3) {
            if CoastArt.available {
                Color.clear.frame(height: 148)
                    .overlay { CoastArt(menu.frontispiece).scaledToFill() }.clipped()
                    .mask(LinearGradient(stops: [
                        .init(color: .clear, location: 0), .init(color: .black, location: 0.13),
                        .init(color: .black, location: 0.85), .init(color: .clear, location: 1)
                    ], startPoint: .top, endPoint: .bottom))
                    .blendMode(theme.isNight ? .normal : .multiply)
            }
            Text(verbatim: menu.displayTitle)
                .font(InkFont.body(25))
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("guest.title")
            if !menu.subtitle.isEmpty && menu.subtitle != menu.displayTitle {
                Text(verbatim: menu.subtitle).font(InkFont.english(21)).foregroundStyle(theme.accent)
            }
            FolioRule().padding(.top, 12)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.top, 8)
    }

    private var review: some View {
        Button { ticket = order.ticket(for: menu, catalog: catalog) } label: {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) { reviewTitle }.fixedSize(horizontal: true, vertical: false)
                VStack(spacing: 6) { reviewTitle }
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: 420)
        }
        .buttonStyle(.ink)
        .disabled(order.total == 0)
        .accessibilityIdentifier("guest.review")
    }

    @ViewBuilder private var reviewTitle: some View {
        Text(L10n.tr("查看点单"))
        CountText("{0} 杯", count: order.total).monospacedDigit()
        Image(systemName: "arrow.forward").font(.system(size: 13)).accessibilityHidden(true)
    }
}

private struct GuestMenuLine: View {
    let drink: DrinkMenu.Drink
    let menu: DrinkMenu
    let catalog: Catalog
    @Binding var count: Int
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.inkTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let recipe = drink.snapshot.recipe
        let copy = menu.designOptions.text[drink.id.uuidString]
        let right = copy?.illustrationOnRight ?? (menu.designOptions.layout == .right)
        let layout = typeSize >= .xLarge ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 14))
        layout {
            if !right || typeSize >= .xLarge { illustration }
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: menu.drinkName(drink))
                    .font(InkFont.body(18))
                    .accessibilityAddTraits(.isHeader)
                if copy?.name == nil && !recipe.isPersonal {
                    OriginalName(recipe.name, original: recipe.nameEn)
                        .font(InkFont.english(18))
                        .foregroundStyle(theme.inkSoft)
                }
                if menu.showsDescriptions, let note = copy?.note, !note.isEmpty {
                    Text(verbatim: note).font(InkFont.body(14))
                }
                if copy?.note?.isEmpty != false || !menu.showsDescriptions {
                    Text(verbatim: recipe.studioCaption).font(InkFont.body(14)).foregroundStyle(theme.inkSoft)
                }
                if count > 0 {
                    ServingsStepper(servings: $count, minimum: 0, label: menu.drinkName(drink))
                        .padding(.leading, -5)
                        .accessibilityIdentifier("guest.count.\(recipe.id)")
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            if right && typeSize < .xLarge { illustration }
            if count == 0 {
                Button { count = 1 } label: {
                    Image(systemName: "plus").font(.system(size: 21, weight: .light))
                        .frame(width: 32, height: 32).overlay(Circle().stroke(theme.inkFaint, lineWidth: 0.8))
                        .foregroundStyle(theme.accent).frame(width: 44, height: 44)
                }.buttonStyle(.plain)
                .accessibilityLabel(L10n.tr("添加「{0}」", menu.drinkName(drink)))
                .accessibilityIdentifier("guest.add." + recipe.id)
            }
        }
        .padding(.vertical, 8)
    }

    private var illustration: some View {
        Button { count += 1 } label: {
            FolioDrink(recipe: drink.snapshot.recipe)
                .background {
                    if menu.selectedPosterStyle == .signatureList {
                        CoastArt("menu-orbit")
                    }
                }
                .frame(width: typeSize >= .xLarge ? 160 : 99, height: typeSize >= .xLarge ? 158 : 99)
                .overlay(alignment: .topLeading) {
                    if count > 0 {
                        Text(verbatim: "×\(count)")
                            .font(.custom(InkFont.hand, fixedSize: 20))
                            .foregroundStyle(theme.accent)
                            .contentTransition(.numericText())
                            .frame(width: 37, height: 26)
                            .background(theme.paper.opacity(0.90), in: Ellipse())
                            .overlay(HandCircle(color: theme.accent, seed: 15))
                            .rotationEffect(.degrees(-9))
                            .transition(.scale(scale: 1.15).combined(with: .opacity))
                    }
                }
                .animation(reduced ? nil : .easeOut(duration: 0.24), value: count)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(count >= 12)
        .accessibilityLabel(Text(verbatim: L10n.tr("添加「{0}」", menu.drinkName(drink))))
        .accessibilityIdentifier("guest.pour.\(drink.snapshot.recipe.id)")
    }
}

private struct OrderSlip: View {
    let menu: DrinkMenu
    let ticket: HouseOrder.Ticket
    let count: Int
    let follow: (RecipeSnapshot) -> Void
    let clear: () -> Void
    @State private var confirmingClear = false
    @State private var checked = Set<HouseOrder.Supply.Key>()
    @Environment(\.inkTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        InkScroll {
            LazyVStack(alignment: .leading, spacing: 0) {
                Text(verbatim: menu.displayTitle)
                    .font(InkFont.display(28)).padding(.vertical, 14)
                MenuSectionHeader(L10n.tr("点单"), english: "The order", count: count)
                ForEach(ticket.items) { item in
                    Button { follow(item.snapshot) } label: { ticketLine(item) }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("guest.follow.\(item.snapshot.recipe.id)")
                }
                MenuSectionHeader(L10n.tr("材料合计"), english: "For the bar").padding(.top, 28)
                Text(L10n.tr("仅汇总必需材料，装饰另备。"))
                    .font(InkFont.caption(14)).foregroundStyle(theme.inkSoft).padding(.vertical, 12)
                ForEach(ticket.supplies) { supply in
                    let selected = checked.contains(supply.id)
                    Button {
                        if selected { checked.remove(supply.id) } else { checked.insert(supply.id) }
                    } label: {
                        HStack(alignment: .center, spacing: 10) {
                            TickCircle(isOn: selected)
                            Text(verbatim: supply.name)
                                .font(InkFont.item(16))
                                .strikethrough(selected)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Text(amounts: Serving.text(for: supply.amount), size: 16)
                                .font(InkFont.body(16)).monospacedDigit()
                        }
                        .foregroundStyle(selected ? theme.inkSoft : theme.ink)
                        .frame(minHeight: 44).padding(.vertical, 3)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(supply.name + L10n.clauseSeparator + Serving.text(for: supply.amount, spoken: true))
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .accessibilityIdentifier("guest.supply.\(supply.id.ingredient.rawValue).\(supply.id.unit.rawValue)")
                }
                FolioRule().padding(.vertical, 18)
                Button(L10n.tr("清空点单")) { confirmingClear = true }
                    .buttonStyle(.inkQuiet)
                    .frame(maxWidth: .infinity)
                    .accessibilityIdentifier("guest.clear")
                    .confirmationDialog(L10n.tr("清空点单"), isPresented: $confirmingClear, titleVisibility: .visible) {
                        Button(L10n.tr("清空"), role: .destructive, action: clear)
                    }
            }
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 22).padding(.bottom, 32)
        }
        .background(PaperBackground())
        .navigationTitle(L10n.tr("点单"))
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarVisibility(.visible, for: .navigationBar)
        #endif
    }

    private func ticketLine(_ item: HouseOrder.Item) -> some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 10))
        return layout {
            if typeSize < .xLarge {
                FolioDrink(recipe: item.snapshot.recipe, wash: false)
                    .frame(width: 48, height: 64)
                    .accessibilityHidden(true)
            }
            Text(verbatim: item.name)
                .font(InkFont.item(19))
                .frame(maxWidth: .infinity, alignment: .leading)
            CountText("{0} 杯", count: item.snapshot.servings)
                .font(InkFont.body(16)).monospacedDigit()
            Label(L10n.tr("跟着调"), systemImage: "arrow.forward")
                .labelStyle(InkLabelStyle(iconTrailing: true)).font(InkFont.item(15))
                .foregroundStyle(theme.accent)
        }
        .frame(minHeight: 52)
        .padding(.vertical, 8)
        .contentShape(.rect)
    }
}
