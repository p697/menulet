import Catalog
import Ink
import SwiftUI
import UIKit

/// A transparent 3:4 composition with room to extend the paper sideways.
/// The caller owns the clock so gestures, undoing steps and loading a
/// saved glass all use the same renderer.
struct AtelierGlass: View {
    let frame: AtelierFrame

    // A print of the first guest's tea. Match its full pose so that an
    // edit, even during cold shader compilation, never shows a stale drink.
    private static let blueTea = AtelierFrame(
        glass: .highball, ice: .cubes,
        fill: 90.0 / 245.0, color: "#405EBA")

    var body: some View {
        let scene = AtelierUniforms(frame)
        AtelierSurface(scene: scene) {
            if frame == Self.blueTea, let plate = UIImage(named: "AtelierBlue") {
                Image(uiImage: plate).resizable().scaledToFit()
            } else {
                lowPowerIllustration(scene)
            }
        }
    }

    /// The same camera and optics as the live scene, with no controls or backdrop.
    @MainActor
    static func snapshot(_ frame: AtelierFrame) async -> UIImage? {
        guard let image = await AtelierPress.shared.image(AtelierUniforms(frame)) else { return nil }
        return UIImage(cgImage: image)
    }

    /// Glass and ice options use small stills on the same paper as the live counter.
    @MainActor
    static func swatch(_ glass: Glassware, ice: Ice = .none) async -> UIImage? {
        guard let image = await AtelierPress.shared.swatch(glass, ice: ice) else { return nil }
        return UIImage(cgImage: image)
    }

    func paperSpec(_ scene: AtelierUniforms) -> DrinkSpec {
        let colors = (frame.lowerColor.map { [$0] } ?? []) + [frame.color]
        var fill = scene.head.map { Double($0.line) } ?? (frame.usesIllustratedLevel ? 1 : 0.94)
        // This lighter renderer leaves the glass in place while shaking.
        // Keep its initial level until the aerated return overtakes it.
        if case .shake = frame.action, scene.head != nil {
            fill = max(fill, 0.94 * Double(Float.unit(frame.fill)))
        }
        let look = DrinkLook(
            colors: colors, layered: colors.count > 1, opacity: scene.head == nil ? 0.78 : 0.9,
            foam: scene.foam > 0, bubbles: frame.fizz > 0, fill: fill,
            foamRise: scene.head.map { Double($0.rise) * 22.5 } ?? 0, straw: scene.straw,
            garnishSides: frame.garnishSides)
        var drink = DrinkSpec(
            glass: frame.glass, look: look, ice: frame.ice,
            garnish: Array(frame.garnishes.prefix(12)), seed: 18)
        drink.pour = scene.head == nil ? Double(Float.unit(frame.fill)) : 1
        if case .ice(let fraction) = frame.action { drink.iceArrival = fraction }
        if case .garnish(let fraction) = frame.action {
            // For a direct placement the object has already travelled
            // from the shelf. Only settle the final few points of the fall.
            drink.garnishDrop = frame.garnishOrigin == nil ? fraction : 0.68 + 0.32 * fraction
        }
        if scene.straw, let head = scene.head, drink.garnish.isEmpty {
            drink.garnishDrop = Double(head.depth)
        }
        if colors.count == 2 {
            drink.layerWeights = [frame.lowerFraction, 1 - frame.lowerFraction]
        }
        return drink
    }

    private func lowPowerIllustration(_ scene: AtelierUniforms) -> some View {
        let drink = paperSpec(scene)
        return GeometryReader { proxy in
            if scene.head != nil {
                CrownSketch(drink: drink)
            } else {
                DrinkIllustration(drink)
                    .frame(width: proxy.size.width * 0.67, height: proxy.size.height * 0.58)
                    .position(x: proxy.size.width / 2, y: proxy.size.height * 0.63)
            }
            if scene.mint > 0 || scene.sugar > 0 { IngredientSketch(scene: scene) }
        }
    }
}

/// Reserve the whole paper for the straw. Automatic illustration framing
/// would shrink the glass whenever the dome or the straw changed height.
private struct CrownSketch: View {
    let drink: DrinkSpec
    @Environment(\.inkTheme) private var theme

    var body: some View {
        Canvas { context, size in
            let scale = min(size.width * 0.67 / 100, size.height * 0.58 / 140)
            let sheet = CGSize(width: scale * 100, height: scale * 140)
            context.translateBy(x: (size.width - sheet.width) / 2, y: size.height * 0.63 - sheet.height / 2)
            DrinkRenderer(spec: drink, theme: theme).draw(in: &context, size: sheet)
        }
    }
}

/// Preserve dry ingredients and pressure even if Metal is unavailable.
private struct IngredientSketch: View {
    let scene: AtelierUniforms

