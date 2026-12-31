import Catalog
import SwiftUI

/// Everything needed to draw a drink. Built from a `Recipe`, or by hand in previews.
public struct DrinkSpec: Sendable, Hashable {
    public var glass: Glassware
    public var look: DrinkLook
    public var ice: Ice
    public var garnish: [Garnish]
    public var seed: UInt64
    public init(glass: Glassware, look: DrinkLook, ice: Ice, garnish: [Garnish], seed: UInt64) {
        self.glass = glass
        self.look = look
        self.ice = ice
        self.garnish = garnish
        self.seed = seed
    }

    public init(_ recipe: Recipe) {
        self.init(glass: recipe.glass, look: recipe.look, ice: recipe.ice, garnish: recipe.garnish, seed: InkRandom.hash(recipe.id))
    }
}

extension EnvironmentValues {
    @Entry public var inkIllustrationOutline = false
}

/// A drink by its picture: the catalog print, or one put together for it. An edited snapshot must never borrow a catalog ID.
public struct DrinkIllustration: View {
    let plate: String?
    @Environment(\.inkIllustrationOutline) private var outline

    public init(_ spec: DrinkSpec) { plate = CoastArt.available ? OwnPlate.key(spec) : nil }
    public init(_ recipe: Recipe) { plate = FolioPlate.picture(recipe) }

    public var body: some View {
        Group {
            if let plate, !outline {
                FolioPlate(plate)
            } else {
                Image(systemName: "wineglass").resizable().scaledToFit().padding(8)
            }
        }
        .accessibilityHidden(true)
    }
}

extension DrinkIllustration {
    /// Width over height of the 100 × 140 design space every drink is drawn in.
    nonisolated public static let aspect: CGFloat = 100 / 140
    /// Only reclaim space over short, bare portraits. Tall decorations need the full frame.
    nonisolated public static func topHeadroom(for recipe: Recipe) -> CGFloat {
        if recipe.look.straw || recipe.garnish.contains(.umbrella) { return 0 }
        let inset: CGFloat
        switch recipe.glass {
        case .rocks, .teacup, .shot, .copperMug, .coupe, .martini, .margarita: inset = 18
        case .snifter, .julep, .nickAndNora: inset = 10
        default: inset = 0
        }
        let raised = !recipe.garnish.isEmpty || recipe.ice == .hot || recipe.ice == .crushed || recipe.look.foamRise > 0
        return raised ? min(inset, 3) : inset
    }

    /// Every glass stands on y ≈ 134: the floor's share of the drawing's height, for lining glasses up on a line.
    nonisolated public static let ground: CGFloat = 134 / 140
}
