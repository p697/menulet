import Catalog
import Engine
import Ink
import SwiftUI

/// The page's column: lazy on device, because the menu grows with the catalog; flat in static renders,
/// which can't lay out lazy stacks. Section headers pin, so the family picker stays in reach on a long menu.
struct MenuColumn<Content: View>: View {
    var pinsHeaders = true
    @ViewBuilder let content: Content
    @Environment(\.isStaticRender) private var isStatic

    var body: some View {
        if isStatic {
            VStack(alignment: .leading, spacing: 0) { content }
        } else {
            LazyVStack(alignment: .leading, spacing: 0, pinnedViews: pinsHeaders ? .sectionHeaders : []) { content }
        }
    }
}

/// Why a search result matched, when its printed line wouldn't otherwise show it.
enum SearchHint: Sendable, Equatable {
    /// Only optional ingredients matched (青柠 finds 金汤力 by its optional squeeze of lime): "（可加青柠汁）".
    case optional([String])
    /// Only the tagline matched: it is printed under the ingredients.
    case tagline
}

/// Drinks as printed lines, each opening its recipe.
struct MenuLines: View {
    /// Space between a section heading and its first line: enough for the tallest garnish to stay clear of the rule.
    static let headingGap: CGFloat = 8

    let drinks: [DrinkSummary]
    let catalog: Catalog
    var hints: [String: SearchHint] = [:]
    var selection: SearchScreen.Selection? = nil
    let open: (Recipe) -> Void
    @State private var sourcePrefix = "menu-row-" + UUID().uuidString
    @Environment(\.inkZoom) private var zoom
    @Environment(\.inkTheme) private var theme

    var body: some View {
        ForEach(drinks) { drink in
            let source = sourcePrefix + drink.id
            if let selection {
                let existing = selection.existing.contains(drink.id)
                let selected = existing || selection.selected.contains(drink.id)
                Button { open(drink.recipe) } label: {
                    HStack(spacing: 12) {
                        MenuLine(drink: drink, catalog: catalog, hint: hints[drink.id], showsAvailability: selection.showsAvailability,
                                 availabilityCaption: selection.showsAvailability ? status(drink) : nil)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        TickCircle(isOn: selected).opacity(existing ? 0.4 : 1)
                    }.contentShape(.rect)
                }
                .buttonStyle(.plain).disabled(existing)
                .accessibilityIdentifier("menu.pick.\(drink.id)")
                .accessibilityValue(existing ? L10n.tr("已添加") : selected ? L10n.tr("已选") : L10n.tr("未选"))
                .accessibilityAddTraits(selected ? .isSelected : [])
                HandRule(seed: InkRandom.hash(drink.id), color: theme.inkFaint)
                    .opacity(0.4).accessibilityHidden(true)
            } else {
                Button { zoom.from(source) { open(drink.recipe) } } label: {
                    MenuLine(drink: drink, catalog: catalog, hint: hints[drink.id])
                    .inkZoomSource(source)
                }
                .buttonStyle(.plain)
                // The page under a picker may list the same drink; its rows are named differently.
                .accessibilityIdentifier("menu.line.\(drink.id)")
            }
        }
    }

    private func status(_ drink: DrinkSummary) -> String {
        if drink.canMake { return drink.usesSubstitute ? L10n.tr("使用替代材料") : L10n.tr("原料齐了") }
        return L10n.tr("还缺：{0}", (drink.missing + drink.needsConfirmation).map(\.name).joined(separator: L10n.listSeparator))
    }
}