    var body: some View {
        Canvas { context, size in
            let foot: CGFloat = scene.vessel == .flute ? 0.67 : scene.vessel == .rocks ? 0.78 : 0.84
            context.translateBy(x: size.width / 2, y: size.height * foot)
            context.scaleBy(x: size.width / 240, y: size.height / 320)
            let ink = Color(red: 0.14, green: 0.26, blue: 0.16)
            let green = Color(red: 0.39, green: 0.58, blue: 0.23)
            let pressure = Double(scene.mintPressure)
            var blade = Path()
            blade.move(to: CGPoint(x: -13, y: 0))
            blade.addQuadCurve(to: CGPoint(x: 13, y: 1), control: CGPoint(x: -2, y: -11))
            blade.addQuadCurve(to: CGPoint(x: -13, y: 0), control: CGPoint(x: 4, y: 10))
            let delay = 0.42 / Float(max(1, scene.mintCount - 1))
            for i in 0..<(scene.mint > 0 ? scene.mintCount : 0) {
                let k = Double(i)
                let fall = (scene.mint - delay * Float(k)).ease(0, 0.49)
                let angle = k * 2.4 + 0.34 * pressure
                var leaf = context
                leaf.translateBy(x: cos(angle) * (11 + 6 * pressure), y: sin(angle) * 4 - 277 * Double(1 - fall))
                leaf.rotate(by: .radians(0.5 * sin(angle) + 2.6 * Double(1 - fall)))
                leaf.fill(blade, with: .color(green.opacity(0.88)))
                leaf.fill(blade, with: .color(ink.opacity(0.48 * pressure)))
                leaf.stroke(blade, with: .color(ink), lineWidth: 0.6)
                leaf.stroke(Path(CGRect(x: -12, y: 0, width: 21, height: 0.2)), with: .color(ink), lineWidth: 0.3)
            }
            if scene.sugar > 0.001, let solid = scene.sweetener { crystals(solid, in: &context) }
            guard scene.cue == .muddle else { return }
            let t = scene.progress
            let rise = t.ease(0.025, 0.227) - t.ease(0.745, 0.934)
            let automatic = rise * (0.8 + 0.2 * cos(33.6 * t - 9.87))
            let depth = scene.handMint < 0 ? automatic : scene.handMint
            let dy = 279 * (1 - depth.ease(0, 0.68)) + 17 * (1 - depth.ease(0.59, 1))
            context.translateBy(x: 0, y: -Double(dy))
            context.rotate(by: .degrees(3 - 5 * Double(depth)))
            let grain = Color(red: 0.44, green: 0.28, blue: 0.14)
            var tool = Path(roundedRect: CGRect(x: -7, y: -183, width: 14, height: 168), cornerRadius: 7)
            tool.addRoundedRect(in: CGRect(x: -11, y: -24, width: 22, height: 24),
                                cornerSize: CGSize(width: 5, height: 5))
            context.fill(tool, with: .color(Color(red: 0.78, green: 0.62, blue: 0.41)))
            context.stroke(tool, with: .color(grain), lineWidth: 1)
        }
    }

    private func crystals(_ solid: AtelierSugar, in context: inout GraphicsContext) {
        let t = scene.cue == .sugarCube ? scene.progress : 1
        let press = CGFloat(solid.pressure)
        let ink = Color(red: 0.31, green: 0.22, blue: 0.14)
        let caramel = Color(red: 0.76, green: 0.33, blue: 0.07)
        let size = CGFloat(sqrt(solid.remaining))
        if solid.teaspoons == 0 && press < 0.93 {
            var chip = context
            chip.translateBy(x: -2, y: -223 * CGFloat(1 - t.ease(0, 0.66)))
            chip.scaleBy(x: size * (1 - 0.67 * press), y: size * (1 - 0.79 * press))
            chip.rotate(by: .radians(-0.12 + 2.7 * Double(1 - t.ease(0, 0.66))))
            let cube = Path(roundedRect: CGRect(x: -6, y: -11, width: 12, height: 12), cornerRadius: 1.7)
            chip.fill(cube, with: .linearGradient(
                Gradient(colors: [.white, Color(red: 0.96, green: 0.84, blue: 0.65), .gray]),
                startPoint: CGPoint(x: 4, y: -11), endPoint: CGPoint(x: -4, y: 1)))
            chip.fill(cube, with: .color(caramel.opacity(Double(solid.stained) * 0.77)))
            chip.stroke(cube, with: .color(ink.opacity(0.61)), lineWidth: 0.61)
        }
        if solid.teaspoons > 0 || press > 0 {
            for i in 0..<24 {
                let angle = CGFloat(i) * 2.399
                let delay = Float(i) / 43
                let flight = CGFloat((t - delay).ease(0.04, 0.42))
                let radius = (3 + CGFloat(i % 6)) * size + 8 * press
                let center = CGPoint(x: radius * cos(angle), y: -224 * (1 - flight) + 0.42 * radius * sin(angle))
                let speck = Path(ellipseIn: CGRect(x: center.x - 1, y: center.y - 1, width: 3 * size, height: 2.4 * size))
                context.fill(speck, with: .color(solid.stained > 0 ? caramel : .white))
                context.stroke(speck, with: .color(ink.opacity(0.44)), lineWidth: 0.3)
            }
        }
    }
}

