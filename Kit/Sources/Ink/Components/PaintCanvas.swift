import Catalog
import SwiftUI
#if os(iOS)
import UIKit
#endif

/// Where the plate stands on a canvas. Two pages that work it out from the same numbers share one glass across a cut.
public struct PaintStand: Equatable, Sendable {
    /// The plate's middle and side, in the canvas's own points.
    public var center: CGPoint
    public var side: CGFloat
    /// Below this the canvas has given way to the page's paper.
    public var fade: CGFloat

    /// Stands the glass (its garnish included) as large as `area` allows, its foot at the bottom. `aside` is kept free along
    /// the right for a name set upright; a garnish that would reach it moves the glass over.
    public init(_ drink: PaintDrink?, in area: CGRect, fade: CGFloat, aside: CGFloat = 0) {
        let cut = drink?.cut
        let top = (cut?.top ?? 10) / 100, foot = (cut?.foot ?? 90) / 100, axis = (cut?.cx ?? 50) / 100
        // The coloured shadow falls below the foot and still belongs to the drawing.
        var side = min(area.height / (foot - top), area.width * 1.24)
        if aside > 0, let cut { side = min(side, (area.width - aside - 8) / (cut.right - cut.left) * 100) }
        self.side = side
        var x = area.midX + (0.5 - axis) * side
        if aside > 0, let cut {
            let over = x + (cut.right / 100 - 0.5) * side - (area.maxX - aside), spare = x + (cut.left / 100 - 0.5) * side - area.minX - 8
            x -= max(0, min(over, spare))
        }
        center = CGPoint(x: x, y: area.maxY - (foot - 0.5) * side)
        self.fade = fade
    }
}

/// The page a drink is painted on. Fills its frame; the plate stands where `stand` says.
public struct PaintCanvas: View {
    private let stage: PaintStage
    private let stand: PaintStand
    private let print: String?
    @Environment(\.inkTheme) private var theme
    @Environment(\.isStaticRender) private var isStatic
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    /// `print` names the finished plate, for a page laid out before its stage is set.
    public init(_ stage: PaintStage, stand: PaintStand, print: String? = nil) {
        self.stage = stage
        self.print = print
        self.stand = stand
    }

    /// The shader ships with the app; the gallery and the widget print the finished plate instead.
    public static let paints: Bool = {
        #if os(iOS)
        Bundle.main.url(forResource: "default", withExtension: "metallib") != nil
        #else
        false
        #endif
    }()

