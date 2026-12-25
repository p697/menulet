import Catalog
import Ink
import SwiftUI

/// Precise overrides for saved recipes and preparations beyond the live counter.
struct RecipeFinish: View {
    @Binding var draft: RecipeDraft
    let catalog: Catalog
    @Environment(\.inkTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 18) {
                choice(L10n.tr("杯子"), draft.glass.name) {
                    ForEach(Glassware.allCases, id: \.self) { glass in
                        Button(glass.name) { draft.glass = glass }
                    }
                }
                choice(L10n.tr("冰"), draft.ice.name) {
                    ForEach(Ice.allCases, id: \.self) { ice in
                        Button(ice.name) { draft.ice = ice }
                    }
                }
            }
            choice(L10n.tr("点缀"), draft.garnish.map(\.name).joined(separator: L10n.listSeparator)) {
                ForEach(Self.citrus + Self.others, id: \.self) { garnish in
                    Button { draft.toggle(garnish) } label: {
                        if draft.garnish.contains(garnish) { Label(garnish.name, systemImage: "checkmark") }
                        else { Text(garnish.name) }
                    }
                }
            }
            .accessibilityIdentifier("recipe.garnish")
            DisclosureGroup(L10n.tr("颜色")) {
                ScrollView(.horizontal) {
                    HStack(spacing: 0) {
                        ForEach(colorChoices) { item in
                            let selected = draft.look.colors.map { ColorChoice.id(for: $0, original: draft.original?.look.colors) } ?? ColorChoice.followID
                            Button { choose(item) } label: {
                                InkSwatch(item.swatch).frame(width: 26, height: 26)
                                    .frame(width: 44, height: 44)
                                    .overlay(alignment: .bottom) {
                                        if selected == item.id { Rectangle().fill(theme.accent).frame(height: 2) }
                                    }
                            }
                            .accessibilityLabel(item.name)
                            .accessibilityAddTraits(selected == item.id ? .isSelected : [])
                        }
                    }
                }
                textures(draft.displayLook(catalog: catalog))
            }
            .font(InkFont.item(16)).foregroundStyle(theme.ink)
            .disclosureGroupStyle(InkDisclosureStyle())
        }
        .padding(.horizontal, 22)
        .buttonStyle(.plain)
    }

    private func choice<Options: View>(_ title: String, _ value: String, @ViewBuilder options: () -> Options) -> some View {
        PaperMenu(title, content: options) {
            HStack(spacing: 6) {
                Text(title).foregroundStyle(theme.inkSoft)
                Spacer(minLength: 0)
                Text(value).multilineTextAlignment(.trailing)
                Image(systemName: "chevron.down").font(.caption2)
            }
            .font(InkFont.item(16)).foregroundStyle(theme.ink)
            .frame(maxWidth: .infinity, minHeight: 44)
            .overlay(alignment: .bottom) { Rectangle().fill(theme.inkFaint.opacity(0.45)).frame(height: 0.5) }
            .contentShape(Rectangle())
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
