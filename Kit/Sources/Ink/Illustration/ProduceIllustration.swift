import Catalog
import SwiftUI

/// Fresh things and small table pieces drawn on their own, in the same ink as the glasses: what a recipe card sets
/// round a drink, and the decorations on a printed menu. Each rests on the ground of a 100 × 100 drawing with a
/// little shadow, so a row of them lines up.
public struct ProduceIllustration: View {
    /// Raw values match the decoration names saved in menu designs.
    public enum Kind: String, CaseIterable, Sendable {
        case lime, lemon, orange, grapefruit, pineapple, cherry, strawberry, berries, olive, cucumber
        case mint, basil, rosemary, egg, sugar, salt, ice, coffee, cinnamon, flower, candle, vase
    }

    let kind: Kind
    public init(_ kind: Kind, seed: UInt64 = 1) { self.kind = kind }

    private var key: String? {
        switch kind {
        case .cherry: "i16"
        case .sugar: "tool-sugarCube"
        case .salt: "tool-salt"
        case .berries, .olive: "tool-" + kind.rawValue
        case .egg: "tool-egg_white"
        default: CoastArt.motif(kind.rawValue)
        }
    }

    private var caption: String {
        switch kind {
        case .strawberry: L10n.tr("草莓")
        case .basil: L10n.tr("罗勒")
        case .cucumber: L10n.tr("黄瓜")
        default: MenuStickerAsset(rawValue: kind.rawValue)?.name ?? ""
        }
    }

    public var body: some View {
        GeometryReader { box in
            let bounds = kind.drawn
            let scale = min(box.size.width, box.size.height) / 100
            Group {
                if let key { FolioPlate(key) }
                else {
                    Text(verbatim: caption)
                        .font(InkFont.hand(max(10, 20 * scale))).minimumScaleFactor(0.4).lineLimit(1)
                }
            }
            .frame(width: bounds.width * scale, height: bounds.height * scale)
            .clipped().position(x: bounds.midX * scale, y: bounds.midY * scale)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

extension ProduceIllustration.Kind {
    /// The fresh thing drawn for an ingredient: the fruit for its juice, beans for coffee. Nil for anything that comes
    /// in a bottle, a carton or a jar.
    public init?(ingredient: IngredientID) {
        guard let kind = Self.ingredients[ingredient.rawValue] else { return nil }
        self = kind
    }

    private static let ingredients: [String: Self] = [
        "lime": .lime, "lime_juice": .lime, "lemon": .lemon, "lemon_juice": .lemon, "orange": .orange, "orange_juice": .orange,
        "grapefruit": .grapefruit, "grapefruit_juice": .grapefruit, "pineapple": .pineapple, "pineapple_juice": .pineapple,
        "cocktail_cherry": .cherry, "strawberry": .strawberry, "blackberries": .berries, "olives": .olive, "cucumber": .cucumber,
        "mint": .mint, "basil": .basil, "rosemary": .rosemary, "egg": .egg, "egg_white": .egg,
        "sugar": .sugar, "vanilla_sugar": .sugar, "salt": .salt, "celery_salt": .salt, "black_salt": .salt,
        "coffee": .coffee, "espresso": .coffee, "instant_coffee": .coffee, "cinnamon": .cinnamon,
    ]

    /// Where the drawing and its shadow fall in the 100 × 100 frame, so pieces can be set close without touching.
    public var drawn: CGRect {
        let (minX, minY, maxX): (CGFloat, CGFloat, CGFloat) = switch self {
        case .lime: (16, 39, 87)
        case .lemon: (9, 39, 90)
        case .orange: (14, 35, 90)
        case .grapefruit: (12, 46, 92)
        case .pineapple: (20, 28, 84)
        case .cherry: (27, 16, 77)
        case .strawberry: (21, 51, 78)
        case .berries: (23, 44, 77)
        case .olive: (13, 45, 89)
        case .cucumber: (11, 62, 94)
        case .mint: (15, 29, 93)
        case .basil: (15, 27, 95)
        case .rosemary: (13, 43, 89)
        case .egg: (22, 43, 83)
        case .sugar: (18, 52, 82)
        case .salt: (19, 61, 90)
        case .ice: (18, 48, 82)
        case .coffee: (20, 67, 84)
        case .cinnamon: (13, 51, 89)
        case .flower: (11, 28, 90)
        case .candle: (26, 6, 74)
        case .vase: (30, 8, 70)
        }
        return CGRect(x: minX, y: minY, width: maxX - minX, height: 91 - minY)
    }
}
