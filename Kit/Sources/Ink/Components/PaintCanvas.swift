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
                let corner = geometry.frame(in: .global).origin
                PaintFilm(stage: stage, size: geometry.size, center: stand.center, side: stand.side, fade: stand.fade)
                    .onChange(of: CGRect(x: corner.x + stand.center.x - stand.side / 2, y: corner.y + stand.center.y - stand.side / 2, width: stand.side, height: stand.side), initial: true) { _, print in
                        stage.stands(at: print.origin, side: print.width)
                    }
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
            } else if let id = stage.drink?.print ?? print {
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
        if let glass = stage.glass, let sheet = stage.sheet, size.width > 0, side > 0 {
            Rectangle().fill(.white)
                .colorEffect(ShaderLibrary.default.paintDrink(
                    .floatArray(PaintUniforms.make(glass, stage.pose, size: size, center: center, side: side, fade: fade, scale: scale)),
                    .data(glass.water.pack()), .image(Image(decorative: sheet, scale: 1))))
        }
    }
}

#if os(iOS)
/// Hold to pour, swipe for the next glass, tap to touch it, and draw a finger slowly through the drink to stir it. Built on UIKit so a page underneath still scrolls: the
/// swipe only begins sideways, and pushing the sheet up is there only for a page that has nothing to scroll. A finger that rested
/// first and then travels before its first drop has landed did not mean to pour: the hold lets go of the glass and does what the
/// swipe, the push or the page would have done.
public struct PaintTouch: UIGestureRecognizerRepresentable {
    public enum Kind { case hold, swipe, tap, lift }
    let kind: Kind
    let stage: PaintStage
    let turn: ((Double) -> Void)?
    let lift: ((PaintLift) -> Void)?

    public init(_ kind: Kind, stage: PaintStage, turn: ((Double) -> Void)? = nil, lift: ((PaintLift) -> Void)? = nil) {
        self.kind = kind
        self.stage = stage
        self.turn = turn
        self.lift = lift
    }

    public final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var kind = Kind.tap
        /// This drag began in the drink, and slowly.
        var isStirring = false
        /// A finger is down, though not yet for long enough to pour.
        var touched: (() -> Void)?
        /// Whether this hold has poured already.
        var hasLanded: (() -> Bool)?

        /// What became of a hold that travelled off.
        enum Way { case turn, lift, page }
        var way: Way?
        var start = CGPoint.zero
        /// The page's own drags, which wait to see what the hold turns out to be.
        private var pages: [Weak] = []
        private struct Weak { weak var pan: UIPanGestureRecognizer? }
        private var last = (at: CGPoint.zero, time: 0.0), speed = CGPoint.zero

        func began(at point: CGPoint) { way = nil; start = point; last = (point, CACurrentMediaTime()); speed = .zero }

        /// How fast the finger goes, in points a second.
        @discardableResult func moved(to point: CGPoint) -> CGPoint {
            let now = CACurrentMediaTime(), dt = now - last.time
            guard dt > 0.001 else { return speed }
            let k = min(1, dt / 0.04)
            speed.x += ((point.x - last.at.x) / dt - speed.x) * k
            speed.y += ((point.y - last.at.y) / dt - speed.y) * k
            last = (point, now)
            return speed
        }

        var isPageMoving: Bool { pages.contains { $0.pan?.state == .began || $0.pan?.state == .changed } }

        /// It pours now, so the page stays where it is until the finger is lifted.
        func stopPages() {
            for page in pages where page.pan?.isEnabled == true { page.pan?.isEnabled = false; page.pan?.isEnabled = true }
            pages = []
        }
        func forgetPages() { pages = [] }

        public func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            guard kind == .hold, let pan = other as? UIPanGestureRecognizer, pan.view is UIScrollView, hasLanded?() == false else { return false }
            if !pages.contains(where: { $0.pan === pan }) { pages.append(Weak(pan: pan)) }
            return true
        }

        public func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            touched?()
            return true
        }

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
        if kind == .hold {
            context.coordinator.touched = { [weak stage] in stage?.ready() }
            context.coordinator.hasLanded = { [weak stage] in stage?.hasLanded == true }
        }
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
        } else if let pan = recognizer as? UIPanGestureRecognizer, context.coordinator.isStirring || pan.state == .began && stirs(pan) {
            context.coordinator.isStirring = true
            switch pan.state {
            case .began, .changed: stage.stir(to: pan.location(in: nil), velocity: pan.velocity(in: nil))
            default: stage.endStir(); context.coordinator.isStirring = false
            }
        } else if let pan = recognizer as? UIPanGestureRecognizer {
            let width = max(pan.view?.bounds.width ?? 1, 1), offset = pan.translation(in: pan.view).x / width
            switch pan.state {
            case .began, .changed: stage.drag(offset)
            case .ended:
                if let way = stage.endDrag(offset, speed: pan.velocity(in: pan.view).x / width) { turn?(way) }
            default: stage.endDrag()
            }
        } else if kind == .tap {
            if recognizer.state == .ended { stage.nudge() }
        } else {
            hold(recognizer, context.coordinator)
        }
    }

    /// So far a finger may go before its first drop, in points, and still mean to pour.
    private static let slack = 24.0

    private func hold(_ recognizer: UIGestureRecognizer, _ hand: Coordinator) {
        let at = recognizer.location(in: nil), width = max(recognizer.view?.bounds.width ?? 1, 1)
        switch recognizer.state {
        case .began:
            hand.began(at: at)
            stage.landed = { [weak hand] in hand?.stopPages() }
            stage.hold(at: at)
        case .changed:
            hand.moved(to: at)
            let way = CGPoint(x: at.x - hand.start.x, y: at.y - hand.start.y)
            switch hand.way {
            case .turn: stage.drag(way.x / width)
            case .lift: lift?(.moved(-way.y))
            case .page: break
            case nil:
                let isPage = hand.isPageMoving
                guard !stage.hasLanded, isPage || hypot(way.x, way.y) > Self.slack else { stage.aim(at: at); break }
                stage.release()
                let isSideways = abs(way.x) > abs(way.y)
                hand.way = isPage ? .page : isSideways && turn != nil ? .turn : !isSideways && way.y < 0 && lift != nil ? .lift : .page
                // It goes on from here, without a jump over what it has come so far.
                hand.start = at
                if hand.way == .turn { stage.drag(0) } else if hand.way == .lift { lift?(.moved(0)) }
            }
        case .ended, .cancelled, .failed:
            let speed = recognizer.state == .ended ? hand.moved(to: at) : .zero, way = CGPoint(x: at.x - hand.start.x, y: at.y - hand.start.y)
            switch hand.way {
            case .turn:
                if recognizer.state != .ended { stage.endDrag() } else if let to = stage.endDrag(way.x / width, speed: speed.x / width) { turn?(to) }
            case .lift: lift?(recognizer.state == .ended ? .let(-way.y, speed: -speed.y) : .let(0, speed: 0))
            case .page: break
            case nil: stage.release()
            }
            hand.way = nil
            hand.forgetPages()
            stage.landed = nil
        default: break
        }
    }

    private func stirs(_ pan: UIPanGestureRecognizer) -> Bool {
        let at = pan.location(in: nil), way = pan.translation(in: nil)
        return stage.stir(from: CGPoint(x: at.x - way.x, y: at.y - way.y), speed: pan.velocity(in: nil).x)
    }
}
#endif

