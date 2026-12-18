import Catalog
import SwiftUI

/// Cabinet shelves and recipe margins use the same cutouts as the bar.
public struct BottleIllustration: View {
    let vessel: VesselShape
    private let motif: String

    public init(vessel: VesselShape, color: String, seed: UInt64, uncapped: Bool = false) {
        self.vessel = vessel
        motif = Self.printKey(vessel)
    }

    public init(_ ingredient: Ingredient) {
        vessel = ingredient.vessel
        motif = CoastArt.ingredient(ingredient.id, in: .shared) ?? Self.printKey(vessel)
    }

    private static func printKey(_ vessel: VesselShape) -> String {
        switch vessel {
        case .tallBottle: "i0"
        case .squareBottle: "i1"
        case .roundBottle: "i3"
        case .squatBottle: "i5"
        case .slimBottle: "i6"
        case .wineBottle: "tool-wine"
        case .dasher: "tool-aromatic"
        case .can, .smallBottle: "i8"
        case .carton: "i20"
        case .syrupBottle: "i9"
        case .fruit: "i12"
        case .leaf: "tool-mintLeaves"
        case .jar: "i29"
        case .egg: "tool-egg_white"
        }
    }

    public var body: some View {
        GeometryReader { box in
            Group {
                if CoastArt.available { FolioPlate(motif) }
                else { Image(systemName: "waterbottle").resizable().scaledToFit() }
            }
            .frame(width: box.size.width, height: box.size.height * (1 - Self.headroom(for: vessel)), alignment: .bottom)
            .frame(maxHeight: .infinity, alignment: .bottom)
        }
        .aspectRatio(0.6, contentMode: .fit)
        .accessibilityHidden(true)
    }
}
