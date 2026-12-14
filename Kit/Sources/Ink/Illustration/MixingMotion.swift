import Catalog
import CoreGraphics
import Foundation

/// The choreography is geometry, independent of the renderer. Every prop keeps its identity throughout the film.
/// Origins are physical contact points: bottle lip, jigger centre, glass foot, spoon bowl and shaker centre.
public enum MixingMotion {
    public struct Pose: Equatable, Sendable {
        public var x: Double
        public var y: Double
        public var rotation: Double
        public var scale: Double
        public var opacity: Double

        public init(_ x: Double, _ y: Double, rotation: Double = 0, scale: Double = 1, opacity: Double = 1) {
            self.x = x
            self.y = y
            self.rotation = rotation
            self.scale = scale
            self.opacity = opacity
        }

        public func point(_ local: CGPoint = .zero) -> CGPoint {
            let angle = rotation * .pi / 180
            return CGPoint(
                x: x + scale * (local.x * cos(angle) - local.y * sin(angle)),
                y: y + scale * (local.x * sin(angle) + local.y * cos(angle)))
        }
    }

    public struct Stream: Equatable, Sendable {
        public let source: String
        public let target: String
        public let from: CGPoint
        public let to: CGPoint
        public let ingredient: Int?
        public let strength: Double
        /// Seconds since the valve/lip starts flowing, and its full open interval.
        public let elapsed: Double
        public let duration: Double
        /// Liquid constrained to a spoon shaft rather than a free-falling jet.
        public let guided: Bool

        public init(source: String, target: String, from: CGPoint, to: CGPoint, ingredient: Int?,
                    strength: Double, elapsed: Double = 0.5, duration: Double = 1, guided: Bool = false) {
            self.source = source; self.target = target; self.from = from; self.to = to
            self.ingredient = ingredient; self.strength = strength
            self.elapsed = elapsed; self.duration = duration; self.guided = guided
        }
    }

    public struct Particle: Equatable, Sendable {
        public let id: Int
        public var pose: Pose
        public let size: Double
        public let landed: Bool
        public var target: String = "glass"
        public var ingredient: Int? = nil
        public var introducedAt: Int? = nil
    }

    public struct Snapshot: Equatable, Sendable {
        public var poses: [String: Pose]
        public let streams: [Stream]
        public let ice: [Particle]
        public let focus: Double
        public let shake: Double
        public let stir: Double
        public let press: Double
        public var solids: [Particle] = []
        public var drops: [Particle] = []
    }

    public static let jiggerOutlet = CGPoint(x: 11.2, y: -24.8)
    /// The middle of the jigger's open top, where a bottle's stream goes in.
    static let jiggerMouth = CGPoint(x: 0, y: -24.8)
    public static let scoopMouth = CGPoint(x: -38, y: 0)
    public static let scoopHandle = CGPoint(x: 74, y: 0)
    static let scoopClearsBucket = 0.32
    static let scoopReturnsToBucket = 0.88

    public static func iceRelease(_ index: Int, count: Int) -> Double {
        0.56 + Double(index) * (count > 5 ? 0.06 / Double(count - 1) : 0.035)
    }

    public static let shakerOutlet = CGPoint(x: -35, y: -85)
    /// How far a bottle turns from upright to pour; its neck is well below level.
    static let pourAngle = 116.0

    public static func bottleOutlet(_ vessel: VesselShape) -> CGPoint { BottleRenderer.parts(for: vessel).outlet }

    /// Lowest visible point of the open ellipse after rotation, not its centre.
    static func bottlePourOutlet(_ vessel: VesselShape, at pose: Pose) -> CGPoint {
        let parts = BottleRenderer.parts(for: vessel)
        guard let mouth = parts.openLip else { return pose.point() }
        let rx = mouth.width / 2, ry = mouth.height / 2
        let angle = pose.rotation * .pi / 180
        let a = rx * sin(angle), b = ry * cos(angle)
        let length = max(0.0001, hypot(a, b))
        return pose.point(CGPoint(x: mouth.midX - parts.outlet.x + rx * a / length,
                                  y: mouth.midY - parts.outlet.y + ry * b / length))
    }

    /// A cast shadow belongs to the counter, independently of the moving glass.
    static func groundShadow(for glass: Pose) -> Pose {
        let height = abs(MixingStage.standing - glass.y)
        let fade = 1 - MixingMotionCurve.progress(height, from: 0, to: 70)
        let turn = 1 - MixingMotionCurve.progress(abs(glass.rotation), from: 0, to: 55)
        return Pose(glass.x, MixingStage.standing, scale: glass.scale * (1 + height / 240),
                    opacity: glass.opacity * fade * turn)
    }

    public static func sample(_ storyboard: MixingStoryboard, at time: Double) -> Snapshot {
        Choreography(storyboard: storyboard, time: time.isFinite ? min(max(time, 0), storyboard.duration) : 0).sample()
    }
}

