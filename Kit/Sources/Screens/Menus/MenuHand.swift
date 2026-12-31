import Catalog
import Engine
import Ink
import SwiftUI

/// What of a menu is in hand. The page of an evening and the page of a menu that is kept are changed the same way.
public enum MenuHold: Hashable {
    case drink(UUID), more
    /// What a drink is called on this menu.
    case name(UUID)
    case words(PrintLine)
    case sticker(UUID)

    var drink: UUID? { if case .drink(let id) = self { id } else if case .name(let id) = self { id } else { nil } }
    /// Written with the keyboard up.
    var isWriting: Bool { switch self { case .name, .words: true; default: false } }
}

/// The drinks that could stand in the place in hand, and what else can be done with it.
struct MenuHand: View {
    @Binding var hold: MenuHold?
    let menu: DrinkMenu
    let candidates: [PartyScreen.Candidate]
    let catalog: Catalog
    let change: ((inout DrinkMenu) -> Void) -> Void
    /// Every drink there is, to pick from: for a place, or for the end of the menu.
    let browse: (UUID?) -> Void
    var pour: ((DrinkMenu.Drink) -> Void)?
    @Environment(\.inkTheme) private var theme
    @Environment(\.accessibilityVoiceOverEnabled) private var isSpoken
    @Environment(\.accessibilitySwitchControlEnabled) private var isSwitched

    private var drink: DrinkMenu.Drink? { hold?.drink.flatMap { id in menu.drinks.first { $0.id == id } } }
    private var offered: [PartyScreen.Candidate] {
        let here = Set(menu.drinks.map { $0.snapshot.recipe.cocktailID })
        return candidates.filter { !here.contains($0.recipe.cocktailID) }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 18) {
                Text(verbatim: hint).font(InkFont.body(15)).foregroundStyle(theme.inkSoft).lineLimit(2).minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity, alignment: .leading).accessibilityIdentifier("menu.hint")
                if case .sticker(let id) = hold {
                    MenuWord(L10n.tr("拿掉"), "menu.drop", color: theme.ink) { change { $0.design?.stickers?.removeAll { $0.id == id } }; hold = nil }
                } else if let drink, menu.drinks.count > 1 {
                    MenuWord(L10n.tr("拿掉"), "menu.drop", color: theme.ink) { change { $0.take(off: drink.id) }; hold = nil }
                }
                // Touching the drink again, or the bare page, puts it down. That cannot be done by whoever does not touch the page.
                if isSpoken || isSwitched { MenuWord(L10n.tr("算了"), "menu.cancel", color: theme.ink) { hold = nil } }
            }
            .padding(.horizontal, 21).frame(minHeight: 48)
            if hold == .more || drink != nil {
                InkScroll(.horizontal) {
                    MenuCupRow {
                        ForEach(offered) { candidate in
                            MenuCup(candidate.recipe, name: candidate.missing.map { L10n.tr("还差{0}", $0.name) } ?? candidate.recipe.name, id: "menu.swap.", far: candidate.missing != nil) {
                                take(candidate.recipe)
                            }
                            .accessibilityLabel(candidate.recipe.name).accessibilityValue(candidate.missing.map { L10n.tr("还差{0}", $0.name) } ?? "")
                        }
                        MenuCupButton(L10n.tr("全部"), icon: "ellipsis", id: "menu.browse") { browse(drink?.id) }
                    }
                }
                .frame(height: 104)
                .id(hold)
            }
            if let drink {
                HStack(spacing: 22) {
                    if let pour { MenuWord(L10n.tr("调这杯"), "menu.pour", color: theme.ink) { pour(drink) } }
                    MenuWord(L10n.tr("改名"), "menu.name", color: theme.ink) { hold = .name(drink.id) }
                    Spacer(minLength: 0)
                    if menu.drinks.count > 1 {
                        arrow(drink.id, forward: false)
                        arrow(drink.id, forward: true)
                    }
                }
                .padding(.leading, 21).padding(.trailing, 10).frame(minHeight: 48)
            }
        }
        .accessibilityAction(.escape) { hold = nil }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .frame(maxWidth: 600)
    }

    private var hint: String {
        if case .sticker(let id) = hold {
            return menu.designOptions.stickers?.first { $0.id == id }.flatMap { MenuStickerAsset(rawValue: $0.asset)?.name } ?? ""
        }
        return drink.map { L10n.tr("把{0}换成", menu.drinkName($0)) } ?? L10n.tr("加一杯")
    }

    private func take(_ recipe: Recipe) {
        let old = drink?.id
        change { $0.put(recipe, for: old, catalog: catalog) }
        hold = nil
    }

    private func arrow(_ id: UUID, forward: Bool) -> some View {
        Button { change { $0.move(id, forward: forward) } } label: {
            Image(systemName: forward ? "arrow.forward" : "arrow.backward").font(.system(size: 16, weight: .light)).frame(width: 44, height: 44).contentShape(.rect)
        }
        .buttonStyle(.plain).foregroundStyle(theme.ink)
        .disabled((forward ? menu.drinks.last : menu.drinks.first)?.id == id)
        .opacity((forward ? menu.drinks.last : menu.drinks.first)?.id == id ? 0.3 : 1)
        .accessibilityLabel(forward ? L10n.tr("往后挪") : L10n.tr("往前挪"))
        .accessibilityIdentifier(forward ? "menu.later" : "menu.sooner")
    }
}

