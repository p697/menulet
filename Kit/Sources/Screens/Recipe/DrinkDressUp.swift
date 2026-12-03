import Catalog
import Ink
import SwiftUI

/// "打扮这杯": the glass, colour, ice and garnish, each a row of drawings to circle. Every choice shows on the drink above
/// as it is made, and every drawing shows the drink as it is now: the glasses hold its colour, the ice sits in its glass.
public struct DrinkDressUp: View {
    public enum Tab: CaseIterable, Sendable {
        case glass, color, ice, citrus, garnish

        var title: String {
            switch self {
            case .glass: L10n.tr("杯子")
            case .color: L10n.tr("颜色")
            case .ice: L10n.tr("冰")
            case .citrus: L10n.tr("果片")
            case .garnish: L10n.tr("点缀")
            }
        }
    }

    @Binding var draft: RecipeDraft
    let catalog: Catalog
    @State private var tab: Tab
    @Environment(\.inkTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isStaticRender) private var isStatic

    public init(draft: Binding<RecipeDraft>, catalog: Catalog, tab: Tab = .glass) {
        _draft = draft
        self.catalog = catalog
        _tab = State(initialValue: tab)
    }

    public var body: some View {
        let look = draft.displayLook(catalog: catalog)
        return VStack(alignment: .leading, spacing: 10) {
            tabs
            if isStatic {
                // ImageRenderer leaves scroll views blank: lay the row out as it first shows.
                row(look).padding(.horizontal, 16).fixedSize().frame(maxWidth: .infinity, alignment: .leading).clipped()
            } else {
                // Each row opens from its start, or on the current choice.
                ScrollViewReader { reader in
                    ScrollView(.horizontal) { row(look) }
                        .scrollIndicators(.hidden)
                        .contentMargins(.horizontal, 16, for: .scrollContent)
                        .onAppear { if let id = selectedID { reader.scrollTo(id, anchor: .center) } }
                }
                .id(tab)
            }
            if tab == .color { textures(look).padding(.horizontal, 8) }
        }
        .sensoryFeedback(.selection, trigger: draft.glass)
        .sensoryFeedback(.selection, trigger: draft.ice)
        .sensoryFeedback(.selection, trigger: draft.garnish)
        .sensoryFeedback(.selection, trigger: draft.look)
    }