struct Choreography {
    typealias Pose = MixingMotion.Pose
    let storyboard: MixingStoryboard
    let time: Double
    let state: MixingStoryboard.Frame
    private var vessel: PreparationProgram.Vessel { storyboard.vessel(at: time) }
    init(storyboard: MixingStoryboard, time: Double) {
        self.storyboard = storyboard
        self.time = time
        self.state = storyboard.frame(at: time)
        self.geometry = GlassGeometry.make(storyboard.drink.glass).preparation
    }
    func ease(_ value: Double) -> Double { MixingStoryboard.ease(value) }
    func span(_ value: Double, _ from: Double, _ to: Double) -> Double {
        ease(MixingStoryboard.unit(value, from: from, to: to))
    }
    /// A CSS-style timing curve: a cubic Bézier from (0, 0) to (1, 1) pulled towards (x1, y1) and (x2, y2).
    static func timing(_ t: Double, _ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double) -> Double {
        func bezier(_ s: Double, _ a: Double, _ b: Double) -> Double {
            3 * (1 - s) * (1 - s) * s * a + 3 * (1 - s) * s * s * b + s * s * s
        }
        guard t > 0 else { return 0 }
        guard t < 1 else { return 1 }
        var low = 0.0, high = 1.0
        for _ in 0..<24 {
            let mid = (low + high) / 2
            if bezier(mid, x1, x2) < t { low = mid } else { high = mid }
        }
        return bezier((low + high) / 2, y1, y2)
    }
    static func bezier(_ a: CGPoint, _ b: CGPoint, _ c: CGPoint, _ d: CGPoint, _ t: Double) -> CGPoint {
        let s = 1 - t
        let w = (s * s * s, 3 * s * s * t, 3 * s * t * t, t * t * t)
        return CGPoint(x: w.0 * a.x + w.1 * b.x + w.2 * c.x + w.3 * d.x, y: w.0 * a.y + w.1 * b.y + w.2 * c.y + w.3 * d.y)
    }
    func blend(_ a: Pose, _ b: Pose, _ t: Double, arc: Double = 0) -> Pose {
        Pose(
            a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t - sin(t * .pi) * arc,
            rotation: a.rotation + (b.rotation - a.rotation) * t, scale: a.scale + (b.scale - a.scale) * t,
            opacity: a.opacity + (b.opacity - a.opacity) * t)
    }
    private func occurrence(_ action: MixingStoryboard.Action) -> Int? {
        let matches = storyboard.beats.indices.filter { storyboard.beats[$0].action == action }
        return matches.last(where: { storyboard.start(of: $0) <= time }) ?? matches.first
    }
    func phase(_ action: MixingStoryboard.Action) -> Double {
        guard let index = occurrence(action) else { return -1 }
        return (time - storyboard.start(of: index)) / storyboard.beats[index].duration
    }
    func target(_ action: MixingStoryboard.Action) -> PreparationProgram.Destination {
        occurrence(action).map { storyboard.target(for: storyboard.beats[$0]) } ?? .serving
    }
    private func rim(for target: PreparationProgram.Destination) -> CGPoint {
        switch target {
        case .mixing: shakerRest.point(CGPoint(x: 0, y: mixingMouthY))
        case .serving: restingGlass.point(CGPoint(x: geometry.rim.center.x - 50, y: geometry.rim.center.y - 134))
        case .sidecar: sidecarRest.point(CGPoint(x: 0, y: GlassGeometry.make(.shot).rim.center.y - 134))
        }
    }
    private var mixingMouthY: Double { MixingVesselGeometry(vessel: vessel).mouthY }
    var mixingOutlet: CGPoint { MixingVesselGeometry(vessel: vessel).outlet }
    func sealedPhase(_ action: MixingStoryboard.Action) -> Double {
        guard let seal = occurrence(.seal),
            let next = storyboard.beats.indices.first(where: { $0 > seal && storyboard.beats[$0].action == action })
        else { return -1 }
        return (time - storyboard.start(of: next)) / storyboard.beats[next].duration
    }
    let geometry: GlassGeometry
    private var glassScale: Double {
        storyboard.usesMixingVessel ? 0.98 : min(1.6, 120 / (134 - geometry.rim.center.y))
    }
    private var restingGlass: Pose {
        Pose(MixingStage.servingX(usesMixingVessel: storyboard.usesMixingVessel), MixingStage.standing, scale: glassScale)
    }
    private var workingRim: CGPoint { rim(for: storyboard.target(for: storyboard.beats[state.beat])) }
    private var sidecarRest: Pose { MixingStage.sidecar }
    private var jiggerRest: Pose {
        MixingStage.jigger(usesMixingVessel: storyboard.usesMixingVessel, initialVessel: storyboard.vessel(at: 0),
                           sidecar: storyboard.hasSidecar)
    }
    private var shakerRest: Pose { MixingStage.workingVessel }
    private var lidRest: Pose { MixingStage.tin }
    private var strainerRest: Pose { MixingStage.strainer }
    /// The spoon and the muddler hang from their hooks by their top ends.
    private var spoonRest: Pose {
        Pose(MixingStage.hooks.spoon, MixingStage.hookY + MixingToolPainter.spoonLength * 0.82, scale: 0.82)
    }
    private var muddlerRest: Pose {
        Pose(MixingStage.hooks.muddler, MixingStage.hookY + MixingToolPainter.muddlerLength * 0.72, scale: 0.72)
    }
    private var scoopRest: Pose { MixingStage.scoopRest }
    /// The jigger is lifted straight up from where it stands and filled there, clear of the shelf and the receiver.
    private var measuring: Pose { Pose(jiggerRest.x, MixingStage.counter - 100, scale: jiggerRest.scale) }
    /// Then it is carried over the receiver's mouth, its foot just clear of the rim, and turned about its lip.
    private func pouringLip(over rim: CGPoint, angle: Double) -> Pose {
        Pose(rim.x - 8, rim.y - MixingJigger.lipClearance(angle: angle, scale: jiggerRest.scale))
    }