/// At most one four-sample readback at a time, even on repeated saves.
private actor AtelierPress {
    static let shared = AtelierPress()

    private struct Print: Hashable {
        let glass: Glassware
        let ice: Ice
    }
    // Ten 252 × 336 vessels, four 156 × 208 ice samples. Under 3.8 MiB.
    private var swatches: [Print: CGImage] = [:]

    func swatch(_ glass: Glassware, ice: Ice) async -> CGImage? {
        guard let studio = await AtelierStudio.loading.value, !Task.isCancelled else { return nil }
        let key = Print(glass: glass, ice: ice)
        if let cached = swatches[key] { return cached }
        guard ProcessInfo.processInfo.thermalState != .critical,
            let image = autoreleasepool(invoking: {
                studio.image(AtelierUniforms(AtelierFrame(glass: glass, ice: ice)), width: ice == .none ? 252 : 156)
            })
        else { return nil }
        if swatches.count < 14 { swatches[key] = image }
        return image
    }

    func image(_ frame: AtelierUniforms) async -> CGImage? {
        guard let studio = await AtelierStudio.loading.value, !Task.isCancelled,
            ProcessInfo.processInfo.thermalState != .critical
        else { return nil }
        let samples = ProcessInfo.processInfo.thermalState == .serious ? 1 : 2
        return autoreleasepool { studio.image(frame, samples: samples) }
    }
}

struct AtelierSurface<Backup: View>: View {
    let scene: AtelierUniforms
    @ViewBuilder let fallback: () -> Backup
    @Environment(\.scenePhase) private var phase
    @Environment(\.inkTheme) private var theme
    @State private var studio: AtelierStudio?
    @State private var ready = false

    private var onPaper: AtelierUniforms {
        var painted = scene
        painted.night = theme.isNight
        return painted
    }

