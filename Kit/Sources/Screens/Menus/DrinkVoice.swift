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

    /// How a page turns the colour of a drink into paint. The hue is the one in the glass, in every style and wherever the drink
    /// stands on the menu; only how light and how strong it gets is up to the page.
    struct Taste: Sendable {
        let light: ClosedRange<Double>, lift: Double, strength: ClosedRange<Double>, gain: Double
        let pale: (light: Double, strength: Double), dark: (light: Double, strength: Double)
    }

    func painted(_ taste: Taste) -> DrinkVoice {
        // Yellow is only yellow while it is light.
        if pale { return .init(taste.pale.light + 0.06 * max(0, 1 - Self.turn(hue, 100) / 45), taste.pale.strength, hue) }
        if dark { return .init(taste.dark.light, taste.dark.strength, hue) }
        return .init(min(taste.light.upperBound, max(taste.light.lowerBound, light + taste.lift)), min(taste.strength.upperBound, max(taste.strength.lowerBound, strength * taste.gain)), hue)
    }
}

extension PrintDrink {
    /// The clearest colour in the glass.
    var voice: DrinkVoice { colors.map { DrinkVoice($0) }.max { $0.strength < $1.strength } ?? DrinkVoice(0.9, 0.03, 80) }
}