    private var tabs: some View {
        HStack(spacing: 20) {
            ForEach(Tab.allCases, id: \.self) { item in
                Button { withAnimation(Animation.ink(.snappy, reduceMotion: reduceMotion)) { tab = item } } label: {
                    Text(item.title)
                        .font(InkFont.item(16))
                        .foregroundStyle(tab == item ? theme.ink : theme.inkSoft)
                        .padding(.vertical, 6)
                        .overlay(alignment: .bottom) {
                            if tab == item { HandUnderline(color: theme.accent, seed: InkRandom.hash(item.title)).offset(y: 4).transition(.opacity) }
                        }
                        .frame(minHeight: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(tab == item ? .isSelected : [])
            }
        }
        .padding(.horizontal, 22)
    }

    // MARK: Badges

    private func row(_ look: DrinkLook) -> some View {
        HStack(alignment: .top, spacing: 6) { badges(look, selected: selectedID) }.padding(.vertical, 8)
    }

    /// The badge to bring into view when a row opens: the current choice.
    private var selectedID: String? {
        switch tab {
        case .glass: draft.glass.rawValue
        case .color: draft.look.colors.map { ColorChoice.id(for: $0, original: draft.original?.look.colors) } ?? ColorChoice.followID
        case .ice: draft.ice.rawValue
        case .citrus: draft.garnish.last { Self.citrus.contains($0) }?.rawValue
        case .garnish: draft.garnish.last { !Self.citrus.contains($0) }?.rawValue
        }
    }

    @ViewBuilder private func badges(_ look: DrinkLook, selected: String?) -> some View {
        switch tab {
        case .glass:
            ForEach(Glassware.allCases, id: \.self) { glass in
                DressBadge(glass.name, selected: draft.glass == glass) { draft.glass = glass } art: {
                    DrinkCloseUp(DrinkSpec(glass: glass, look: look, ice: .none, garnish: [], seed: InkRandom.hash(glass.rawValue)), framing: .glass)
                        .padding(7)
                }
                .id(glass.rawValue)
            }
        case .color:
            ForEach(colorChoices) { choice in
                DressBadge(choice.name, selected: choice.id == selected) { choose(choice) } art: {
                    InkSwatch(choice.swatch, seed: InkRandom.hash(choice.id)).padding(11)
                }
                .id(choice.id)
            }
        case .ice:
            ForEach(Ice.allCases, id: \.self) { ice in
                DressBadge(ice.name, selected: draft.ice == ice) { draft.ice = ice } art: {
                    // Always a rocks glass: ice reads clearly there, whatever the drink is served in.
                    DrinkCloseUp(DrinkSpec(glass: .rocks, look: look, ice: ice, garnish: [], seed: InkRandom.hash(draft.id)), framing: .glass)
                        .padding(7)
                }
                .id(ice.rawValue)
            }
        case .citrus, .garnish:
            ForEach(tab == .citrus ? Self.citrus : Self.others, id: \.self) { garnish in
                DressBadge(garnish.name, selected: draft.garnish.contains(garnish)) { draft.toggle(garnish) } art: {
                    DrinkCloseUp(DrinkSpec(glass: .rocks, look: look, ice: .none, garnish: [garnish], seed: InkRandom.hash(garnish.rawValue)), framing: .rim)
                }
                .id(garnish.rawValue)
            }
        }
    }

    // MARK: Colour

    /// Following the ingredients first, then the drink's own colour when reworking one, then the paint box.
    private var colorChoices: [ColorChoice] {
        // The ingredients that colour the drink most: plenty of it, and a strong colour.
        let poured = draft.items.compactMap(\.item)
            .compactMap { item in catalog[item.ingredient].map { (color: $0.color, weight: (item.amount.millilitres ?? 0) * (0.1 + RGB(hex: $0.color).saturation)) } }
            .filter { $0.weight > 0 }
            .sorted { $0.weight > $1.weight }
            .map(\.color)
        var choices = [ColorChoice(id: ColorChoice.followID, name: L10n.tr("跟随材料"), swatch: poured.isEmpty ? ["#F1D88A", "#C2302B", "#2A9AD4"] : poured)]
        if let original = draft.original?.look {
            choices.append(ColorChoice(id: ColorChoice.originalID, name: L10n.tr("原来的"), swatch: original.colors.reversed(), colors: original.colors,
                                       layered: original.layered))
        }
        return choices + ColorChoice.paints
    }

    /// Following the ingredients hands everything back to them; any other colour keeps the texture as it is.
    private func choose(_ choice: ColorChoice) {
        if choice.id == ColorChoice.followID {
            draft.look = LookChoice()
        } else {
            draft.look.colors = choice.colors
            draft.look.layered = choice.layered
        }
    }

    /// How clear or creamy, and whether it fizzes or wears a head. Each is picked on its own; the colour keeps following.
    private func textures(_ look: DrinkLook) -> some View {
        WordFlow(lineSpacing: 0) {
            ForEach(Texture.allCases, id: \.self) { texture in
                CircleChoice(texture.name, selected: texture.isOn(look)) { texture.pick(in: &draft.look, showing: look) }
            }
        }
    }

    // MARK: Garnish groups

    static let citrus: [Garnish] = [.lemonWheel, .lemonWedge, .lemonTwist, .limeWheel, .limeWedge, .limeTwist,
                                    .orangeWheel, .orangeSlice, .orangeTwist, .grapefruitSlice, .grapefruitTwist]
    static let others: [Garnish] = [.mint, .basil, .coriander, .rosemary, .cherry, .olive, .strawberry, .berries, .pineapple, .appleSlice, .lychee,
                                    .cucumber, .celery, .candiedGinger, .cinnamon, .nutmeg, .coffeeBeans, .flower, .jasmine,
                                    .chili, .onion, .passionFruit, .grapes, .saltRim, .sugarRim, .umbrella]
}

/// A round drawing to circle, named underneath.
private struct DressBadge<Art: View>: View {
    let title: String
    let selected: Bool
    let action: () -> Void
    let art: Art
    @Environment(\.inkTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(_ title: String, selected: Bool, action: @escaping () -> Void, @ViewBuilder art: () -> Art) {
        self.title = title
        self.selected = selected
        self.action = action
        self.art = art()
    }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 7) {
                art
                    .frame(width: 62, height: 62)
                    .background(Circle().fill(theme.paperShade.opacity(theme.isNight ? 0.9 : 0.75)))
                    .clipShape(.circle)
                    .overlay {
                        HandCircle(progress: selected ? 1 : 0, color: theme.accent, seed: InkRandom.hash(title))
                            .padding(-5)
                            .animation(Animation.ink(.easeOut(duration: 0.3), reduceMotion: reduceMotion), value: selected)
                    }
                    .padding(5)
                BadgeName {
                    Text(title).lineLimit(2).multilineTextAlignment(.center)
                    Text(BadgeName.longestWord(title)).hidden()
                }
                .font(InkFont.caption(12.5))
                .foregroundStyle(selected ? theme.ink : theme.inkSoft)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// A badge's name, wrapped within the badge or, when its longest word is wider, within that word, up to a limit: it
/// doesn't break inside a word ("Champagne"). The second view is that word, measured and not drawn.
private struct BadgeName: Layout {
    static let width: CGFloat = 74

    /// Chinese, Japanese and Thai break between any two words without spaces, so nothing needs widening.
    static func longestWord(_ title: String) -> String {
        guard !L10n.isChinese, !["ja", "th-TH"].contains(L10n.language) else { return "" }
        return title.components(separatedBy: " ").max { $0.count < $1.count } ?? ""
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = min(max(Self.width, subviews[1].sizeThatFits(.unspecified).width), Self.width * 1.6)
        return CGSize(width: width, height: subviews[0].sizeThatFits(ProposedViewSize(width: width, height: nil)).height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews[0].place(at: bounds.origin, proposal: ProposedViewSize(width: bounds.width, height: nil))
        subviews[1].place(at: bounds.origin, proposal: .unspecified)
    }
}

/// One colour to pick: a paint, the drink's original colours, or following the ingredients.
struct ColorChoice: Identifiable {
    let id: String
    let name: String
    /// What the badge shows, the strongest first.
    let swatch: [String]
    /// The colours this choice gives the drink, bottom to top; nil follows the ingredients.
    var colors: [String]? = nil
    var layered = false

    static let followID = "follow"
    static let originalID = "original"

    /// The badge `colors` came from, so it stays circled.
    static func id(for colors: [String], original: [String]?) -> String {
        if colors == original { return originalID }
        return colors.count == 1 && paintColors.contains(colors[0]) ? colors[0] : ""
    }

    /// The colours drinks come in, from pale to dark, then the bright ones.
    private static let paintColors = ["#F1EED2", "#E6E8BC", "#F1D88A", "#E3B85C", "#C27A2E", "#7A3E1A", "#3A2414", "#F3E9CC",
                                      "#F7A21B", "#F2602B", "#C2302B", "#8E1B2B", "#E06A84", "#B9A6D8", "#2A9AD4", "#3EAEA1", "#8DB83E"]

    static var paints: [ColorChoice] {
        let names = [L10n.tr("浅黄"), L10n.tr("浅绿"), L10n.tr("香槟"), L10n.tr("金黄"), L10n.tr("琥珀"), L10n.tr("棕"), L10n.tr("咖啡"),
                     L10n.tr("奶白"), L10n.tr("橙"), L10n.tr("橘红"), L10n.tr("红"), L10n.tr("酒红"), L10n.tr("粉"), L10n.tr("淡紫"),
                     L10n.tr("蓝"), L10n.tr("青绿"), L10n.tr("绿")]
        return zip(paintColors, names).map { ColorChoice(id: $0, name: $1, swatch: [$0], colors: [$0]) }
    }
}

/// How the drink sits in the glass: three degrees of clarity, then bubbles and a head of foam.
enum Texture: CaseIterable {
    case clear, hazy, creamy, bubbles, foam

    /// Opacity for each clarity; a look is shown as the nearest one.
    private static let clarity: [(texture: Texture, opacity: Double)] = [(.clear, 0.4), (.hazy, 0.7), (.creamy, 0.95)]

    var name: String {
        switch self {
        case .clear: L10n.tr("清透")
        case .hazy: L10n.tr("微浊")
        case .creamy: L10n.tr("浓郁")
        case .bubbles: L10n.tr("气泡")
        case .foam: L10n.tr("泡沫")
        }
    }

    func isOn(_ look: DrinkLook) -> Bool {
        switch self {
        case .bubbles: look.bubbles
        case .foam: look.foam
        default: Self.clarity.min { abs($0.opacity - look.opacity) < abs($1.opacity - look.opacity) }?.texture == self
        }
    }

    /// Picks this texture over the drink as it shows: a clarity, or bubbles and foam turned the other way.
    func pick(in choice: inout LookChoice, showing look: DrinkLook) {
        switch self {
        case .bubbles: choice.bubbles = !look.bubbles
        case .foam: choice.foam = !look.foam
        default: choice.opacity = Self.clarity.first { $0.texture == self }?.opacity
        }
    }
}
