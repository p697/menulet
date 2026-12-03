import Catalog
import Ink
import SwiftUI

/// A quick start for an empty cabinet: what a few well-known drinks need, circled in one tap.
public struct PickerPreset: Identifiable, Sendable {
    public var id: String { title }
    public let title: String
    /// Drinks the set makes, drawn on its card.
    public let showcase: [Recipe]
    public let items: [IngredientID]

    /// A first drink needs only two or three familiar ingredients, not a fully stocked home bar.
    /// East Asia keeps a corner-store recipe; other regions offer the widely available Moscow Mule.
    public static func defaults(catalog: Catalog, eastAsia: Bool = Market.isEastAsia) -> [PickerPreset] {
        sets(eastAsia: eastAsia).compactMap { showcase, items in
            let recipes = showcase.compactMap(catalog.recipe)
            guard let first = recipes.first else { return nil }
            return PickerPreset(title: first.name, showcase: recipes, items: items.filter { catalog[$0] != nil })
        }
    }

    /// Every set's drinks and ingredients, in either market, for checking against the catalog.
    static var curated: [(showcase: [String], items: [IngredientID])] {
        [true, false].flatMap { sets(eastAsia: $0) }
    }

    private static func sets(eastAsia: Bool) -> [([String], [IngredientID])] {
        let lime: IngredientID = eastAsia ? "lime_juice" : "lime"
        return [
            (["gin_tonic"], ["gin", "tonic_water"]),
            (["whisky_highball"], ["whiskey", "soda_water"]),
            (["cuba_libre"], ["white_rum", lime, "cola"]),
            eastAsia ? (["jasmine_breeze"], ["vodka", "vitamin_c_drink", "jasmine_tea"])
                : (["moscow_mule"], ["vodka", "ginger_beer", lime]),
        ]
    }
}

/// One quick-start set: its drinks, how many more it would make, and its name. Circled once all of it is.
struct PickerPresetCard: View {
    let preset: PickerPreset
    let ingredients: [Ingredient]
    /// Drinks it adds to what is circled now.
    let gain: Int
    let isCircled: Bool
    let add: () -> Void
    @Environment(\.inkTheme) private var theme

    var body: some View {
        Button(action: add) {
            VStack(spacing: 4) {
                MenuDrinkStack(preset.showcase)
                    .frame(width: 70, height: 66)
                    .frame(width: 76, height: 80)
                    .background {
                        HandCircle(progress: isCircled ? 1 : 0, color: theme.accent, seed: InkRandom.hash(preset.title))
                            .frame(width: 84, height: 84)
                            .animation(.easeOut(duration: 0.35), value: isCircled)
                    }
                Text(preset.title)
                    .font(InkFont.item(16))
                    .foregroundStyle(theme.ink)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Text(verbatim: ingredients.map(\.name).joined(separator: L10n.listSeparator))
                    .font(InkFont.caption(13))
                    .foregroundStyle(theme.inkSoft)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                // Under the drawing, so the lines stay level whatever the names wrap to; room kept when there is none.
                ZStack {
                    Text(verbatim: " ").font(InkFont.hand(20))
                    if gain > 0 {
                        CountText("多调 {0} 杯", count: gain, numberFont: InkFont.hand(20), numberColor: theme.accent)
                    } else if isCircled {
                        Text(L10n.tr("已圈上")).foregroundStyle(theme.inkSoft)
                    }
                }
                .font(InkFont.caption(13))
                .foregroundStyle(theme.inkSoft)
            }
            .frame(maxWidth: .infinity)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(preset.title + ": " + ingredients.map(\.name).joined(separator: L10n.listSeparator))
        .accessibilityValue(gain > 0 ? L10n.count("多调 {0} 杯", gain) : isCircled ? L10n.tr("已圈上") : "")
        .accessibilityHint(L10n.tr("圈上这一套"))
        .accessibilityAddTraits(isCircled ? .isSelected : [])
    }
}
