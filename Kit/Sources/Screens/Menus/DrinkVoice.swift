import Ink
import simd

/// A colour by how light it is, how strong, and its hue in degrees.
struct DrinkVoice: Sendable {
    var light: Double, strength: Double, hue: Double
    init(_ light: Double, _ strength: Double, _ hue: Double) { (self.light, self.strength, self.hue) = (light, strength, (hue + 720).truncatingRemainder(dividingBy: 360)) }
    init(lab c: SIMD3<Double>) { self.init(c.x, hypot(c.y, c.z), atan2(c.z, c.y) * 180 / .pi) }
    init(_ color: RGB) { self.init(lab: color.oklab) }

    var lab: SIMD3<Double> { [light, strength * cos(hue * .pi / 180), strength * sin(hue * .pi / 180)] }
    var rgb: RGB { RGB(lab: lab) }
    static func turn(_ a: Double, _ b: Double) -> Double { abs((a - b + 540).truncatingRemainder(dividingBy: 360) - 180) }

    /// Almost clear or milky, and almost black: a glass that has a hue but hardly any colour.
    var pale: Bool { light > 0.8 && strength < 0.075 }
    var dark: Bool { light < 0.42 && strength < 0.07 }

    /// The hue a drink is painted in, in every style and wherever it stands on the menu: the one in its glass. Of the greenish ones
    /// the clearest are a little cooler, or a martini would be the green of a margarita.
    var painted: Double { pale && (105..<150).contains(hue) ? hue + 14 * max(0, 1 - strength / 0.05) : hue }

    /// How a page turns the colour of a drink into paint. Only how light and how strong it gets is up to the page.
    struct Taste: Sendable {
        let light: ClosedRange<Double>, lift: Double, strength: ClosedRange<Double>, gain: Double
        let dark: (light: Double, strength: Double)
    }

    func painted(_ taste: Taste) -> DrinkVoice {
        // The clearer the drink, the thinner its paint. Yellow is only yellow while it is light.
        if pale { return .init(0.90 - strength * (hue < 107 ? 0.9 : 1.8), 0.06 + strength * 1.6, painted) }
        if dark { return .init(taste.dark.light, taste.dark.strength, hue) }
        return .init(min(taste.light.upperBound, max(taste.light.lowerBound, light + taste.lift)), min(taste.strength.upperBound, max(taste.strength.lowerBound, strength * taste.gain)), hue)
    }
}

extension PrintDrink {
    /// The clearest colour in the glass.
    /// The colour that says most about it, as it is.
    var tint: RGB { colors.max { DrinkVoice($0).strength < DrinkVoice($1).strength } ?? colors[0] }
    var voice: DrinkVoice { colors.map { DrinkVoice($0) }.max { $0.strength < $1.strength } ?? DrinkVoice(0.9, 0.03, 80) }
}