/// One printed line of the menu: the drink's little drawing in the margin, then its name, ticked when it can be made
/// tonight. A drink one bottle away has no tick: the missing ingredient is printed in vermilion, which already says so
/// and names what to buy.
struct MenuLine: View {
    let drink: DrinkSummary
    let catalog: Catalog
    var hint: SearchHint?
    var showsAvailability = true
    var availabilityCaption: String? = nil
    @Environment(\.inkTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize
    /// Grows a little with the text, then stops: past that the words need the room more than the picture.
    @ScaledMetric(relativeTo: .body) private var scaledGlass: CGFloat = 44

    /// Layout room the drawing gives back, as shares of its 100 × 140 design space.
    private enum Trim {
        /// The widest rim, a margarita's, spans x 9…91: that is where the line meets the page margin.
        static let side: CGFloat = 9 / 100
        /// Tall glasses, stemmed rims and garnishes rise above y = 28; that part may reach into the line's padding
        /// (the tallest garnish, a hurricane's umbrella, goes up to y ≈ -12, which headers leave room for).
        static let top: CGFloat = 28 / 140
    }

    var body: some View {
        let glass = min(scaledGlass, 52)
        HStack(alignment: .ground, spacing: 12) {
            // Decoration: at accessibility text sizes the name needs the room, so the drawing steps out.
            if !typeSize.isAccessibilitySize {
                FolioDrink(recipe: drink.recipe, wash: false)
                    .frame(width: glass, height: glass / DrinkIllustration.aspect)
                    .alignmentGuide(.ground) { d in d.height * DrinkIllustration.ground }
                    // The empty paper around the glass doesn't count: the widest glass meets the page margin, and a tall
                    // garnish reaches up into the line's padding instead of making every line taller.
                    .padding(.horizontal, -glass * Trim.side)
                    .padding(.top, -glass / DrinkIllustration.aspect * Trim.top)
            }
            VStack(alignment: .leading, spacing: 5) {
                MenuNameLine(name: drink.recipe.name, english: drink.recipe.nameEn, strength: drink.strength.compactLabel,
                             ticked: showsAvailability && availabilityCaption == nil && drink.canMake)
                Text(ingredientLine)
                    .font(InkFont.caption(13.5))
                    .foregroundStyle(theme.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
                    // The glass stands on this line, however the name above it wraps.
                    .alignmentGuide(.ground) { d in d[.firstTextBaseline] }
                if hint == .tagline {
                    Text(drink.recipe.tagline)
                        .font(InkFont.caption(13.5))
                        .foregroundStyle(theme.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let availabilityCaption {
                    Text(availabilityCaption)
                        .font(InkFont.caption(13.5))
                        .foregroundStyle(drink.canMake ? theme.inkSoft : theme.accent)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(.vertical, 10)
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var optionalHits: [String] {
        if case .optional(let names) = hint { names } else { [] }
    }

    /// Essentials as a menu lists them, base spirit first. Only a single missing item is flagged: it is the one worth buying.
    private var names: [(name: String, missing: Bool)] {
        let essentials = drink.recipe.essentials
        let base = essentials.filter { $0.ingredient == drink.recipe.base }
        let rest = essentials.filter { $0.ingredient != drink.recipe.base }
        let flagged = showsAvailability && drink.missing.count == 1 ? drink.missing[0].id : nil
        return (base + rest).map { item in
            (catalog[item.ingredient]?.name ?? item.ingredient.rawValue, item.ingredient == flagged)
        }
    }

    private var ingredientLine: AttributedString {
        var line = AttributedString()
        for (index, entry) in names.enumerated() {
            if index > 0 { line += AttributedString(L10n.listSeparator) }
            var name = AttributedString(Self.unbreakable(entry.name))
            if entry.missing { name.foregroundColor = theme.accent }
            line += name
        }
        if !optionalHits.isEmpty {
            line += AttributedString(" (" + L10n.tr("可加：{0}", optionalHits.map(Self.unbreakable).joined(separator: L10n.listSeparator)) + ")")
        }
        return line
    }

    /// Word joiners between characters, so a wrapped line breaks after a "、", never inside "安格斯特拉苦精".
    private static func unbreakable(_ name: String) -> String {
        name.map(String.init).joined(separator: "\u{2060}")
    }

    private var accessibilityText: String {
        let ingredients = names.map(\.name).joined(separator: L10n.listSeparator)
        let special = !drink.strength.isKnown || drink.strength.isTrace
        if !showsAvailability {
            let name = special ? drink.recipe.name + L10n.listSeparator + drink.strength.spokenLabel : drink.recipe.name
            return name + ". " + ingredients
        }
        let status: String
        if let availabilityCaption { status = availabilityCaption }
        else if !drink.needsConfirmation.isEmpty { status = L10n.tr("需确认材料品类") } else { status = switch drink.missing.count {
        case 0: L10n.tr("现在能调")
        case 1: L10n.tr("还差{0}", drink.missing[0].name)
        default: L10n.tr("还差 {0} 样", drink.missing.count)
        }
        }
        let extra = optionalHits.isEmpty ? "" : L10n.tr("，可加{0}", optionalHits.joined(separator: L10n.listSeparator))
        let tagline = hint == .tagline ? "。\(drink.recipe.tagline)" : ""
        if special {
            return [drink.recipe.name, status, drink.strength.spokenLabel,
                    L10n.tr("材料") + " " + ingredients + extra + tagline].joined(separator: L10n.listSeparator)
        }
        return L10n.tr("{0}，{1}，约 {2}% 酒精度。材料：{3}{4}{5}", drink.recipe.name, status, drink.strength.percent, ingredients, extra, tagline)
    }
}