/// The menu's own words, written while the page above shows them.
struct MenuWriting: View {
    @Binding var hold: MenuHold?
    let menu: DrinkMenu
    let change: ((inout DrinkMenu) -> Void) -> Void
    @State private var tall: CGFloat = 200
    /// The day before it was taken off, should it be wanted back.
    @State private var day: Date?
    @State private var captioned = false
    @Environment(\.inkTheme) private var theme

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                InkConfirmButton { hold = nil }.accessibilityLabel(L10n.tr("保存修改")).accessibilityIdentifier("menu.written")
            }
            .padding(.trailing, 10)
            ScrollViewReader { page in
                InkScroll {
                    VStack(alignment: .leading, spacing: 14) {
                        if let id = hold?.drink, let drink = menu.drinks.first(where: { $0.id == id }) { name(drink) } else { lines }
                    }
                    .padding(.horizontal, 24).padding(.bottom, 14)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { tall = $0 }
                }
                .onAppear { if hold == .words(.note) { page.scrollTo(PrintLine.note, anchor: .top) } }
            }
            .frame(maxHeight: min(tall, 236))
        }
        .frame(maxWidth: 600).frame(maxWidth: .infinity)
        .background { PaperBackground().ignoresSafeArea() }
        .overlay(alignment: .top) { HandRule(seed: 719, color: theme.inkFaint.opacity(0.45)).padding(.horizontal, 20) }
        .foregroundStyle(theme.ink).tint(theme.accent)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }

    @ViewBuilder private var lines: some View {
        // A title kept out of the print is offered again, in grey.
        let hidden = menu.designOptions.showsTitle || menu.title.isEmpty ? nil : menu.title
        UnderlineField(hidden ?? L10n.tr("酒单名称"), text: writing(120) { $0.printsTitle ? $0.displayTitle : "" } set: { menu, words in
            // The line under it said the old title in English.
            if DrinkMenu.isEcho(menu.subtitle) { menu.subtitle = "" }
            menu.title = words
            menu.designOptions.showsTitle = true
        }, label: L10n.tr("酒单名称"), font: InkFont.title(24), focusOnAppear: hold == .words(.title), clearsWhileWriting: true)
            .accessibilityIdentifier("menu.title")
        UnderlineField(L10n.tr("副标题"), text: writing(500) { $0.displaySubtitle } set: { $0.subtitle = $1 }, axis: .vertical, lines: 1...3, clearsWhileWriting: true)
            .accessibilityIdentifier("menu.subtitle")
        if captioned || !menu.designOptions.caption.isEmpty {
            UnderlineField(L10n.tr("页脚留言（选填）"), text: writing(200) { $0.designOptions.caption } set: { $0.designOptions.caption = $1 },
                           focusOnAppear: captioned || hold == .words(.note), axis: .vertical, lines: 1...3, clearsWhileWriting: true)
                .id(PrintLine.note)
                .accessibilityIdentifier("menu.caption")
                // Emptied, it stays until the writing is done.
                .onAppear { captioned = true }
        } else {
            MenuWord(L10n.tr("页脚留言（选填）"), "menu.add-caption", color: theme.inkSoft) { captioned = true }
        }
        HStack {
            InkToggle(L10n.tr("显示日期"), isOn: Binding { menu.date != nil } set: { on in
                if !on { day = menu.date }
                change { $0.date = on ? day ?? .now : nil }
            })
            if let date = menu.date {
                DatePicker(L10n.tr("日期"), selection: Binding { date } set: { day in change { $0.date = day } }, displayedComponents: .date)
                    .datePickerStyle(.compact).labelsHidden().accessibilityIdentifier("menu.date")
            }
        }
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 20) { details }
            VStack(alignment: .leading) { details }
        }
    }

    @ViewBuilder private var details: some View {
        InkToggle(L10n.tr("介绍"), isOn: turning(\.showsDescriptions))
        InkToggle(L10n.tr("用量"), isOn: turning(\.showsMeasures))
        InkToggle(L10n.tr("酒精度"), isOn: turning(\.designOptions.showsStrength))
    }

    @ViewBuilder private func name(_ drink: DrinkMenu.Drink) -> some View {
        let key = drink.id.uuidString
        UnderlineField(drink.snapshot.recipe.name, text: writing(120) { $0.designOptions.text[key]?.name ?? drink.snapshot.recipe.name }
                       set: { $0.designOptions.text[key, default: .init()].name = $1 }, label: L10n.tr("酒名"), font: InkFont.title(24), focusOnAppear: true, clearsWhileWriting: true)
            .accessibilityIdentifier("menu.drink-name")
        if menu.showsDescriptions {
            UnderlineField(L10n.tr("一句话介绍（选填）"), text: writing(500) { $0.designOptions.text[key]?.note ?? drink.snapshot.recipe.tagline }
                           set: { $0.designOptions.text[key, default: .init()].note = $1 }, axis: .vertical, lines: 1...3, clearsWhileWriting: true)
                .accessibilityIdentifier("menu.drink-note")
        }
    }

    /// Only what was really typed is a change: opening a line and leaving it alone writes nothing.
    private func writing(_ most: Int, _ read: @escaping (DrinkMenu) -> String, set: @escaping (inout DrinkMenu, String) -> Void) -> Binding<String> {
        Binding { read(menu) } set: { words in
            let words = String(words.prefix(most))
            if words != read(menu) { change { set(&$0, words) } }
        }
    }

    private func turning(_ path: WritableKeyPath<DrinkMenu, Bool>) -> Binding<Bool> {
        Binding { menu[keyPath: path] } set: { on in change { $0[keyPath: path] = on } }
    }
}

