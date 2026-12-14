import Catalog
import Foundation

/// A complete, seekable picture of the glass. Time is elapsed seconds relative
/// to this drink. No state lives on the GPU, including when jumping backwards.
struct AtelierFrame: Equatable, Sendable {
    var glass: Glassware
    var ice: Ice = .none
    /// Normally ml / available capacity. A printed step already specifies
    /// an absolute line between the glass floor and the rim.
    var fill: Double = 0
    var usesIllustratedLevel = false
    var color: String = "#E3D09E"
    var lowerColor: String?
    var lowerFraction: Double = 0
    var fizz: Double = 0
    var foam: Double = 0
    var garnishes: [Garnish] = []
    var time: Double = 0
    var action: AtelierAction = .idle
    /// Seconds since serving, or nil while mixing. The watercolour dries by 2.5 s.
    var bloom: Double?
    /// Fresh leaves are an ingredient at the base, independent of a finishing sprig.
    var mintLeaves: Double = 0
    /// Permanent bruising after the muddler has withdrawn (0...1).
    var mintPressure: Double = 0
    /// Physical count is separate from the staggered arrival progress.
    var mintCount: Int = 6
    /// Nil is an ordinary glass. Zero is a newly strained emulsion. One
    /// is a full measure of soda actually delivered to the shaken base.
    var crown: Double? = nil
    /// Independent insertion progress during service.
    var strawDepth: Double = 0

    /// Only the placements made by hand are stored. Missing keys retain
    /// their illustrated pose until another object needs that spot.
    var garnishSides: [String: Int]? = nil
    /// Relative to the centre of the lip, both axes in projected rim radii.
    var garnishOrigin: CGPoint? = nil
    var activeGarnish: Garnish? = nil
    /// Transitional tint confined to this pour. No fluid history is retained.
    var infusion: Infusion? = nil
    /// Pose of a closed, finger-guided shaker. The automatic shake uses
    /// its original stroke cycle and never sets this field.
    var handShake: HandShake? = nil
    /// A dry ingredient has no liquid volume of its own.
    var sweetener: AtelierSugar? = nil

    struct HandShake: Equatable, Sendable {
        let lift: Float
        let pivot: SIMD3<Float>
        let tilt: Float
        let roll: Float
        let speed: SIMD2<Float>

        init(point: SIMD2<Double>, speed: SIMD2<Double>, lift: Double, slide: Double) {
            let grip = Float.unit(lift)
            let x = Float(min(1, max(-1, point.x)))
            let y = Float(min(1, max(-1, point.y)))
            let dx = Float(min(1, max(-1, speed.x)))
            let dy = Float(min(1, max(-1, speed.y)))
            self.lift = grip
            self.speed = .init(dx * grip, dy * grip)
            // The pivot is below the shoulder. As the hand moves right, turn
            // the longer, capped end in slightly to keep it inside the frame.
            tilt = (-0.89 + 0.151 * x + 0.067 * y - 0.081 * dx + 0.04 * dy) * grip
            roll = (0.24 * x - 0.14 * dx + 0.33 * dy) * grip
            pivot = .init(
                (-0.26 + 0.5 * x - 0.061 * dx) * grip + 0.19 * x * Float.unit(slide),
                1.4 + (0.705 - 0.398 * y + 0.084 * x - 0.044 * dy + 0.15 * (1 - grip)) * grip,
                (0.166 * dx - 0.102 * x + 0.081 * y) * grip)
        }
    }

    struct Infusion: Equatable, Sendable {
        var initial: String
        var age: Double
        var settling: Double
        var dose: Double
    }

    /// The ellipse on screen, expressed in the caller's coordinate system.
    /// A wide viewport extends the paper without stretching the glass.
    static func rim(for glass: Glassware, in bounds: CGRect) -> CGRect {
        AtelierVessel(glass).rim(in: bounds)
    }