    private var rackOffset: Double {
        guard storyboard.ingredients.count > 5 else { return 0 }
        let current = state
        let candidates = storyboard.beats.indices.filter {
            $0 <= current.beat && storyboard.beats[$0].action.ingredient != nil
        }
        let active = candidates.last.map { storyboard.beats[$0].action.ingredient! } ?? 0
        let prior = candidates.dropLast().last.map { storyboard.beats[$0].action.ingredient! } ?? 0
        func offset(_ index: Int) -> Double { Double(min(max(0, index - 2), storyboard.ingredients.count - 5)) }
        return candidates.last == current.beat
            ? offset(prior) + (offset(active) - offset(prior)) * span(current.progress, 0, 0.20) : offset(active)
    }
    func bottleHome(_ index: Int) -> Pose {
        let outlet = MixingMotion.bottleOutlet(storyboard.ingredients[index].vessel)
        let x =
            storyboard.ingredients.count > 5
            ? 60 * (Double(index) + 1 - rackOffset) : 360 * Double(index + 1) / Double(storyboard.ingredients.count + 1)
        let alpha = span(x, 0, 30) * (1 - span(x, 330, 360))
        return Pose(x, MixingStage.shelf - (98 - outlet.y) * MixingStage.shelfScale, scale: MixingStage.shelfScale,
                    opacity: alpha)
    }

    func scoop(_ p: Double, destination: PreparationProgram.Destination? = nil) -> Pose {
        let workingRim = destination.map { rim(for: $0) } ?? self.workingRim
        let dipped = MixingStage.scoopDipped
        let cleared = MixingStage.scoopCleared
        let raised = Pose(workingRim.x + 25, workingRim.y - 55, rotation: -8, scale: MixingStage.scoopScale)
        let tipped = Pose(raised.x, raised.y, rotation: -38, scale: raised.scale)
        if p < 0.20 {
            return blend(scoopRest, dipped, span(p, 0, 0.16), arc: -5)
        }
        if p < 0.74 {
            // One clock for the whole flight: the bucket-clearance point shapes the curve,
            // but is not a destination at which the scoop must brake to a standstill.
            let travel = MixingMotionCurve.progress(p, from: 0.20, to: 0.46)
            let point = Self.bezier(dipped.point(), cleared.point(),
                CGPoint(x: raised.x - 55, y: raised.y + 4), raised.point(), travel)
            let turn = MixingMotionCurve.progress(p, from: 0.43, to: 0.54)
            return Pose(point.x, point.y,
                rotation: dipped.rotation + (raised.rotation - dipped.rotation) * travel
                    + (tipped.rotation - raised.rotation) * turn,
                scale: raised.scale)
        }
        // Recover the wrist while travelling home, with no upright or clearance waypoint stop.
        let travel = MixingMotionCurve.progress(p, from: 0.74, to: 1)
        let point = Self.bezier(tipped.point(), CGPoint(x: tipped.x - 35, y: tipped.y - 15),
            cleared.point(), scoopRest.point(), travel)
        return Pose(point.x, point.y,
            rotation: tipped.rotation + (scoopRest.rotation - tipped.rotation) * travel,
            scale: scoopRest.scale)
    }

