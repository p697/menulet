import Catalog
import Foundation

extension RecipeMatch {
    /// Whether what stands in for something here takes the drink's own colour away: Blue Curaçao is what makes a drink blue,
    /// and triple sec in its place does not. The two are of clearly different colours, the picture is closer to the one that is
    /// missing, and there is enough of it to be seen.
    func losesColour(in catalog: Catalog) -> Bool {
        let look = recipe.look.colors.map(Shade.init(hex:))
        return lines.contains { line in
            guard case .substitute(let stand, _) = line.status, let asked = catalog[line.item.ingredient], let used = catalog[stand],
                  // Fruit and herbs are drawn in their skin, which says nothing about their juice.
                  ![.fruit, .herb].contains(used.kind), (line.item.amount.millilitres ?? 0) >= 10 else { return false }
            let from = Shade(hex: asked.color), to = Shade(hex: used.color)
            func away(_ shade: Shade) -> Double { look.map { $0.distance(to: shade) }.min() ?? 0 }
            return from.distance(to: to) > 0.3 && away(from) < away(to)
        }
    }
}

/// A colour as the eye spaces them (OKLab).
private struct Shade {
    let light, a, b: Double

    init(hex: String) {
        let value = Int(hex.drop { $0 == "#" }, radix: 16) ?? 0
        func linear(_ shift: Int) -> Double {
            let c = Double((value >> shift) & 255) / 255
            return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        let red = linear(16), green = linear(8), blue = linear(0)
        let l = cbrt(0.4122214708 * red + 0.5363325363 * green + 0.0514459929 * blue)
        let m = cbrt(0.2119034982 * red + 0.6806995451 * green + 0.1073969566 * blue)
        let s = cbrt(0.0883024619 * red + 0.2817188376 * green + 0.6299787005 * blue)
        light = 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s
        a = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s
        b = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s
    }

    func distance(to other: Shade) -> Double { (pow(light - other.light, 2) + pow(a - other.a, 2) + pow(b - other.b, 2)).squareRoot() }
}