    /// Let the existing fruit keep its place. A third decoration can nest
    /// behind the first two instead of pushing either across the glass.
    static func placementSide(
        for garnish: Garnish, preferred: Int, garnishes: [Garnish], sides: [String: Int]?
    ) -> Int {
        guard garnish.canPlaceByHand else { return 0 }
        var occupied = AtelierPlacement()
        for other in garnishes.prefix(12) where other.atelierBit != garnish.atelierBit {
            occupied.seat(other, preferred: sides?[other.rawValue] ?? 0)
        }
        return occupied.seat(garnish, preferred: preferred)
    }
}

/// A front seat at each side and a third place slightly further back.
/// The masks also identify which objects keep the original choreography.
struct AtelierPlacement: Equatable, Sendable {
    private(set) var left = 0
    private(set) var right = 0
    private(set) var rear = 0

    @discardableResult
    mutating func seat(_ item: Garnish, preferred: Int) -> Int {
        guard item.canPlaceByHand else { return 0 }
        let bit = item.atelierBit
        let behind = left != 0 && right != 0
        var direction = preferred
        if behind && preferred == 0 {
            // A sprig fans out across the back of the glass. A tapped
            // third fruit can use the open space on its other shoulder.
            let mint = Garnish.mint.atelierBit
            if left & mint != 0 { direction = 1 }
            if right & mint != 0 { direction = -1 }
        }
        let side = item.rimSide(preferred: direction, hasLeft: left != 0, hasRight: right != 0)
        if behind { rear |= bit }
        if side < 0 { left |= bit } else { right |= bit }
        return side
    }

    /// A third fruit should not move two already seated, tapped garnishes
    /// from their illustrated positions to the hand-guided ones.
    mutating func preserveAutomaticFront() {
        left &= rear
        right &= rear
    }
}

/// Both the storyboard and direct gestures leave the same physical residue.
/// A dry cube breaks into chips. Pressing and pouring dissolve them gradually,
/// while a whole cube in a flute keeps nucleating bubbles.
struct AtelierSugar: Equatable, Sendable {
    let teaspoons: Float
    var pressure: Float = 0
    var stained: Float = 0
    var damp: Float = 0
    private var dissolved: Float = 0

    init?(_ amount: Amount) {
        switch amount.unit {
        case .cube where amount.value == 1: teaspoons = 0
        case .tsp where amount.value == 1 || amount.value == 2: teaspoons = Float(amount.value)
        default: return nil
        }
    }

    var remaining: Float {
        let exposed = teaspoons > 0 ? 0.62 + 0.38 * pressure : 0.19 + 0.81 * pressure
        return max(0, 1 - dissolved * exposed)
    }

    mutating func hydrate(liquid: Float, bitters: Float) {
        damp = liquid.ease(0, teaspoons > 0 ? 12 : 2.4)
        stained = min(1, max(0, bitters / 1.6))
        dissolved = liquid.ease(4, teaspoons > 0 ? 21 + 14 * teaspoons : 33)
    }

    /// The three minima of the automatic muddler's motion. The cracks do
    /// not close between presses or when the tool is lifted.
    static func crush(at progress: Float) -> Float {
        0.50 * progress.ease(0.252, 0.298) + 0.31 * progress.ease(0.44, 0.486)
            + 0.19 * progress.ease(0.627, 0.673)
    }
}

/// At most three drops are visible together. xyz carry the ages of those
/// drops in flight times and w the fraction remaining in the pipette.
struct AtelierDose: Equatable, Sendable {
    var beads = SIMD4<Float>(-1, -1, -1, 1)
    var delivered: Float = 0

    mutating func release(_ index: Int, age: Float, share: Float) {
        if age > -0.3, age < 1.35 { beads[index % 3] = age }
        beads.w = max(0, beads.w - age.ease(-0.3, 0) * share)
        delivered += age.ease(1, 1 + 0.045 / 0.13) * share
    }
}

enum AtelierAction: Equatable, Sendable {
    case idle
    /// Use strength to lift/lower the bottle. Seconds includes the approach.
    /// x is a fraction of the safe opening (-1...1).
    case pour(
        id: String, color: String, strength: Double, x: Double,
        seconds: Double? = nil, releasing: Bool = false)
    case ice(progress: Double)
    case garnish(progress: Double)
    case dropMint(progress: Double)
    case dropSugar(progress: Double)
    case dose(AtelierDose, color: String, strength: Double)
    /// A short, automatic three-press cycle.
    case muddle(progress: Double)
    /// Direct control. Zero is above the frame, one is against the leaves.
    case pressMint(depth: Double)
    case stir(progress: Double)
    /// Unwrapped signed rotations. The spoon is wholly out of view at depth 0.
    case swirl(turns: Double, depth: Double = 1)
    case shake(progress: Double)
}

