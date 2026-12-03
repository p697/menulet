import Catalog
import Engine
import SwiftUI
import Testing
@testable import Ink
@testable import Screens

struct MixingShakeTests {
    @Test(arguments: ["french_gimlet", "vesper", "daiquiri", "pisco_sour"])
    func wetShakesDriveIceIntoBothEndsAndKeepTheTinAttached(_ id: String) throws {
        let catalog = Catalog.shared, recipe = try #require(catalog.recipe(id))
        let board = try #require(MixingPlan(recipe: recipe,
            lines: Matcher(catalog: catalog).match(recipe, pantry: Pantry()).lines, catalog: catalog)).storyboard
        var wetShakes = 0
        for index in board.beats.indices where board.beats[index].action == .shake {
            let start = board.start(of: index), duration = board.beats[index].duration
            guard board.frame(at: start).mixingIce > 0 else { continue }
            wetShakes += 1
            var lowest = -Double.infinity, highest = Double.infinity, speeds: [Double] = []
            var previous: Double?
            for tick in 0...240 {
                let p = 0.28 + Double(tick) / 240 * 0.46
                let state = MixingMotion.sample(board, at: start + p * duration)
                let shaker = try #require(state.poses["shaker"]), lid = try #require(state.poses["lid"])
                let inverse = CGAffineTransform(translationX: shaker.x, y: shaker.y)
                    .rotated(by: shaker.rotation * .pi / 180).scaledBy(x: shaker.scale, y: shaker.scale).inverted()
                let ice = try #require(state.ice.first { $0.id == 0 })
                let y = Double(ice.pose.point().applying(inverse).y)
                lowest = max(lowest, y); highest = min(highest, y)
                if let previous { speeds.append((y - previous) / (duration * 0.46 / 240)) }
                previous = y
                #expect(hypot(lid.x - shaker.point(CGPoint(x: 0, y: -85)).x,
                              lid.y - shaker.point(CGPoint(x: 0, y: -85)).y) < 0.0001)
                #expect(abs(lid.rotation - shaker.rotation) < 0.000001 && abs(lid.scale - shaker.scale) < 0.000001)
            }
            #expect(highest < -125 && lowest > 20, "\(id): ice must cross the seam and strike both ends")
            #expect(speeds.max()! > 200 && speeds.min()! < -200)
            let reversals = zip(speeds, speeds.dropFirst()).filter { $0.0 * $0.1 < 0 }.count
            #expect(reversals >= 4, "\(id): repeated impacts, not one gentle sway")
        }
        #expect(wetShakes > 0)
    }

    @Test func liquidRespondsToInertiaAndTheStrokeSettlesBeforeOpening() {
        var forces: [Double] = [], travel: [Double] = []
        for p in stride(from: 0.28, through: 0.74, by: 0.002) {
            let shake = MixingShake(phase: p)
            forces.append(shake.inertialForce)
            travel.append(shake.liquidTravel)
        }
        #expect(forces.min()! < -2000 && forces.max()! > 2000)
        #expect(travel.max()! > 0.7 && travel.min()! < -0.7,
                "Forceful shaking must drive the liquid toward both ends, not merely ripple its surface")
        for p in [-1.0, 0, 0.94, 1, 2] {
            let shake = MixingShake(phase: p), rest = CGPoint(x: -13, y: 29)
            #expect(shake.ice(index: 0, rest: rest, size: 23) == rest)
            #expect(shake.surfaceActivity == 0)
        }
    }

    @Test func liquidLagsTheSameInertialForceAsTheIceInsteadOfMovingAgainstIt() {
        var response = 0.0
        let lag = 0.16 / MixingStoryboard.shakeDuration
        for p in stride(from: 0.30, through: 0.68, by: 0.002) {
            let force = MixingShake(phase: p).inertialForce
            let travel = MixingShake(phase: p + lag).liquidTravel
            response += force * travel
        }
        #expect(response > 0, "A push toward the bottom should drive the delayed liquid response toward the lid")
    }

    @Test func iceContoursStayInsideTheCompleteChamberDuringImpacts() {
        let polygon = MixingVesselGeometry(vessel: .shaker).sealedPolygon
        let chamber = Path { path in
            path.addLines(polygon)
            path.closeSubpath()
        }
        let outline = InkGeometry.polylines(of: Path(roundedRect:
            CGRect(x: -11.5, y: -11.5, width: 23, height: 23), cornerRadius: 3.45), spacing: 1)
            .flatMap(\.points)
        for p in stride(from: 0.27, through: 0.82, by: 0.002) {
            for index in 0..<5 {
                let center = MixingShake(phase: p).ice(index: index,
                    rest: CGPoint(x: Double(index % 2) * 26 - 13, y: 29 - Double(index / 2) * 25), size: 23)
                let transform = CGAffineTransform(translationX: center.x, y: center.y)
                    .rotated(by: Double(index * 21 - 8) * .pi / 180)
                #expect(outline.allSatisfy { chamber.contains($0.applying(transform)) },
                    "Ice \(index) crosses the sealed chamber at \(p)")
            }
        }
    }

    @Test func liquidTravelsBetweenBothEndsWithContinuousMomentum() {
        let chamber = MixingVesselGeometry(vessel: .shaker).sealedPolygon
        for fraction in [0.15, 0.25, 0.40] {
            var centers: [Double] = []
            for frame in 0...648 {
                let shake = MixingShake(phase: Double(frame) / 648)
                let angle = 66 + 3 * shake.stroke
                let surface = MixingSloshSurface(polygon: chamber, angle: angle,
                    fraction: fraction, travel: shake.liquidTravel, speed: shake.liquidSpeed, activity: shake.surfaceActivity)
                let local = surface.fill
                let twiceArea = local.indices.reduce(0.0) { result, i in
                    let a = local[i], b = local[(i + 1) % local.count]
                    return result + a.x * b.y - b.x * a.y
                }
                let centroid = local.indices.reduce(0.0) { result, i in
                    let a = local[i], b = local[(i + 1) % local.count]
                    return result + (a.y + b.y) * (a.x * b.y - b.x * a.y)
                } / (3 * twiceArea)
                centers.append(centroid)
            }
            let moving = Array(centers[194...479])
            #expect(moving.min()! < -95 && moving.max()! > -20,
                    "The bulk must reach the tin and return to the glass heel")
            let steps = zip(centers, centers.dropFirst()).map { $1 - $0 }
            #expect(steps.map(abs).max()! < 12, "No teleporting between the two ends at 120 Hz")
            let acceleration = zip(steps, steps.dropFirst()).map { abs($1 - $0) }
            #expect(acceleration.max()! < 5, "Momentum must reverse continuously, not jump to a new pool")
            let activeSteps = Array(steps[194...478])
            #expect(zip(activeSteps, activeSteps.dropFirst()).filter { $0 * $1 < 0 }.count >= 6)
        }
    }

    @Test func curvedSurfacePreservesVolumeAndSettlesWithoutAPop() {
        let chamber = MixingVesselGeometry(vessel: .shaker).sealedPolygon
        let area = MixingLiquidSurface.area(chamber)
        for fraction in [0.15, 0.25, 0.40] {
            for frame in 0...324 {
                let shake = MixingShake(phase: Double(frame) / 324)
                let angle = 66 + 3 * shake.stroke
                let surface = MixingSloshSurface(polygon: chamber, angle: angle,
                    fraction: fraction, travel: shake.liquidTravel, speed: shake.liquidSpeed, activity: shake.surfaceActivity)
                #expect(abs(surface.filledArea / area - fraction) < 0.0001)
                if shake.surfaceActivity == 0 {
                    let calm = MixingLiquidSurface(polygon: chamber, angle: angle, fraction: fraction)
                    let normal = CGPoint(x: sin(angle * .pi / 180), y: cos(angle * .pi / 180))
                    let overlap = MixingLiquidSurface.clip(surface.fill, normal: normal, minimum: calm.level)
                    #expect(abs(MixingLiquidSurface.area(overlap) - surface.filledArea) / area < 0.001)
                }
            }
        }
    }

    @Test func sealingTheUpperChamberDoesNotSuddenlyChangeLiquidVolume() throws {
        let catalog = Catalog.shared, recipe = try #require(catalog.recipe("vesper"))
        let board = try #require(MixingPlan(recipe: recipe,
            lines: Matcher(catalog: catalog).match(recipe, pantry: Pantry()).lines, catalog: catalog)).storyboard
        let index = try #require(board.beats.firstIndex { $0.action == .shake })
        let state = MixingMotion.sample(board, at: board.start(of: index))
        let vessel = try #require(state.poses["shaker"])
        let geometry = MixingVesselGeometry(vessel: .shaker)
        let ratio = MixingLiquidSurface.area(geometry.polygon) / MixingLiquidSurface.area(geometry.sealedPolygon)
        for base in [0.15, 0.35, 0.60] {
            let open = MixingIceDisplacement.fraction(base: base, maximum: 0.11,
                polygon: geometry.polygon, vessel: vessel, ice: state.ice)
            let closed = MixingIceDisplacement.fraction(base: base * ratio, maximum: 0.11 * ratio,
                polygon: geometry.sealedPolygon, vessel: vessel, ice: state.ice,
                gravityAngle: 0, referenceAreaRatio: ratio)
            #expect(abs(open - closed / ratio) < 0.001)
        }
    }
}
