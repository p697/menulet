import Catalog
import Engine
import Ink
import SwiftUI

/// A pan and the glass can live in different coordinate spaces. Read both
/// anchors in one pass, after rotation and the current ingredient page settle.
struct PanAnchors: PreferenceKey {
    static var defaultValue: [String: Anchor<CGRect>] { [:] }
    static func reduce(value: inout [String: Anchor<CGRect>], nextValue: () -> [String: Anchor<CGRect>]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

extension CoastSession {
    /// A finder, a tutorial or a page change can leave no visible pan.
    /// The existing bottle or pipette then owns the entire pour.
    var ribbonIngredient: IngredientID? {
        guard !reduced, let movie, !movie.usesPipette, movie.before.crown == nil,
              case .pour(let id, _) = movie.move, catalog[id] != nil,
              shelfPage(slots: traySize).visible.contains(.drink(id)) else { return nil }
        return id
    }
}

/// One continuous stroke from the wet pan all the way to the liquid. The
/// glass shader retains the splash, the refracted pigments and the ripples.
struct CoastRibbon: View {
    let game: CoastSession
    let anchors: [String: Anchor<CGRect>]

    var body: some View {
        if let movie = game.movie, let id = game.ribbonIngredient, let ink = game.catalog[id],
           let glass = anchors[".glass"], let source = anchors[id.rawValue] {
            GeometryReader { proxy in
                let pan = proxy[source]
                let stream = CoastStream(movie: movie, bounds: proxy[glass])
                let seed = RGB(hex: ink.color)
                let pigment = seed.mix(RGB(hex: "#193C33"), min(seed.r, seed.g, seed.b) > 0.72 ? 0.38 : 0.10)
                let dye = Gradient(colors: [pigment.color, seed.color, pigment.color])
                TimelineView(.animation(minimumInterval: 1 / 45)) { _ in
                    let elapsed = max(0, CoastSession.now - movie.start)
                    Canvas { context, size in
                        stream.draw(in: &context, size: size, pan: pan, elapsed: elapsed, dye: dye)
                    }
                }
            }
        }
    }
}

struct CoastStream {
    let movie: CoastMotion
    let bounds: CGRect

    /// Project the centre of the moving liquid with the same tripod and
    /// displacement model as Atelier. Ice lifts the surface of a short pour.
    func landing(at elapsed: Double) -> CGPoint {
        let cup = movie.before
        let vessel = AtelierVessel(cup.glass)
        var state = AtelierUniforms(vessel: vessel)
        state.interactive = true
        state.ice = cup.ice
        state.volume = Float(min(1, (cup.volume + movie.amount(at: elapsed)) / cup.capacity))
        state.fill = vessel == .coupe ? 0.89 : 0.94
        let v = state.volume
        let fraction: Float = switch vessel {
        case .wine: 0.92 * pow(v, 0.78)
        case .martini: 0.934 * pow(v, 0.368)
        case .coupe: state.fill * pow(v, 0.58) + 0.047 * v
        case .nickAndNora: state.fill * pow(v, 0.71)
        case .margarita: 0.925 * pow(v, 0.41)
        default: state.fill * v
        }
        let level = cup.hasIce ? AtelierIce.occupied(state, filled: fraction, entry: 1) : fraction
        let rig = vessel.rig
        let height = vessel == .flute ? state.fluteSurface : rig.bottom + (rig.rim - rig.bottom) * level
        let camera = vessel.camera()
        let slope = CGFloat(camera.z)
        let dy = CGFloat(height - camera.y)
        let z: CGFloat = vessel == .highball || vessel == .collins ? -0.107 : 0.04
        let distance = 14 * (1 + slope * slope) - slope * dy - z
        let scale = min(bounds.width, bounds.height * 0.75) * 14 / CGFloat(camera.x)
        let aim = CGFloat(movie.x) * vessel.rim(in: bounds).width * 0.235
        return CGPoint(x: bounds.midX + aim, y: bounds.midY - scale * (dy - slope * z) / distance)
    }

    func draw(in context: inout GraphicsContext, size: CGSize, pan: CGRect, elapsed: Double, dye: Gradient) {
        // Let the colour fall silent in place. Pulling the start of a
        // trimmed path upwards would leave the brush floating in mid-air.
        let tail = max(0, elapsed - movie.duration + CoastFlow.withdrawal)
        let strength = 1 - CoastMotion.ease(tail / 0.18)
        guard strength > 0 else { return }
        let progress = CGFloat(CoastMotion.ease(elapsed / CoastFlow.approach))
        let start = CGPoint(x: pan.midX, y: pan.midY)
        let rim = AtelierVessel(movie.before.glass).rim(in: bounds)
        let target = landing(at: elapsed)
        let swing = CGFloat(sin(elapsed * 4.6)) * 3.6
        let sign: CGFloat = start.x < rim.midX ? -1 : 1
        let apex = CGPoint(x: target.x + sign * 43, y: max(9, rim.minY - min(94, rim.width * 0.36) + swing))
        let head = CGPoint(x: target.x + swing * 0.28, y: rim.midY)
        let edge: CGFloat = sign < 0 ? 10 : min(size.width - 10, rim.maxX + max(79, rim.width * 0.38))
        let turn = CGPoint(x: edge, y: max(apex.y + 40, (start.y + apex.y) * 0.5))
        let reach = min(130, max(30, (start.y - turn.y) * 0.55))
        let curve = [(start, CGPoint(x: start.x + swing, y: start.y - 65), CGPoint(x: edge, y: turn.y + reach), turn),
                     (turn, CGPoint(x: edge, y: apex.y + 38), CGPoint(x: apex.x + sign * 65, y: apex.y), apex),
                     (apex, CGPoint(x: head.x, y: apex.y), CGPoint(x: head.x, y: rim.minY), head),
                     (head, CGPoint(x: head.x, y: (head.y * 2 + target.y) / 3), CGPoint(x: head.x, y: (head.y + target.y * 2) / 3), target)]
        let steps = 26, reached = max(1, Int(progress * CGFloat(steps * curve.count)))
        var line: [CGPoint] = []
        for (a, b, c, d) in curve {
            for i in 0..<steps where line.count <= reached {
                let t = CGFloat(i) / CGFloat(steps), u = 1 - t
                line.append(CGPoint(x: u*u*u*a.x + 3*u*u*t*b.x + 3*u*t*t*c.x + t*t*t*d.x, y: u*u*u*a.y + 3*u*u*t*b.y + 3*u*t*t*c.y + t*t*t*d.y))
            }
        }
        guard line.count > 3 else { return }
        // A loaded brush: broad where it leaves the pan, drawn thin over the top, heavier again where it gathers to fall.
        let total = CGFloat(steps * curve.count), clock = CGFloat(elapsed), seed = CGFloat(abs(movie.id.hashValue % 97))
        func body(_ i: Int) -> CGFloat {
            let t = CGFloat(i) / total
            let pan = exp(-t * 13) * 9, gather = exp(-pow((t - 0.47) / 0.10, 2)) * 2.4, fall = max(0, t - 0.55) * 1.6
            let bead = max(0, sin(t * 34 - clock * 9 + seed)) * 1.5
            return (2.6 + pan + gather - fall + bead) * CGFloat(0.35 + 0.65 * strength)
        }
        func rough(_ i: Int, _ side: CGFloat) -> CGFloat {
            let t = CGFloat(i)
            return sin(t * 0.83 + side * 2 + seed) * 0.5 + sin(t * 2.17 - side * 5 + seed * 1.7) * 0.34
        }
        func wash(_ spread: CGFloat, _ slip: CGFloat) -> Path {
            var left: [CGPoint] = [], right: [CGPoint] = []
            for i in line.indices {
                let a = line[max(0, i - 1)], b = line[min(line.count - 1, i + 1)], length = max(0.01, hypot(b.x - a.x, b.y - a.y))
                let normal = CGPoint(x: -(b.y - a.y) / length, y: (b.x - a.x) / length)
                let tip = min(1, CGFloat(line.count - 1 - i) / 5 + (progress < 1 ? 0.15 : 0.7)), half = body(i) * spread * tip
                let l = half + rough(i, 1) * spread + slip, r = half + rough(i, -1) * spread - slip
                left.append(CGPoint(x: line[i].x + normal.x * l, y: line[i].y + normal.y * l))
                right.append(CGPoint(x: line[i].x - normal.x * r, y: line[i].y - normal.y * r))
            }
            var path = Path()
            path.addLines(left + right.reversed())
            path.closeSubpath()
            return path
        }
        let paint = GraphicsContext.Shading.linearGradient(dye, startPoint: start, endPoint: apex)
        context.blendMode = .multiply
        for (spread, slip, opacity) in [(CGFloat(1.9), CGFloat(0.9), 0.16), (1.25, -0.4, 0.34), (0.82, 0.3, 0.52), (0.34, -0.5, 0.30)] {
            context.opacity = opacity * strength
            context.fill(wash(spread, slip), with: paint)
        }
        // The pigment that settles along the drying edge.
        context.opacity = 0.34 * strength
        context.stroke(wash(1.25, -0.4), with: paint, style: StrokeStyle(lineWidth: 0.7, lineJoin: .round))
    }
}