/// The table a menu lies on. The keyboard comes up over it with the words being written, and the page moves up just as far as
/// it takes for the same words to be seen where they are printed.
struct MenuDesk: ViewModifier {
    static let sheet = "menu.sheet", table = "menu.table"
    @Binding var hold: MenuHold?
    let menu: DrinkMenu
    let written: CGRect?
    /// What lies before the column with the words, on a sheet open across a fold.
    var aside: CGFloat = 0
    let change: ((inout DrinkMenu) -> Void) -> Void
    @State private var panel = CGRect.zero
    @Environment(\.accessibilityReduceMotion) private var reduced

    private var lift: CGFloat {
        guard hold?.isWriting == true, let written, panel.height > 0, written.maxX > panel.minX, written.minX < panel.maxX else { return 0 }
        return max(0, written.maxY + 16 - panel.minY)
    }

    func body(content: Content) -> some View {
        content
            .coordinateSpace(.named(Self.sheet))
            .offset(y: -lift)
            .ignoresSafeArea(.keyboard)
            .overlay(alignment: .bottomTrailing) {
                if hold?.isWriting == true {
                    MenuWriting(hold: $hold, menu: menu, change: change)
                        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.table)) } action: { panel = $0 }
                        .padding(.leading, aside)
                        .transition(reduced ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                }
            }
            .coordinateSpace(.named(Self.table))
            .animation(reduced ? .easeOut(duration: 0.2) : .smooth(duration: 0.3), value: hold)
            .animation(reduced ? nil : .smooth(duration: 0.3), value: lift)
    }
}

// MARK: Pieces

struct MenuWord: View {
    let title: String
    let id: String
    let color: Color?
    let action: () -> Void
    @Environment(\.inkTheme) private var theme

    init(_ title: String, _ id: String, color: Color? = nil, action: @escaping () -> Void) {
        (self.title, self.id, self.color, self.action) = (title, id, color, action)
    }

    var body: some View {
        Button(action: action) { Text(verbatim: title).font(InkFont.body(16)).foregroundStyle(color ?? theme.accent).frame(minHeight: 44).contentShape(.rect) }
            .buttonStyle(.plain).fixedSize().accessibilityIdentifier(id)
    }
}

/// Cups side by side, a little way apart.
struct MenuCupRow<Cups: View>: View {
    @ViewBuilder let cups: Cups
    @Environment(\.isStaticRender) private var isStatic

    var body: some View {
        Group {
            if isStatic { HStack(alignment: .bottom, spacing: 4) { cups } } else { LazyHStack(alignment: .bottom, spacing: 4) { cups } }
        }
        .padding(.horizontal, 15)
    }
}

struct MenuCup: View {
    let recipe: Recipe
    let name: String
    let id: String
    let far: Bool
    let action: () -> Void
    @Environment(\.inkTheme) private var theme

    init(_ recipe: Recipe, name: String, id: String, far: Bool = false, action: @escaping () -> Void) {
        (self.recipe, self.name, self.id, self.far, self.action) = (recipe, name, id, far, action)
    }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                FolioDrink(recipe: recipe, wash: false).frame(width: 58, height: 68).opacity(far ? 0.4 : 1)
                Text(verbatim: name).font(InkFont.body(13)).foregroundStyle(far ? theme.inkSoft : theme.ink).lineLimit(1).minimumScaleFactor(0.75)
            }
            .frame(width: 76).frame(minHeight: 96, alignment: .bottom).contentShape(.rect)
        }
        .buttonStyle(.plain).accessibilityIdentifier(id + recipe.id)
    }
}

struct MenuCupButton: View {
    let title: String
    let icon: String
    let id: String
    let action: () -> Void

    init(_ title: String, icon: String, id: String, action: @escaping () -> Void) { (self.title, self.icon, self.id, self.action) = (title, icon, id, action) }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon).font(.system(size: 24, weight: .ultraLight)).frame(height: 68)
                Text(verbatim: title).font(InkFont.body(13)).lineLimit(1).minimumScaleFactor(0.75)
            }
            .frame(width: 76).frame(minHeight: 96, alignment: .bottom).contentShape(.rect)
        }
        .buttonStyle(.plain).accessibilityIdentifier(id)
    }
}
