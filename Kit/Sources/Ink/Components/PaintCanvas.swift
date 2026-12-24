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
                    .onChange(of: theme.isNight, initial: true) { _, night in
                        stage.light(night: night, hour: Calendar.current.component(.hour, from: .now))
                    }
                    // Another stage is another film: the clock runs for the stages on screen.
                    .id(ObjectIdentifier(stage))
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
        a += [level, width, cut.k, cut.cx / 100, cut.foot / 100 - 0.012, poured, pose.gate, pose.tilt, pose.ring]
        a += [spout, pose.streamTop, pose.stream, drink.band?.row ?? 0, (drink.band?.side ?? 0) * eased * eased * (3 - 2 * eased)]
        a += [light.sun, light.reach, light.night, light.noon, scale]
        for color in [mixed, drink.band?.color ?? mixed, tint, pose.streamColor, light.sky] { a += [color.r, color.g, color.b] }
        var colors: [Double] = []
        for index in 0..<6 {
            guard index < drink.washes.count else { a += [0, 0, 0, 0]; colors += [1, 1, 1]; continue }
            let wash = drink.washes[index], paint = drink.paints[index]
            let grown = 1 - pow(1 - drink.share(of: index, poured: poured), 3)
            a += [wash.x, wash.y, wash.radius * grown * (0.80 + 0.20 * pose.gate) * fresh, wash.density]
            let dim = paint.isClear ? 0.86 : 1
            colors += [paint.color.r, paint.color.g, paint.color.b].map { $0 * dim * 0.9 + 0.1 }
        }
        return (a + colors).map(Float.init)
    }
}

#if os(iOS)
/// Hold to pour, swipe for the next glass, tap to touch it. Built on UIKit so a page underneath still scrolls: the hold
/// gives up as soon as the finger travels, and the swipe only begins sideways.
public struct PaintTouch: UIGestureRecognizerRepresentable {
    public enum Kind { case hold, swipe, tap }
    let kind: Kind
    let stage: PaintStage
    let turn: ((Double) -> Void)?

    public init(_ kind: Kind, stage: PaintStage, turn: ((Double) -> Void)? = nil) {
        self.kind = kind
        self.stage = stage
        self.turn = turn
    }

    public final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        public func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer else { return true }
            let speed = pan.velocity(in: pan.view)
            return abs(speed.x) > abs(speed.y) * 1.2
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
        case .swipe:
            let pan = UIPanGestureRecognizer()
            pan.maximumNumberOfTouches = 1
            recognizer = pan
        }
        recognizer.delegate = context.coordinator
        return recognizer
    }

    public func updateUIGestureRecognizer(_ recognizer: UIGestureRecognizer, context: Context) {
        let enabled = kind != .swipe || turn != nil
        if recognizer.isEnabled != enabled { recognizer.isEnabled = enabled }
    }

    public func handleUIGestureRecognizerAction(_ recognizer: UIGestureRecognizer, context: Context) {
        if let pan = recognizer as? UIPanGestureRecognizer {
            let width = max(pan.view?.bounds.width ?? 1, 1), offset = pan.translation(in: pan.view).x / width
            switch pan.state {
            case .began, .changed: stage.drag(offset)
            case .ended:
                stage.endDrag()
                let thrown = offset + pan.velocity(in: pan.view).x / width * 0.12
                if abs(thrown) > 0.2 { turn?(thrown < 0 ? 1 : -1) }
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

extension View {
    /// The glass answers to touch: hold to pour, tap to nudge it, and swipe for another where there is one.
    @ViewBuilder public func paintTouches(_ stage: PaintStage, turn: ((Double) -> Void)? = nil) -> some View {
        #if os(iOS)
        contentShape(.rect)
            .gesture(PaintTouch(.tap, stage: stage))
            .gesture(PaintTouch(.hold, stage: stage))
            .gesture(PaintTouch(.swipe, stage: stage, turn: turn))
            .sensoryFeedback(.impact(weight: .light, intensity: 0.6), trigger: stage.pouring) { _, new in new != nil }
            .sensoryFeedback(.impact(weight: .medium), trigger: stage.finishes)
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
        let clear = min(color.r, color.g, color.b) > 0.82
        StrokeShape(seed: seed)
            .fill(color.color.opacity(theme.isNight ? 0.92 : 0.88))
            // Paint gathers at the lower edge, and pale ones still need one.
            .overlay { StrokeShape(seed: seed).stroke(clear ? theme.inkFaint.opacity(0.8) : color.mix(RGB(r: 0, g: 0, b: 0), 0.35).color.opacity(0.45), lineWidth: 0.8) }
            .mask(alignment: .leading) { GeometryReader { Rectangle().frame(width: $0.size.width * left) } }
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
            let press = 0.86 - 0.26 * t + 0.14 * sin(t * 9 + CGFloat(seed % 7))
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
