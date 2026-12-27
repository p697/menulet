import Catalog
import Engine
import Ink
import SwiftUI

extension Recipe {
    /// A private painting has its own spot even when its name is shared with a classic.
    public var swatchID: String { isPersonal ? id : cocktailID }
}

/// A snapshot for one edition of the card. Alternate recipes remain reachable when a different
/// version of the drink is the one the reader can make (or the one they saved).
public struct ColourPantry {
    let ready: [String: Recipe]
    let liked: [String: Recipe]
    let owned: Set<IngredientID>
    let next: BottleSuggestion?

    public init(ready: [DrinkSummary] = [], favorites: [Recipe] = [], pantry: Pantry = .init(), next: BottleSuggestion? = nil) {
        self.ready = Dictionary(ready.map { ($0.recipe.swatchID, $0.recipe) }, uniquingKeysWith: { a, _ in a })
        liked = Dictionary(favorites.map { ($0.swatchID, $0) }, uniquingKeysWith: { a, _ in a })
        owned = pantry.owned
        self.next = next
    }
}

enum ColourLight: String, CaseIterable {
    case all, ready, mine, liked, creations

    var title: String {
        switch self {
        case .all: L10n.tr("全部")
        case .ready: L10n.tr("家里能调")
        case .mine: L10n.tr("喝过")
        case .liked: L10n.tr("喜欢")
        case .creations: L10n.tr("我调的")
        }
    }
}

struct ColourBox: View {
    let ingredients: [Ingredient]
    let supply: ColourPantry
    let suggested: Ingredient?
    let tap: (Ingredient) -> Void
    let close: () -> Void
    @Environment(\.inkTheme) private var theme

    @State private var pointed: IngredientID?
    @Environment(\.accessibilityReduceMotion) private var reduced

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        ScrollViewReader { paper in
            VStack(spacing: 4) {
                InkScroll(.horizontal) {
                    if typeSize.isAccessibilitySize {
                        LazyHStack(spacing: 18) {
                            ForEach(ingredients) { ingredient in
                                let wet = supply.owned.contains(ingredient.id)
                                Button { pointed = nil; tap(ingredient) } label: {
                                    HStack(spacing: 8) {
                                        PaintPan(ingredient, wet: wet).frame(width: 52, height: 50)
                                        Text(verbatim: ingredient.name).font(InkFont.body(16))
                                        if wet { Image(systemName: "checkmark") }
                                    }
                                    .fixedSize().contentShape(.rect)
                                    .foregroundStyle(wet || pointed == ingredient.id ? theme.ink : theme.inkSoft)
                                }
                                .accessibilityLabel(ingredient.name)
                                .accessibilityAddTraits(wet ? .isSelected : [])
                                .accessibilityIdentifier("pan." + ingredient.id.rawValue)
                            }
                        }
                        .padding(.horizontal, 14)
                    } else {
                        LazyHGrid(rows: [GridItem(.fixed(68)), GridItem(.fixed(68))], spacing: 5) {
                            ForEach(ingredients) { ingredient in
                                let wet = supply.owned.contains(ingredient.id)
                                Button { pointed = nil; tap(ingredient) } label: {
                                    VStack(spacing: 1) {
                                        PaintPan(ingredient, wet: wet).frame(width: 50, height: 47)
                                        Text(verbatim: ingredient.panName).font(InkFont.body(12.5))
                                            .overlay(alignment: .bottom) {
                                                if pointed == ingredient.id {
                                                    PaintStroke(RGB(hex: ingredient.color), seed: 35).frame(height: 4).offset(y: 4)
                                                }
                                            }
                                            .foregroundStyle(wet ? theme.ink : theme.inkSoft)
                                            .lineLimit(1).minimumScaleFactor(0.8)
                                    }
                                    .frame(width: 61, height: 68).contentShape(.rect)
                                    .scaleEffect(pointed == ingredient.id && !reduced ? 1.07 : 1)
                                }
                                .accessibilityLabel(ingredient.name)
                                .accessibilityAddTraits(wet ? .isSelected : [])
                                .accessibilityIdentifier("pan." + ingredient.id.rawValue)
                            }
                        }
                        .padding(.horizontal, 14)
                    }
                }
                .frame(height: typeSize.isAccessibilitySize ? 84 : 144)
                HStack {
                    if let suggested, let next = supply.next, !next.unlocks.isEmpty, !supply.owned.contains(suggested.id), ingredients.contains(where: { $0.id == suggested.id }) {
                        Button {
                            withAnimation(reduced ? nil : .easeOut(duration: 0.28)) {
                                pointed = suggested.id
                                paper.scrollTo(suggested.id, anchor: .center)
                            }
                        } label: {
                            Text(L10n.tr("有了{0}，能多调 {1} 杯", suggested.name, next.unlocks.count))
                                .font(InkFont.body(16)).foregroundStyle(theme.inkSoft)
                                .multilineTextAlignment(.leading).lineLimit(2).minimumScaleFactor(0.72)
                                .frame(minHeight: 44).contentShape(.rect)
                        }
                        .accessibilityIdentifier("pan.next")
                    }
                    Spacer()
                    Button(action: close) {
                        Text(L10n.tr("好了")).font(InkFont.item(17)).frame(minWidth: 44, minHeight: 44)
                    }
                    .accessibilityIdentifier("pan.done")
                }
                .padding(.horizontal, 19)
            }
            .buttonStyle(.plain)
        }
    }
}