/// The sheet pushed up by a finger, in points.
public enum PaintLift { case moved(CGFloat), `let`(CGFloat, speed: CGFloat) }

extension View {
    /// The glass answers to touch: hold to pour, tap to nudge it, and swipe for another where there is one. `turn` takes the
    /// direction.
    @ViewBuilder public func paintTouches(_ stage: PaintStage, turn: ((Double) -> Void)? = nil, lift: ((PaintLift) -> Void)? = nil) -> some View {
        #if os(iOS)
        contentShape(.rect)
            .gesture(PaintTouch(.tap, stage: stage))
            .gesture(PaintTouch(.hold, stage: stage, turn: turn, lift: lift))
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
    private let dry: Bool

    public init(_ color: RGB, seed: Int, left: Double = 1, dry: Bool = false) {
        self.dry = dry
        self.color = color
        self.seed = UInt64(truncatingIfNeeded: seed &* 7_919 &+ 17)
        self.left = left
    }

    public var body: some View {
        Brush(color: color, seed: seed, dry: dry)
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

/// A lump of ice, as small as a word.
public struct IceMark: View {
    private let kind: Ice
    @Environment(\.inkTheme) private var theme

    public init(_ kind: Ice) { self.kind = kind }

    public var body: some View {
        Canvas { context, size in
            let line = theme.inkSoft, fill = theme.isNight ? Color.white.opacity(0.16) : Color(red: 0.86, green: 0.90, blue: 0.91).opacity(0.7)
            func lump(_ middle: CGPoint, _ side: CGFloat, _ angle: Double) {
                var page = context
                page.translateBy(x: middle.x, y: middle.y)
                page.rotate(by: .degrees(angle))
                let shape = kind == .sphere ? Path(ellipseIn: CGRect(x: -side / 2, y: -side / 2, width: side, height: side))
                    : Path(roundedRect: CGRect(x: -side / 2, y: -side / 2, width: side, height: side), cornerRadius: side * 0.24)
                page.fill(shape, with: .color(fill))
                page.stroke(shape, with: .color(line.opacity(0.75)), lineWidth: 0.9)
                var light = Path()
                light.move(to: CGPoint(x: -side * 0.22, y: -side * 0.20))
                light.addLine(to: CGPoint(x: side * 0.12, y: -side * 0.24))
                page.stroke(light, with: .color(line.opacity(0.45)), style: StrokeStyle(lineWidth: 0.8, lineCap: .round))
            }
            let side = min(size.width, size.height)
            if kind == .crushed {
                lump(CGPoint(x: side * 0.28, y: side * 0.64), side * 0.42, -14)
                lump(CGPoint(x: side * 0.72, y: side * 0.70), side * 0.38, 20)
                lump(CGPoint(x: side * 0.52, y: side * 0.27), side * 0.36, 8)
            } else { lump(CGPoint(x: side / 2, y: side / 2), side * 0.74, kind == .sphere ? 0 : -12) }
        }
        .accessibilityHidden(true)
    }
}

/// The bristles and pigment stay the same while only the mask follows the pour.
private struct Brush: View {
    let color: RGB
    let seed: UInt64
    let dry: Bool
    @Environment(\.inkTheme) private var theme

    var body: some View {
        let clear = min(color.r, color.g, color.b) > 0.82, seed = seed, deep = color.mix(RGB(r: 0, g: 0, b: 0), 0.22).color, paint = color.color
        let water = theme.inkFaint, night = theme.isNight
        Canvas { context, size in
            let shape = StrokeShape(seed: seed).path(in: CGRect(origin: .zero, size: size))
            if dry {
                context.stroke(shape, with: .color(water), lineWidth: 0.85)
                return
            }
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