enum AtelierVessel: Int {
    case rocks, highball, coupe, margarita, wine, mixingGlass, shaker, collins, espresso, martini, nickAndNora, flute,
        shot

    init(_ glass: Glassware) {
        switch glass {
        case .rocks, .julep, .copperMug, .teacup: self = .rocks
        case .shot: self = .shot
        case .coupe: self = .coupe
        case .martini: self = .martini
        case .nickAndNora: self = .nickAndNora
        case .collins: self = .collins
        case .margarita: self = .margarita
        case .wine, .snifter, .hurricane: self = .wine
        case .flute: self = .flute
        default: self = .highball
        }
    }

    /// Dimensions are packed once per frame. The same rim and floor
    /// constrain optics, ice, pour timing and the contact point of the spoon.
    /// The last three columns are the spoon's depth, orbit radius and grip.
    var rig: (bottom: Float, rim: Float, outer: Float, depth: Float, radius: Float, grip: Float) {
        switch self {
        case .rocks: (0.22, 2.10, 1, 0.593, 0.902, 3.49)
        case .martini: (1.695, 2.825, 1.286, 2.104, 0.307, 3.02)
        case .nickAndNora: (1.484, 2.912, 0.882, 1.91, 0.505, 3.11)
        case .flute: (1.409, 3.56, 0.482, 1.882, 0.240, 3.27)
        case .shot: (0.276, 1.67, 0.583, 0.594, 0.421, 3.03)
        case .espresso: (0.16, 0.916, 0.615, 0.31, 0.314, 1)
        case .collins: (0.154, 3.08, 0.621, 0.531, 0.524, 4.21)
        case .highball: (0.154, 2.92, 0.706, 0.531, 0.610, 4.08)
        case .coupe: (1.61, 2.66, 1.24, 1.96, 0.662, 3.10)
        case .margarita: (1.24, 2.64, 1.27, 1.64, 0.315, 3.10)
        case .wine: (1.29, 3.28, 1.045, 2.05, 0.752, 3.16)
        case .mixingGlass: (0.16, 2.33, 0.79, 0.52, 0.693, 3.69)
        case .shaker: (0.13, 2.312, 0.72, 0.56, 0.58, 3.69)
        }
    }

    /// Field width, eye height and downward slope of the fixed camera.
    /// Passed unchanged to both Metal passes and used for hit testing.
    func camera() -> SIMD3<Float> {
        switch self {
        case .martini: .init(4.53, 2.495, 0.385)
        case .nickAndNora: .init(4.15, 2.414, 0.337)
        case .flute: .init(4.41, 2.527, 0.234)
        case .shot: .init(3.46, 1.93, 0.354)
        case .rocks: .init(3.67, 2.065, 0.333)
        case .coupe, .shaker: .init(4.54, 2.43, 0.394)
        case .wine: .init(4.37, 2.51, 0.279)
        default: .init(4.11, 2.365, 0.294)
        }
    }

    private var lipRadius: CGFloat {
        let radius = CGFloat(rig.outer)
        switch self {
        case .wine:
            let bevel = (CGFloat(rig.rim) - 2.464) / 1.23
            return radius * sqrt(1 - bevel * bevel)
        case .flute: return radius - 0.047
        case .nickAndNora: return radius - 0.071
        default: return radius
        }
    }