    var body: some View {
        ZStack {
            if let studio {
                AtelierCanvas(studio: studio, scene: onPaper, active: phase == .active) {
                    if ready != $0 { ready = $0 }
                }
                .opacity(ready ? 1 : 0)
            }
            if !ready { fallback().aspectRatio(3 / 4, contentMode: .fit) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task {
            let result = await AtelierStudio.loading.value
            if !Task.isCancelled { studio = result }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .environment(\.layoutDirection, .leftToRight)
    }
}

private struct AtelierCanvas: UIViewRepresentable {
    let studio: AtelierStudio
    let scene: AtelierUniforms
    let active: Bool
    let ready: (Bool) -> Void

    func makeUIView(context: Context) -> AtelierCanvasView {
        AtelierCanvasView(studio: studio)
    }

    func updateUIView(_ view: AtelierCanvasView, context: Context) {
        view.display(scene, active: active, ready: ready)
    }

    static func dismantleUIView(_ view: AtelierCanvasView, coordinator: Void) {
        view.suspend()
    }
}

/// Submit only the most recent state. There is no timer when the picture is
/// still, off-screen or in the background. At most two GPU submissions may be
/// outstanding, even when the game is receiving touches at 120 Hz.
private final class AtelierCanvasView: UIView {
    override class var layerClass: AnyClass { CAMetalLayer.self }
    private var metal: CAMetalLayer { layer as! CAMetalLayer }
    private let studio: AtelierStudio
    private lazy var presenter = AtelierPresenter(studio: studio, layer: metal)
    private var latest: AtelierUniforms?
    private var active = false
    private var pending = false
    private var inFlight = 0
    private var ready: ((Bool) -> Void)?
    private var nextTime: CFTimeInterval = 0
    private var changedAt: CFTimeInterval = 0
    private var nextFrame: Task<Void, Never>?
    private var dry: Task<Void, Never>?
    private var renderedSize: CGSize = .zero
    private var finalPass = false

    init(studio: AtelierStudio) {
        self.studio = studio
        super.init(frame: .zero)
        isOpaque = false
        isUserInteractionEnabled = false
        backgroundColor = .clear
        metal.isOpaque = false
        metal.device = studio.device
        metal.framebufferOnly = false
        metal.pixelFormat = .bgra8Unorm
        metal.maximumDrawableCount = 3
        metal.allowsNextDrawableTimeout = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil { park() } else { request() }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if renderedSize != bounds.size { request() }
    }

    func display(_ scene: AtelierUniforms, active: Bool, ready: @escaping (Bool) -> Void) {
        self.ready = ready
        let changed = self.active != active || scene != latest
        self.active = active
        latest = scene
        guard changed else { return }
        if active { request() } else { park() }
    }

    func suspend() {
        active = false
        ready = nil
        park()
    }

    private func park() {
        pending = false
        nextFrame?.cancel()
        nextFrame = nil
        dry?.cancel()
        dry = nil
        presenter.releasePaper()
    }

    private func request() {
        guard active, window != nil, bounds.width > 0, bounds.height > 0 else { return }
        pending = true
        finalPass = false
        changedAt = CACurrentMediaTime()
        submit()
        guard dry == nil else { return }
        // Resolve fine pen edges once motion has stopped. A long press only
        // creates one worker, not a new delayed job per gesture update.
        dry = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .milliseconds(190)) } catch { return }
                guard let self, self.active, self.window != nil else { return }
                if CACurrentMediaTime() - self.changedAt < 0.16 { continue }
                self.dry = nil
                let process = ProcessInfo.processInfo
                guard !process.isLowPowerModeEnabled, process.thermalState == .nominal else { return }
                self.finalPass = true
                self.pending = true
                self.submit()
                return
            }
        }
    }

    private func submit() {
        guard pending, active, inFlight < 2, let scene = latest,
            let window, bounds.width > 0, bounds.height > 0
        else { return }
        let now = CACurrentMediaTime()
        if now < nextTime {
            if nextFrame == nil {
                let delay = nextTime - now
                nextFrame = Task { @MainActor [weak self] in
                    do { try await Task.sleep(for: .seconds(delay)) } catch { return }
                    self?.nextFrame = nil
                    self?.submit()
                }
            }
            return
        }
        let process = ProcessInfo.processInfo
        let limit: (width: Int, rate: Double)
        switch process.thermalState {
        case .critical:
            // Under critical pressure leave further rendering to the 2D view.
            pending = false
            DispatchQueue.main.async { [weak self] in self?.ready?(false) }
            return
        case .serious: limit = (384, 12)
        case .fair: limit = (540, 30)
        default:
            if process.isLowPowerModeEnabled {
                limit = (480, 24)
            } else if scene.ice == .crushed && !finalPass {
                limit = (576, 30)
            } else {
                limit = (720, 60)
            }
        }
        let size = bounds.size
        let (width, height) = AtelierStudio.viewport(
            size, scale: window.traitCollection.displayScale, limit: limit.width)
        let targetSize = CGSize(width: width, height: height)
        if metal.drawableSize != targetSize { metal.drawableSize = targetSize }
        renderedSize = size
        pending = false
        nextTime = now + 1 / limit.rate
        inFlight += 1
        presenter.present(scene, width: width, height: height, samples: finalPass ? 2 : 1) { [weak self] ok in
            guard let self else { return }
            self.inFlight -= 1
            if self.active && self.window != nil {
                if self.renderedSize == size { self.ready?(ok) }
                self.submit()
            }
        }
    }
}

/// Waiting for a drawable can block. Keep that off the main actor.
/// Only the serial submission queue mutates raw. Every command targeting
/// that buffer runs in order on the same Metal command queue.
private final class AtelierPresenter: @unchecked Sendable {
    private let studio: AtelierStudio
    private let layer: CAMetalLayer
    private let queue = DispatchQueue(label: "app.menulet.atelier.present", qos: .userInitiated)
    private var raw: MTLBuffer?

    init(studio: AtelierStudio, layer: CAMetalLayer) {
        self.studio = studio
        self.layer = layer
    }

    // A view kept on the navigation stack should not retain its scratch
    // paper. Metal retains resources for commands already on the queue.
    func releasePaper() {
        queue.async { [weak self] in self?.raw = nil }
    }

    func present(
        _ scene: AtelierUniforms, width: Int, height: Int, samples: Int,
        done: @escaping @MainActor @Sendable (Bool) -> Void
    ) {
        queue.async { [self] in
            autoreleasepool {
                if raw?.length != width * height * 4 { raw = studio.paper(width: width, height: height) }
                guard let raw, let drawable = layer.nextDrawable(), drawable.texture.height == height,
                    let buffer = studio.encode(
                        scene, width: width, samples: samples, raw: raw, target: drawable.texture)
                else {
                    DispatchQueue.main.async { done(false) }
                    return
                }
                buffer.addCompletedHandler { result in
                    let ok = result.status == .completed
                    DispatchQueue.main.async { done(ok) }
                }
                buffer.present(drawable)
                buffer.commit()
            }
        }
    }
}