    public var body: some View {
        GeometryReader { geometry in
            if Self.paints, !isStatic {
                PaintFilm(stage: stage, size: geometry.size, center: stand.center, side: stand.side, fade: stand.fade)
                    .onAppear { stage.appear(still: reduceMotion) }
                    .onDisappear { stage.disappear() }
                    .onChange(of: reduceMotion) { _, still in stage.settle(still: still) }
                    .onChange(of: theme.isNight, initial: true) { _, night in
                        stage.light(night: night, hour: Calendar.current.component(.hour, from: .now))
                    }
                    .onChange(of: scenePhase) { _, phase in
                        guard phase == .active else { return }
                        stage.light(night: theme.isNight, hour: Calendar.current.component(.hour, from: .now))
                    }
                    // Another stage is another film: the clock runs for the stages on screen.
                    .id(ObjectIdentifier(stage))
                    // Without the slide, one drink fades into the next.
                    .id(reduceMotion ? stage.drink?.id : nil).transition(.opacity)
                    .animation(reduceMotion ? .easeInOut(duration: 0.2) : nil, value: reduceMotion ? stage.drink?.id : nil)
            } else if let id = stage.drink?.id ?? print {
                FolioPlate(id).frame(width: stand.side, height: stand.side).position(stand.center)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Redrawn with every frame of the stage, and while the glass moves to another stand.
private struct PaintFilm: View, Animatable {
    let stage: PaintStage
    let size: CGSize
    var center: CGPoint
    var side: CGFloat
    var fade: CGFloat
    @Environment(\.displayScale) private var scale

    nonisolated var animatableData: AnimatablePair<CGPoint.AnimatableData, AnimatablePair<CGFloat, CGFloat>> {
        get { .init(center.animatableData, .init(side, fade)) }
        set { center.animatableData = newValue.first; side = newValue.second.first; fade = newValue.second.second }
    }

    var body: some View {
        let _ = stage.frame
        if let drink = stage.drink, let sheet = stage.sheet, size.width > 0, side > 0 {
            Rectangle().fill(.white)
                .colorEffect(ShaderLibrary.default.paintDrink(.floatArray(uniforms(drink)), .image(Image(decorative: sheet, scale: 1))))
        }
    }

    private func uniforms(_ drink: PaintDrink) -> [Float] {
        let pose = stage.pose, poured = stage.poured, cut = drink.cut
        let level = drink.level(max(poured, 0.0001)), width = cut.halfWidth(at: level * 100) / 100
        let x = center.x - side / 2 + pose.x * size.width, y = center.y - side / 2
        let unit = max(size.width, size.height / 2.164), fresh = 1 - pose.dry
        let tint = RGB(r: 1, g: 1, b: 1).mix(drink.signature, min(1, poured * 1.2) * fresh)
        let mixed = drink.mixture(poured), light = pose.light
        let last = drink.paints.count - 1
        let share = drink.share(of: last, poured: poured), eased = min(1, share * 1.4)
        let spout = (cut.cx - (cut.profile.first?[1] ?? 20) * 0.35) / 100
        var a: [Double] = [size.width, size.height, x, y, side, unit, fade, pose.time]
        a += [level, width, cut.k, cut.cx / 100, cut.foot / 100 - 0.012, poured, Self.bloom(pose.gate), pose.tilt, pose.ring]
        a += [spout, pose.streamTop, pose.streamHead, pose.stream, drink.band?.row ?? 0, (drink.band?.side ?? 0) * eased * eased * (3 - 2 * eased)]
        a += [light.sun, light.reach, light.night, light.noon, scale]
        for color in [mixed, drink.band?.color ?? mixed, tint, pose.streamColor, light.sky] { a += [color.r, color.g, color.b] }
        var colors: [Double] = []
        for index in 0..<6 {
            guard index < drink.washes.count else { a += [0, 0, 0, 0]; colors += [1, 1, 1]; continue }
            let wash = drink.washes[index], paint = drink.paints[index]
            let grown = 1 - pow(1 - drink.share(of: index, poured: poured), 3)
            a += [wash.x, wash.y, wash.radius * grown * (0.80 + 0.20 * pose.gate) * fresh, wash.density]
            let dim = paint.isClear ? 0.80 : 1
            colors += [paint.color.r, paint.color.g, paint.color.b].map { $0 * dim * 0.9 + 0.1 }
        }
        // Order is written once here and once in Paint.metal.
        return (a + colors + [pose.flood, drink.drop.r, drink.drop.g, drink.drop.b]).map(Float.init)
    }

    /// The colour takes from the moment the last drop lands, fast at first and slower as it dries.
    private static func bloom(_ gate: Double) -> Double { gate <= 0 ? 0 : 0.12 + 0.88 * (1 - pow(1 - gate, 1.8)) }
}

#if os(iOS)
/// Hold to pour, swipe for the next glass, tap to touch it. Built on UIKit so a page underneath still scrolls: the hold
/// gives up as soon as the finger travels, the swipe only begins sideways, and pushing the sheet up is there only for a page
/// that has nothing to scroll.
public struct PaintTouch: UIGestureRecognizerRepresentable {
    public enum Kind { case hold, swipe, tap, lift }
    let kind: Kind
    let stage: PaintStage
    let turn: ((Double, Double) -> Void)?
    let lift: ((PaintLift) -> Void)?

    public init(_ kind: Kind, stage: PaintStage, turn: ((Double, Double) -> Void)? = nil, lift: ((PaintLift) -> Void)? = nil) {
        self.kind = kind
        self.stage = stage
        self.turn = turn
        self.lift = lift
    }

    public final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var kind = Kind.tap

        public func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer else { return true }
            let speed = pan.velocity(in: pan.view)
            return kind == .lift ? -speed.y > abs(speed.x) * 1.2 : abs(speed.x) > abs(speed.y) * 1.2
        }
    }

    public func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    public func makeUIGestureRecognizer(context: Context) -> UIGestureRecognizer {
        let recognizer: UIGestureRecognizer
        switch kind {
        case .hold:
            let press = UILongPressGestureRecognizer()
            press.minimumPressDuration = 0.17
            press.allowableMovement = 12
            recognizer = press
        case .tap:
            recognizer = UITapGestureRecognizer()
        case .swipe, .lift:
            let pan = UIPanGestureRecognizer()
            pan.maximumNumberOfTouches = 1
            recognizer = pan
        }
        context.coordinator.kind = kind
        recognizer.delegate = context.coordinator
        return recognizer
    }

    public func updateUIGestureRecognizer(_ recognizer: UIGestureRecognizer, context: Context) {
        let enabled = kind == .swipe ? turn != nil : kind != .lift || lift != nil
        if recognizer.isEnabled != enabled { recognizer.isEnabled = enabled }
    }

    public func handleUIGestureRecognizerAction(_ recognizer: UIGestureRecognizer, context: Context) {
        if kind == .lift, let pan = recognizer as? UIPanGestureRecognizer {
            let up = -pan.translation(in: pan.view).y, speed = -pan.velocity(in: pan.view).y
            switch pan.state {
            case .began, .changed: lift?(.moved(up))
            case .ended: lift?(.let(up, speed: speed))
            default: lift?(.let(0, speed: 0))
            }
        } else if let pan = recognizer as? UIPanGestureRecognizer {
            let width = max(pan.view?.bounds.width ?? 1, 1), offset = pan.translation(in: pan.view).x / width
            switch pan.state {
            case .began, .changed: stage.drag(offset)
            case .ended:
                stage.endDrag()
                let speed = pan.velocity(in: pan.view).x / width, thrown = offset + speed * 0.12
                if abs(thrown) > 0.2 { turn?(thrown < 0 ? 1 : -1, thrown * speed > 0 ? abs(speed) : 0) }
            default: stage.endDrag()
            }
        } else if kind == .tap {
            if recognizer.state == .ended { stage.nudge() }
        } else {
            switch recognizer.state {
            case .began: stage.hold()
            case .ended, .cancelled, .failed: stage.release()
            default: break
            }
        }
    }
}
#endif

/// The sheet pushed up by a finger, in points.
public enum PaintLift { case moved(CGFloat), `let`(CGFloat, speed: CGFloat) }

extension View {
    /// The glass answers to touch: hold to pour, tap to nudge it, and swipe for another where there is one. `turn` takes the
    /// direction and how fast the glass was thrown, in page widths a second.
    @ViewBuilder public func paintTouches(_ stage: PaintStage, turn: ((Double, Double) -> Void)? = nil, lift: ((PaintLift) -> Void)? = nil) -> some View {
        #if os(iOS)
        contentShape(.rect)
            .gesture(PaintTouch(.tap, stage: stage))
            .gesture(PaintTouch(.hold, stage: stage))
            .gesture(PaintTouch(.swipe, stage: stage, turn: turn))
            .gesture(PaintTouch(.lift, stage: stage, lift: lift))
        #else
        self
        #endif
    }
}

/// A stroke of paint, as long as its measure. What has gone into the glass has left the brush.
public struct PaintStroke: View {
    private let color: RGB
    private let seed: UInt64
    private let left: Double
    @Environment(\.inkTheme) private var theme

    public init(_ color: RGB, seed: Int, left: Double = 1) {
        self.color = color
        self.seed = UInt64(truncatingIfNeeded: seed &* 7_919 &+ 17)
        self.left = left
    }

    public var body: some View {
        let clear = min(color.r, color.g, color.b) > 0.82, seed = seed, deep = color.mix(RGB(r: 0, g: 0, b: 0), 0.22).color, paint = color.color
        let water = theme.inkFaint, night = theme.isNight
        Canvas { context, size in
            let shape = StrokeShape(seed: seed).path(in: CGRect(origin: .zero, size: size))
            var state = seed
            func random() -> CGFloat {
                state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
                return CGFloat(state >> 40) / CGFloat(1 << 24)
            }
            context.drawLayer { brush in
                // Loaded where it lands, spent where it lifts.
                let load = Gradient(stops: [.init(color: paint.opacity(0.98), location: 0), .init(color: paint.opacity(0.80), location: 0.45), .init(color: paint.opacity(0.62), location: 1)])
                brush.fill(shape, with: clear && !night ? .color(water.opacity(0.13)) : .linearGradient(load, startPoint: .zero, endPoint: CGPoint(x: size.width, y: 0)))
                brush.clip(to: shape)
                // Paint runs to the lower edge and gathers in pools.
                if !clear {
                    brush.fill(Path(CGRect(x: 0, y: size.height * 0.60, width: size.width, height: size.height * 0.4)), with: .color(deep.opacity(0.20)))
                    for _ in 0..<max(1, Int(size.width / 60)) {
                        let wide = 14 + 34 * random()
                        brush.fill(Path(ellipseIn: CGRect(x: (size.width - wide) * random(), y: size.height * 0.2, width: wide, height: size.height)), with: .color(deep.opacity(0.13)))
                    }
                }
                // The hairs part as it dries.
                guard size.width > 34 else { return }
                brush.blendMode = .destinationOut
                for hair in 0..<5 {
                    let from = size.width * (0.55 + 0.32 * random()), y = size.height * (0.16 + 0.16 * CGFloat(hair) + 0.06 * random())
                    var line = Path()
                    line.move(to: CGPoint(x: from, y: y))
                    line.addLine(to: CGPoint(x: min(size.width, from + size.width * (0.10 + 0.4 * random())), y: y + (random() - 0.5) * 1.4))
                    brush.stroke(line, with: .color(.black.opacity(0.5 + 0.4 * random())), style: StrokeStyle(lineWidth: 0.4 + 0.7 * random(), lineCap: .round))
                }
            }
            // A clear one leaves only the mark of its water.
            if clear, !night { context.stroke(shape, with: .color(water.opacity(0.75)), lineWidth: 0.7) }
        }
        // The brush leaves a dry trace where its paint was.
        .mask(alignment: .leading) {
            GeometryReader { row in
                Rectangle().opacity(0.14)
                Rectangle().frame(width: row.size.width * left)
            }
        }
        .accessibilityHidden(true)
    }
}

private struct StrokeShape: Shape {
    let seed: UInt64

    nonisolated func path(in rect: CGRect) -> Path {
        var state = seed
        func random() -> CGFloat {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return CGFloat(state >> 40) / CGFloat(1 << 24)
        }
        let h = rect.height, steps = max(3, Int(rect.width / 13))
        var top: [CGPoint] = [], bottom: [CGPoint] = []
        for i in 0...steps {
            let t = CGFloat(i) / CGFloat(steps), x = rect.minX + rect.width * t
            // The brush lands full, thins as it travels and lifts off ragged.
            let press = 0.96 - 0.46 * t + 0.12 * sin(t * 9 + CGFloat(seed % 7))
            top.append(CGPoint(x: x, y: rect.midY - h * 0.5 * press * (0.82 + 0.3 * random())))
            bottom.append(CGPoint(x: x, y: rect.midY + h * 0.5 * press * (0.86 + 0.28 * random())))
        }
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + h * 0.12, y: rect.midY))
        for (i, point) in top.enumerated() {
            let next = i + 1 < top.count ? top[i + 1] : CGPoint(x: rect.maxX, y: rect.midY - h * 0.05)
            path.addQuadCurve(to: CGPoint(x: (point.x + next.x) / 2, y: (point.y + next.y) / 2), control: point)
        }
        for (i, point) in bottom.reversed().enumerated() {
            let next = i + 1 < bottom.count ? bottom[bottom.count - 2 - i] : CGPoint(x: rect.minX, y: rect.midY)
            path.addQuadCurve(to: CGPoint(x: (point.x + next.x) / 2, y: (point.y + next.y) / 2), control: point)
        }
        path.closeSubpath()
        return path
    }
}