    func sample() -> MixingMotion.Snapshot {
        let state = state
        var poses: [String: Pose] = [:]
        var streams: [MixingMotion.Stream] = []
        let shown = state.presented
        let strainIndex =
            storyboard.beats.indices.filter { [.strain, .dump].contains(storyboard.beats[$0].action) }
            .last(where: { storyboard.start(of: $0) <= time })
            ?? storyboard.beats.firstIndex(where: { [.strain, .dump].contains($0.action) })
        let strain = strainIndex.map { (time - storyboard.start(of: $0)) / storyboard.beats[$0].duration } ?? -1
        // The glass keeps its place and size on the counter until it is presented.
        let positionedGlass = restingGlass
        let size = restingGlass.scale
        var glass = blend(positionedGlass, Pose(storyboard.hasSidecar ? 137 : 180, 379, scale: 1.50), shown)
        let rimPhase = phase(.rim)
        let rimLift = span(rimPhase, 0, 0.25) * (1 - span(rimPhase, 0.76, 1))
        let rimOffset = Pose(0, 0, rotation: 180, scale: size).point(
            CGPoint(x: geometry.rim.center.x - 50, y: geometry.rim.center.y - 134))
        // Turned over, the rim goes down into the dish set where the glass stood.
        let rimDish = MixingStage.rimDish(below: restingGlass)
        let rimmedGlass = Pose(rimDish.x - rimOffset.x, rimDish.y - 4 - rimOffset.y, rotation: 180, scale: size)
        glass = blend(glass, rimmedGlass, rimLift, arc: 28)
        let rinseIndex = storyboard.beats.firstIndex {
            if case .rinse = $0.action { return true }
            return $0.action == .prep(.discardMeltwater)
        }
        let rinsePhase = rinseIndex.map { (time - storyboard.start(of: $0)) / storyboard.beats[$0].duration } ?? -1
        let discardingWater = rinseIndex.map { storyboard.beats[$0].action == .prep(.discardMeltwater) } ?? false
        let rinseLift = span(rinsePhase, 0, 0.17) * (1 - span(rinsePhase, 0.88, 1))
        glass.y -= rinseLift * 38
        glass.rotation +=
            sin(span(rinsePhase, 0.35, 0.63) * .pi * 4) * 10 * span(rinsePhase, 0.33, 0.4)
            * (1 - span(rinsePhase, 0.60, 0.65))
        let rinsingLip = CGPoint(x: geometry.rim.center.x - 50 - geometry.rim.rx, y: geometry.rim.center.y - 134)
        let rinseOffset = Pose(0, 0, rotation: -100, scale: size).point(rinsingLip)
        let rinseBowl = MixingStage.rinseBowl(beside: restingGlass)
        glass = blend(
            glass, Pose(rinseBowl.x - rinseOffset.x, rinseBowl.y - 28 - rinseOffset.y, rotation: -100, scale: size),
            span(rinsePhase, 0.64, 0.74) * (1 - span(rinsePhase, 0.85, 0.96)), arc: 16)
        if discardingWater && rinsePhase > 0 && rinsePhase < 1 {
            let lift = MixingMotionCurve.progress(rinsePhase, from: 0, to: 0.20)
                * (1 - MixingMotionCurve.progress(rinsePhase, from: 0.88, to: 1))
            let turn = MixingMotionCurve.progress(rinsePhase, from: 0.16, to: 0.49)
                * (1 - MixingMotionCurve.progress(rinsePhase, from: 0.73, to: 0.95))
            let upright = Pose(restingGlass.x, restingGlass.y - 40 * lift, scale: size)
            let angle = -110 * turn
            let initialLip = upright.point(rinsingLip)
            let lip = CGPoint(x: initialLip.x + (rinseBowl.x - initialLip.x) * turn,
                              y: initialLip.y + (rinseBowl.y - 28 - initialLip.y) * turn)
            let offset = Pose(0, 0, rotation: angle, scale: size).point(rinsingLip)
            glass = Pose(lip.x - offset.x, lip.y - offset.y, rotation: angle, scale: size)
        }
        let swirlPhase = phase(.prep(.swirlGlass))
        let swirled =
            sin(span(swirlPhase, 0.12, 0.84) * .pi * 4) * span(swirlPhase, 0, 0.12) * (1 - span(swirlPhase, 0.84, 1))
        glass.rotation += swirled * 9
        glass.x += swirled * 5
        let returning = phase(.returnToMixing)
        let returnLift = span(returning, 0.12, 0.35) * (1 - span(returning, 0.84, 1))
        let cupLip = CGPoint(x: geometry.rim.center.x - 50 + geometry.rim.rx, y: geometry.rim.center.y - 134)
        let cupOffset = Pose(0, 0, rotation: 104, scale: size).point(cupLip)
        let mixRim = rim(for: .mixing)
        glass = blend(
            glass, Pose(mixRim.x - cupOffset.x, mixRim.y - 20 - cupOffset.y, rotation: 104, scale: size), returnLift,
            arc: 22)
        poses["glass"] = glass
        poses["glass.shadow"] = MixingMotion.groundShadow(for: glass)
        poses["sidecar"] = blend(
            sidecarRest, Pose(244, 379, scale: storyboard.drink.glass == .shot ? 1.50 : 1.15), shown)
        poses["rinseBowl"] = Pose(rinseBowl.x, rinseBowl.y,
                                  opacity: span(rinsePhase, discardingWater ? 0.04 : 0.55, discardingWater ? 0.16 : 0.65) * (1 - span(rinsePhase, 0.9, 1)))
        addStream(
            &streams, source: "glass", target: "rinseBowl", from: glass.point(rinsingLip),
            to: CGPoint(x: rinseBowl.x, y: rinseBowl.y - 5),
            ingredient: rinseIndex.flatMap { storyboard.beats[$0].action.ingredient }, p: rinsePhase,
            range: discardingWater ? MixingMeltwater.drain : MixingStoryboard.rinseDrain)
        let glassRim = glass.point(CGPoint(x: geometry.rim.center.x - 50, y: geometry.rim.center.y - 134))

        let pourTarget = positionedGlass.point(CGPoint(x: geometry.rim.center.x - 50, y: geometry.rim.center.y - 134))
        var shaker = shakerRest
        var tilt = 0.0
        if let strainIndex, strain >= 0, strain <= 1 {
            let beginning = Choreography(storyboard: storyboard, time: storyboard.start(of: strainIndex))
            let initial = beginning.state
            let millilitres = initial.liquids.reduce(0) { $0 + $1.mixing }
            let total = max(1, storyboard.frame(at: storyboard.duration).liquids.reduce(0) { $0 + $1.serving })
            let shape = MixingVesselGeometry(vessel: vessel)
            let initialIce = beginning.iceParticles(shaker: shakerRest, glass: restingGlass,
                tilt: 0, focus: 0, shown: 0).particles
            var base = millilitres / max(210, total / 0.64)
            if vessel == .shaker, storyboard.ingredients.contains(where: { $0.vessel == .egg && $0.isSolid }),
               storyboard.beats.prefix(strainIndex).contains(where: { $0.action == .shake }) { base += 0.10 }
            if vessel == .bowl, storyboard.beats.prefix(strainIndex).contains(where: { $0.action == .whisk }) { base += 0.28 }
            let fill = MixingIceDisplacement.fraction(base: base, maximum: initial.mixingIce * 0.11 * min(millilitres / 12, 1),
                polygon: shape.polygon, vessel: shakerRest, ice: initialIce)
            let spill = MixingLiquidSurface.spillAngle(polygon: shape.polygon, outlet: shape.outlet, fraction: fill)
            shaker = MixingVesselPour.pose(phase: strain, spill: spill, rest: shakerRest, outlet: mixingOutlet, target: pourTarget)
            tilt = min(1, abs(shaker.rotation) / MixingVesselPour.drainAngle)
        }
        let shakePhase = sealedPhase(.shake)
        let shake = MixingShake(phase: shakePhase)
        let shaking = shake.stroke
        // A deliberate lift, six axial strokes, a settling beat, then a controlled return.
        let hero = Pose(165 + 31 * shaking + 2 * shake.wristArc,
                        250 - 14 * shaking + 4.5 * shake.wristArc,
                        rotation: 66 + 3 * shaking)
        shaker = blend(shaker, hero, shake.lift)
        let rollPhase = phase(.roll)
        let rollFocus = span(rollPhase, 0, 0.1) * (1 - span(rollPhase, 0.91, 1))
        let focus = max(span(phase(.seal), 0.20, 0.85) * (1 - span(shakePhase, 0.86, 1)), rollFocus)
        // Rolled between two vessels of the same size, the second set down where the glass waits.
        let receiverRest = Pose(restingGlass.x, shakerRest.y)
        let firstOffset = Pose(0, 0, rotation: -104).point(mixingOutlet)
        let firstPour = Pose(receiverRest.x - firstOffset.x, 199 - firstOffset.y, rotation: -104)
        shaker = blend(shaker, firstPour, span(rollPhase, 0.03, 0.14) * (1 - span(rollPhase, 0.41, 0.50)), arc: 24)
        let receiverLip = CGPoint(x: -mixingOutlet.x, y: mixingMouthY)
        let secondOffset = Pose(0, 0, rotation: 104).point(receiverLip)
        let secondPour = Pose(shakerRest.x - secondOffset.x, 199 - secondOffset.y, rotation: 104)
        var receiver = blend(
            receiverRest, secondPour, span(rollPhase, 0.52, 0.64) * (1 - span(rollPhase, 0.91, 1)), arc: 24)
        receiver.opacity = rollFocus
        poses["receiver"] = receiver
        addStream(
            &streams, source: "shaker", target: "receiver", from: shaker.point(mixingOutlet),
            to: receiverRest.point(CGPoint(x: 0, y: mixingMouthY + 5)), ingredient: nil, p: rollPhase,
            range: 0.16...0.39)
        addStream(
            &streams, source: "receiver", target: "shaker", from: receiver.point(receiverLip),
            to: shakerRest.point(CGPoint(x: 0, y: mixingMouthY + 5)), ingredient: nil, p: rollPhase, range: 0.66...0.89)
        if let transfer = MixingVesselTransfer(storyboard: storyboard, time: time) {
            shaker = transfer.source
            poses["decant.receiver"] = transfer.receiver
            poses["fineStrainer"] = transfer.filter
            streams += transfer.streams
        }
        poses["shaker"] = shaker
        poses["appliance"] = shakerRest
        let blenderPhase = phase(.blend)
        let blenderMouth = shaker.point(CGPoint(x: 0, y: mixingMouthY))
        poses["blender.lid"] = blend(
            Pose(326, MixingStage.counter - 1),
            Pose(blenderMouth.x, blenderMouth.y, rotation: shaker.rotation, scale: shaker.scale),
            span(blenderPhase, 0, 0.19) * (1 - span(blenderPhase, 0.82, 1)), arc: 44)

        // The same lid travels to the neck, follows the shaker rigidly, then lands on its original spot.
        let closedLid = Pose(
            shaker.point(CGPoint(x: 0, y: -85)).x, shaker.point(CGPoint(x: 0, y: -85)).y,
            rotation: shaker.rotation, scale: shaker.scale)
        let sealed = span(phase(.seal), 0.08, 0.86)
        let opened = span(
            sealedPhase(.unseal), MixingStoryboard.unsealLift.lowerBound, MixingStoryboard.unsealLift.upperBound)
        let closing = blend(lidRest, closedLid, sealed, arc: 58)
        poses["lid"] = blend(closing, lidRest, opened, arc: 53)
        let strainerPoint = shaker.point(CGPoint(x: 0, y: mixingMouthY - 1))
        let strainerAtMouth = Pose(strainerPoint.x, strainerPoint.y, rotation: shaker.rotation, scale: shaker.scale)
        let currentSeal = occurrence(.seal)
        let groupEnd =
            currentSeal.flatMap { seal in
                storyboard.beats.indices.first { $0 > seal && storyboard.beats[$0].action == .seal }
            } ?? storyboard.beats.count
        let groupTransfer = currentSeal.flatMap { seal in
            storyboard.beats.indices.first { $0 > seal && $0 < groupEnd && storyboard.beats[$0].action == .strain }
        }
        let filterPhase = groupTransfer.map { (time - storyboard.start(of: $0)) / storyboard.beats[$0].duration } ?? -1
        let filterReturn = MixingMotionCurve.progress(storyboard.shaken ? filterPhase : strain,
            from: MixingVesselPour.strainerReturnStart, to: 1)
        let filterTravel = (storyboard.shaken
            ? (groupTransfer == nil ? 0 : span(sealedPhase(.unseal), 0.57, 0.91))
            : span(phase(.fitStrainer), 0.45, 0.90)) * (1 - filterReturn)
        poses["strainer"] = blend(strainerRest, strainerAtMouth, filterTravel, arc: 36)
        poses["jigger"] = jiggerRest

        for index in storyboard.ingredients.indices {
            poses["bottle.\(index)"] = bottleHome(index)
            poses["rack.\(index)"] = bottleHome(index)
        }
        for (beatIndex, beat) in storyboard.beats.enumerated() {
            let ingredient: Int
            let measured: Bool
            switch beat.action {
            case .pour(let i, _, let m):
                ingredient = i
                measured = m
            case .float(let i), .rinse(let i), .dose(let i, _):
                ingredient = i
                measured = false
            default: continue
            }
            let p = (time - storyboard.start(of: beatIndex)) / beat.duration
            guard p >= 0, p <= 1 else { continue }
            let destination = storyboard.target(for: beat)
            let workingRim = destination == .serving ? glassRim : rim(for: destination)
            let targetKey = destination == .mixing ? "shaker" : (destination == .sidecar ? "sidecar" : "glass")
            let jiggerMeasure = measuring
            let home = bottleHome(ingredient)
            let doseCount: Int? = {
                if case .dose(_, let count) = beat.action { return count }
                return nil
            }()
            let isRinse: Bool = {
                if case .rinse = beat.action { return true }
                return false
            }()
            // The bottle comes down on its own side of what it pours into and turns about its spout so that it is
            // pouring as the flow window opens. It is cut with a quick turn of the wrist as the window closes, and goes
            // back up while it is still righting itself.
            let receiver = measured ? jiggerMeasure.point(MixingMotion.jiggerMouth) : workingRim
            let side: Double = home.x >= receiver.x ? 1 : -1
            let flow: ClosedRange<Double> =
                measured ? MixingStoryboard.measuredFill
                : (isRinse ? MixingStoryboard.rinseFill : (doseCount != nil ? 0.22...0.76 : MixingStoryboard.directPour))
            let spout = doseCount != nil
                ? CGPoint(x: workingRim.x, y: workingRim.y - 46)
                : CGPoint(x: receiver.x + side * (measured ? 13 : 9), y: receiver.y - (measured ? 27 : 30))
            let turn = doseCount != nil ? 174 : MixingMotion.pourAngle
            let carry = span(p, 0, flow.lowerBound * 0.8)
            let tilted = Self.timing(MixingStoryboard.unit(p, from: flow.lowerBound * 0.35, to: flow.lowerBound), 0.42, 0, 0.3, 1)
            let cut = Self.timing(
                MixingStoryboard.unit(p, from: flow.upperBound, to: min(1, flow.upperBound + 0.14)), 0.12, 0.5, 0.2, 1)
            // Retraction and perspective settle together, with a shorter, smooth return.
            let back = MixingMotionCurve.progress(p, from: flow.upperBound, to: min(1, flow.upperBound + 0.20))
            let above = CGPoint(x: home.x, y: home.y - 24)
            let approach = CGPoint(x: spout.x + side * 40, y: spout.y - 34)
            var at = p < flow.upperBound
                ? Self.bezier(home.point(), above, approach, spout, carry)
                : Self.bezier(spout, approach, above, home.point(), back)
            let pouring = doseCount == nil ? 4 * span(p, flow.lowerBound, flow.upperBound) : 0
            let angle = (turn * tilted + pouring) * (1 - cut)
            if let count = doseCount {
                let pulse = (p - 0.24) * Double(count) / 0.48
                at.y += sin(pulse * .pi * 2) * 2.5 * span(p, 0.2, 0.26) * (1 - span(p, 0.72, 0.78))
            }
            let near = p < flow.upperBound ? carry : 1 - back
            let bottle = Pose(
                at.x, at.y, rotation: -side * angle, scale: home.scale + (MixingStage.heldScale - home.scale) * (p < flow.upperBound
                    ? MixingMotionCurve.progress(p, from: 0, to: flow.lowerBound * 0.8)
                    : 1 - back),
                opacity: home.opacity + (1 - home.opacity) * near)
            poses["bottle.\(ingredient)"] = bottle
            if measured {
                let before = MixingToolContinuity.connects(.jigger, in: storyboard, from: beatIndex - 1, to: beatIndex)
                    ? jiggerMeasure : jiggerRest
                let after = MixingToolContinuity.connects(.jigger, in: storyboard, from: beatIndex, to: beatIndex + 1)
                    ? jiggerMeasure : jiggerRest
                let waiting = blend(before, jiggerMeasure, MixingMotionCurve.progress(p, from: 0, to: 0.18))
                // Travel upright, start spilling, then roll the wrist fully over to drain.
                let shot: Double
                if case .pour(_, let portion, _) = beat.action {
                    shot = storyboard.ingredients[ingredient].millilitres * portion
                } else { shot = 0 }
                let amount = min(0.94, shot / MixingJigger.capacity(storyboard) * 0.94)
                let angle = MixingJigger.pourAngle(amount: amount, phase: p)
                let workingLip = pouringLip(over: workingRim, angle: angle)
                let waitingLip = waiting.point(MixingMotion.jiggerOutlet)
                // Translation and the wrist overlap instead of pausing at their shared waypoint.
                let approach = MixingMotionCurve.progress(p, from: MixingJigger.approach.lowerBound, to: MixingJigger.approach.upperBound)
                let lip = blend(Pose(waitingLip.x, waitingLip.y), workingLip, approach)
                let offset = Pose(0, 0, rotation: angle, scale: waiting.scale).point(MixingMotion.jiggerOutlet)
                var jigger = Pose(lip.x - offset.x, lip.y - offset.y, rotation: angle, scale: waiting.scale)
                if p >= MixingJigger.recoveryStart {
                    let u = MixingMotionCurve.progress(p, from: MixingJigger.recoveryStart, to: MixingJigger.recoveryEnd)
                    let drainLip = pouringLip(over: workingRim, angle: MixingJigger.drainAngle)
                    let drainOffset = Pose(0, 0, rotation: MixingJigger.drainAngle, scale: waiting.scale).point(MixingMotion.jiggerOutlet)
                    let start = CGPoint(x: drainLip.x - drainOffset.x, y: drainLip.y - drainOffset.y)
                    // One rounded wrist-centre path clears the receiving wall before descending.
                    // Position and orientation share one clock, with no independently gated axes.
                    let corner = CGPoint(x: after.x - 12, y: start.y - 8)
                    let centre = Self.bezier(start, corner, corner, after.point(), u)
                    jigger = Pose(centre.x, centre.y, rotation: angle,
                                  scale: waiting.scale + (after.scale - waiting.scale) * u)
                }
                poses["jigger"] = jigger
                addStream(
                    &streams, source: "bottle.\(ingredient)", target: "jigger", from: MixingMotion.bottlePourOutlet(storyboard.ingredients[ingredient].vessel, at: bottle),
                    to: jigger.point(MixingMotion.jiggerMouth), ingredient: ingredient, p: p,
                    range: MixingStoryboard.measuredFill)
                addStream(
                    &streams, source: "jigger", target: targetKey, from: jigger.point(MixingMotion.jiggerOutlet),
                    to: CGPoint(x: workingRim.x, y: workingRim.y + 6), ingredient: ingredient, p: p,
                    range: MixingStoryboard.measuredEmpty)
            } else if doseCount == nil {
                addStream(
                    &streams, source: "bottle.\(ingredient)", target: targetKey, from: MixingMotion.bottlePourOutlet(storyboard.ingredients[ingredient].vessel, at: bottle),
                    to: CGPoint(x: workingRim.x, y: workingRim.y + 5), ingredient: ingredient, p: p,
                    range: isRinse ? MixingStoryboard.rinseFill : MixingStoryboard.directPour)
            }
        }
        if storyboard.usesMixingVessel {
            addStream(
                &streams, source: "shaker", target: "glass", from: shaker.point(mixingOutlet),
                to: CGPoint(x: glassRim.x, y: glassRim.y + 5), ingredient: nil, p: strain,
                range: MixingStoryboard.strainPour)
        }

        addStream(
            &streams, source: "glass", target: "shaker", from: glass.point(cupLip),
            to: CGPoint(x: mixRim.x, y: mixRim.y + 5), ingredient: nil, p: returning, range: MixingStoryboard.strainPour
        )

        let stirPhase = phase(.stir)
        let muddlePhase = phase(.muddle)
        let turning = MixingStirring(phase: stirPhase).activity
        poses["spoon"] = workingTool(.spoon, rest: spoonRest, glass: glass, shaker: shaker)
        let pressing = span(muddlePhase, 0.18, 0.27) * (1 - span(muddlePhase, 0.74, 0.84))
        let press = (1 - cos(span(muddlePhase, 0.22, 0.79) * .pi * 6)) * 0.5 * pressing
        poses["muddler"] = workingTool(.muddler, rest: muddlerRest, glass: glass, shaker: shaker)

        var drops: [MixingMotion.Particle] = []
        for (index, beat) in storyboard.beats.enumerated() {
            guard case .dose(let ingredient, let count) = beat.action else { continue }
            let p = (time - storyboard.start(of: index)) / beat.duration
            let destination = storyboard.target(for: beat)
            let lip = destination == .serving ? glassRim : rim(for: destination)
            let source = CGPoint(x: lip.x, y: lip.y - 46)
            let servingTotal = max(1, storyboard.frame(at: storyboard.duration).liquids.reduce(0) { $0 + $1.serving })
            let surface =
                geometry.liquidBottom - (geometry.liquidBottom - geometry.liquidTop) * storyboard.drink.look.fill
                * min(1, state.liquids.reduce(0) { $0 + $1.serving } / servingTotal)
            let stirred = storyboard.beats.indices.contains {
                $0 > index && storyboard.start(of: $0) <= time
                    && [.stir, .shake, .blend, .whisk].contains(storyboard.beats[$0].action)
            }
            for drop in 0..<count {
                let release = 0.24 + Double(drop) * 0.48 / Double(count)
                let fall = MixingStoryboard.unit(p, from: release, to: release + 0.13)
                let end =
                    destination == .mixing
                    ? shaker.point(CGPoint(x: Double(drop % 3 - 1) * 3, y: 15))
                    : glass.point(CGPoint(x: Double(drop % 3 - 1) * 4, y: surface - 134))
                let onFoam = destination == .serving && storyboard.drink.look.foam && !stirred
                let visible = p < release ? 0 : (onFoam ? 1 : 1 - span(p, release + 0.13, release + 0.20))
                let location = Pose(
                    source.x + (end.x - source.x) * fall * fall, source.y + (end.y - source.y) * fall * fall,
                    scale: fall >= 1 ? glass.scale : 1, opacity: visible * (1 - focus))
                drops.append(
                    .init(
                        id: index * 20 + drop, pose: location, size: fall >= 1 ? 1.6 : 1.2, landed: fall >= 1,
                        target: destination == .mixing ? "shaker" : "glass", ingredient: ingredient))
            }
        }

        let alongSpoon = storyboard.beats[state.beat].technique == .alongSpoon
        let floating: Bool = {
            if case .float = storyboard.beats[state.beat].action { return true }
            return false
        }()
        if floating || alongSpoon {
            if let stream = streams.last, stream.target == "glass" {
                streams.removeLast()
                let spoon = poses["spoon"]!
                let bowl = spoon.point()
                let shaftY = (glassRim.y - 9 - spoon.y) / (cos(spoon.rotation * .pi / 180) * spoon.scale)
                let tip = alongSpoon ? spoon.point(CGPoint(x: 0, y: shaftY)) : bowl
                let contactDelay = alongSpoon ? 0.06 : 0.0
                streams.append(
                    .init(
                        source: stream.source, target: "spoon", from: stream.from, to: tip,
                        ingredient: stream.ingredient, strength: stream.strength, elapsed: stream.elapsed, duration: stream.duration))
                streams.append(
                    .init(
                        source: "spoon", target: "glass", from: tip,
                        to: alongSpoon ? bowl : CGPoint(x: tip.x - 3, y: tip.y + 5),
                        ingredient: stream.ingredient, strength: stream.strength * 0.7,
                        elapsed: max(0, stream.elapsed - contactDelay),
                        duration: max(0.01, stream.duration - contactDelay), guided: alongSpoon))
            }
        }
        if storyboard.beats[state.beat].technique == .doubleStrain {
            let filter = Pose(
                glassRim.x, glassRim.y - 18, scale: 0.82,
                opacity: span(state.progress, 0, 0.22) * (1 - span(state.progress, 0.85, 1)))
            poses["fineStrainer"] = filter
            if let index = streams.firstIndex(where: { $0.source == "shaker" && $0.target == "glass" }) {
                let stream = streams.remove(at: index)
                streams.append(
                    .init(
                        source: stream.source, target: "fineStrainer", from: stream.from, to: filter.point(),
                        ingredient: nil, strength: stream.strength, elapsed: stream.elapsed, duration: stream.duration))
                streams.append(
                    .init(
                        source: "fineStrainer", target: "glass", from: filter.point(CGPoint(x: 0, y: 15)),
                        to: CGPoint(x: glassRim.x, y: glassRim.y + 5), ingredient: nil, strength: stream.strength * 0.75, elapsed: stream.elapsed, duration: stream.duration
                    ))
            }
        }
        poses["whisk"] = workingTool(.whisk, rest: Pose(310, 354, rotation: 6, scale: 0.75),
                                     glass: glass, shaker: shaker)

        let iceFrame = iceParticles(
            shaker: shaker, glass: glass, tilt: tilt, focus: focus, shown: shown)
        let ice = iceFrame.particles
        poses["scoop"] = iceFrame.scoop
        poses["ice.bucket"] = MixingStage.bucket

        let solids = solidParticles(shaker: shaker, glass: glass, focus: focus)

        let servingVolume = max(1, storyboard.frame(at: storyboard.duration).liquids.reduce(0) { $0 + $1.serving })
        let surface =
            geometry.liquidBottom - (geometry.liquidBottom - geometry.liquidTop) * storyboard.drink.look.fill
            * min(1, state.liquids.reduce(0) { $0 + $1.serving } / servingVolume)
        for (i, garnish) in storyboard.drink.garnish.enumerated() {
            let contact = MixingGarnishGeometry.placement(garnish, index: i, garnishes: storyboard.drink.garnish, sides: storyboard.drink.look.garnishSides, geometry: geometry, surface: surface)
            let perch = glass.point(CGPoint(x: contact.x - 50, y: contact.y - 134))
            // Crust is picked up by the glass during rimming. It never flies
            // from the garnish dish, even if another garnish is added later.
            if garnish == .saltRim || garnish == .sugarRim {
                poses["garnish.\(i)"] = Pose(perch.x, perch.y, rotation: glass.rotation,
                                           scale: glass.scale, opacity: state.rimmed)
                continue
            }
            let home = MixingGarnishDish.home(garnish, index: i, garnishes: storyboard.drink.garnish, sides: storyboard.drink.look.garnishSides, geometry: geometry)
            let p = MixingGarnishGeometry.progress(phase(.garnish), index: i, count: storyboard.drink.garnish.count)
            let final = Pose(perch.x, perch.y, scale: glass.scale)
            if MixingGarnishGeometry.isTwist(garnish) {
                let expressed = glass.point(CGPoint(x: 0, y: geometry.rim.center.y - 159))
                let compression = sin(span(p, 0.4, 0.66) * .pi) * 12
                let held = Pose(expressed.x, expressed.y, rotation: compression, scale: glass.scale)
                let moved = blend(home, held, span(p, 0, 0.4), arc: 42)
                poses["garnish.\(i)"] = blend(moved, final, span(p, 0.68, 0.98), arc: 8)
                for drop in 0..<6 {
                    let q = MixingStoryboard.unit(p, from: 0.45 + Double(drop) * 0.012, to: 0.73 + Double(drop) * 0.012)
                    poses["oil.\(i).\(drop)"] = Pose(
                        expressed.x + Double(drop - 3) * 3 * q, expressed.y + 3 + 26 * q * q, scale: glass.scale,
                        opacity: sin(q * .pi) * (1 - focus))
                }
            } else {
                poses["garnish.\(i)"] = blend(home, final, ease(p), arc: 65)
            }
        }

        let strawPhase = phase(.prep(.straw))
        if strawPhase >= 0 {
            let base = glass.point(CGPoint(x: geometry.rim.rx * 0.4, y: geometry.liquidBottom - 143))
            poses["straw"] = blend(
                Pose(330, 160, rotation: 25, opacity: 0), Pose(base.x, base.y, rotation: 9, scale: glass.scale),
                span(strawPhase, 0, 0.7), arc: 22)
        }

        // While the shaker is worked the rest of the bar stays in place, quieter; nothing leaves the counter.
        for key in Array(poses.keys) {
            let heroProp = key == "shaker" || key == "lid" || key == "receiver"
            let fade = heroProp ? 1 : 1 - focus * MixingStage.backgroundFade
            poses[key]?.opacity *=
                fade * (["glass", "sidecar", "straw"].contains(key) || key.hasPrefix("garnish.") ? 1 : 1 - shown * 0.8)
        }
        if ![PreparationProgram.Vessel.shaker, .mixingGlass, .pitcher].contains(vessel) {
            poses["strainer"]?.opacity = 0
        }
        return .init(
            poses: poses, streams: streams, ice: ice, focus: focus,
            shake: shaking, stir: turning, press: press, solids: solids, drops: drops)
    }

    private func addStream(
        _ streams: inout [MixingMotion.Stream], source: String, target: String, from: CGPoint, to: CGPoint,
        ingredient: Int?, p: Double, range: ClosedRange<Double>
    ) {
        guard p > range.lowerBound, p < range.upperBound else { return }
        let u = (p - range.lowerBound) / (range.upperBound - range.lowerBound)
        let strength = 4 * u * (1 - u)
        streams.append(
            .init(source: source, target: target, from: from, to: to, ingredient: ingredient, strength: strength,
                  elapsed: (p - range.lowerBound) * storyboard.beats[state.beat].duration,
                  duration: (range.upperBound - range.lowerBound) * storyboard.beats[state.beat].duration))
    }
}
