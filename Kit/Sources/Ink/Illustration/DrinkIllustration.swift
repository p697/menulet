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

public struct DrinkProof: Sendable {
    private let render: @MainActor @Sendable (DrinkSpec) async -> Image?
    public init(_ render: @escaping @MainActor @Sendable (DrinkSpec) async -> Image?) { self.render = render }
    @MainActor func callAsFunction(_ spec: DrinkSpec) async -> Image? { await render(spec) }
}

extension EnvironmentValues {
    @Entry public var inkIllustrationOutline = false
    @Entry public var preparedDrinks: [DrinkSpec: Image] = [:]
    @Entry public var drinkProof: DrinkProof? = nil
}

/// A catalog print, or a still from the counter. While a still is pending
/// show the actual vessel. An edited snapshot must never borrow a catalog ID.
public struct DrinkIllustration: View {
    let spec: DrinkSpec
    let plate: String?
    @Environment(\.preparedDrinks) private var prepared
    @Environment(\.drinkProof) private var render
    @Environment(\.inkIllustrationOutline) private var outline
    @State private var proof: (DrinkSpec, Image)?

    public init(_ spec: DrinkSpec) { self.spec = spec; plate = nil }
    public init(_ recipe: Recipe) {
        spec = DrinkSpec(recipe)
        plate = FolioPlate.original(for: recipe)
    }

    public var body: some View {
        Group {
            if let plate {
                FolioPlate(plate)
            } else if !CoastArt.available || outline {
                Image(systemName: "wineglass").resizable().scaledToFit().padding(8)
            } else if let image = prepared[spec] {
                image.resizable().scaledToFit()
            } else if let proof, proof.0 == spec {
                proof.1.resizable().scaledToFit()
            } else {
                BarToolIllustration(.glass(spec.glass))
            }
        }
        .task(id: spec) {
            guard plate == nil, prepared[spec] == nil, let render, !outline, let image = await render(spec), !Task.isCancelled else { return }
            proof = (spec, image)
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