    /// Analytic extrema of the circular lip under perspective. Horizontal
    /// extrema are slightly nearer than the centre of the glass.
    func rim(in bounds: CGRect) -> CGRect {
        guard bounds.width > 0, bounds.height > 0, bounds.midX.isFinite, bounds.midY.isFinite,
            bounds.width.isFinite, bounds.height.isFinite
        else { return .zero }
        let tripod = camera()
        let v = CGFloat(tripod.z), scale = min(bounds.width, 0.75 * bounds.height) * 14 / CGFloat(tripod.x)
        let dy = CGFloat(rig.rim - tripod.y), radius = lipRadius
        let distance = 14 * (1 + v * v) - v * dy
        let rx = scale * radius * sqrt((1 + v * v) / (distance * distance - radius * radius))
        let top = bounds.midY - scale * (dy + v * radius) / (distance + radius)
        let bottom = bounds.midY - scale * (dy - v * radius) / (distance - radius)
        return CGRect(x: bounds.midX - rx, y: top, width: 2 * rx, height: bottom - top)
    }

    /// Inverse projection onto the vertical plane through the glass axis,
    /// for the first frame after the user lets go of a garnish.
    func handoff(_ point: CGPoint) -> SIMD2<Float>? {
        guard point.x.isFinite, point.y.isFinite else { return nil }
        let lip = rim(in: CGRect(x: -0.5, y: -1, width: 1, height: 2))
        let x = Float(lip.midX + 0.5 * lip.width * min(3, max(-3, point.x)))
        let y = Float(-lip.midY - 0.5 * lip.width * min(3, max(-3, point.y)))
        let tripod = camera()
        let v = tripod.z, k = tripod.x / (1 + v * y * tripod.x / 14)
        return SIMD2(x * k * sqrt(1 + v * v), tripod.y + y * k * (1 + v * v))
    }

    var acceptsMint: Bool { self == .rocks || self == .highball || self == .collins }

    var acceptsIce: Bool {
        self == .rocks || self == .highball || self == .collins || self == .wine || self == .mixingGlass
            || self == .shaker
    }
}

/// Distinct absorption and scattering models in Atelier.metal.
enum AtelierPigment: Int {
    case clear, rosso, cola, espresso, spritz, sunrise, fizz, bourbon, mint, citrus, mixture
}

enum AtelierCue: Int {
    case still, measure, bottle, strain, stir, ice, seal, shake, open, garnish, muddle
    case rim, dose, add, fitStrainer, returnToMixing, discardIce, chill, settle, straw, sprig, extractCoffee,
        restCoffee, sugarCube
}

extension Float {
    static func unit(_ value: Double) -> Float {
        guard value.isFinite else { return 0 }
        return Float(min(1, max(0, value)))
    }

    func ease(_ start: Float, _ end: Float) -> Float {
        let value = min(1, max(0, (self - start) / (end - start)))
        return value * value * (3 - 2 * value)
    }
}

extension Garnish {
    /// Independent finish fields let a yellow wedge, a green twist and a
    /// pink slice keep their own pigments when served in the same glass.
    var atelierFinish: Int {
        switch self {
        case .lemonTwist: 1
        case .limeTwist: 2
        case .grapefruitTwist: 3
        case .lemonWedge: 4
        case .grapefruitSlice: 8
        case .orangeWheel: 16
        case .sugarRim: 32
        default: 0
        }
    }

    /// Shared with the garnish bit field in Atelier.metal.
    var atelierBit: Int {
        switch self {
        case .orangeTwist, .lemonTwist, .limeTwist, .grapefruitTwist: 1
        case .limeWedge, .lemonWedge: 2
        case .coffeeBeans: 4
        case .mint: 8
        case .limeWheel: 16
        case .orangeWheel, .orangeSlice, .grapefruitSlice: 32
        case .cherry: 64
        case .saltRim, .sugarRim: 128
        case .lemonWheel: 256
        case .olive: 512
        case .onion: 1024
        case .berries: 2048
        case .candiedGinger: 4096
        case .pineapple: 8192
        default: 0
        }
    }
}

extension SIMD3 where Scalar == Float {
    init(atelierHex hex: String) {
        let value = hex.dropFirst(hex.hasPrefix("#") ? 1 : 0)
        guard value.utf8.count == 6, let rgb = UInt32(value, radix: 16) else {
            self = .init(0.83, 0.75, 0.51)
            return
        }
        self = .init(Float(rgb >> 16), Float((rgb >> 8) & 255), Float(rgb & 255))
        self /= 255
    }
}
