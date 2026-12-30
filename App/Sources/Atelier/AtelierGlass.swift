import Catalog
import Ink
import SwiftUI
import UIKit

/// A transparent 3:4 composition with room to extend the paper sideways.
/// The caller owns the clock so gestures, undoing steps and loading a
/// saved glass all use the same renderer.
struct AtelierGlass: View {
    let frame: AtelierFrame
    var fromPan = false

    // A print of the first guest's tea. Match its full pose so that an
    // edit, even during cold shader compilation, never shows a stale drink.
    private static let blueTea = AtelierFrame(
        glass: .highball, ice: .cubes,
        fill: 90.0 / 245.0, color: "#405EBA")

    var body: some View {
        var scene = AtelierUniforms(frame)
        scene.fromPan = fromPan
        return AtelierSurface(scene: scene, blueTea: frame == Self.blueTea)
    }

    /// The same camera and optics as the live scene, with no controls or backdrop.
    @MainActor
    static func snapshot(_ frame: AtelierFrame) async -> UIImage? {
        guard let image = await AtelierPress.shared.image(AtelierUniforms(frame)) else { return nil }
        return UIImage(cgImage: image)
    }

    /// Static exports do not run SwiftUI tasks. Bound each page to about 12 MiB
    /// of personal stills. Catalog plates are already on disk.
    static func proofs(for recipes: [Recipe]) async -> [DrinkSpec: Image] {
        let specs = Set(recipes.filter { FolioPlate.original(for: $0) == nil }.map(DrinkSpec.init))
        let width = min(540, Int(sqrt(2_250_000.0 / Double(max(1, specs.count)))))
        var results: [DrinkSpec: Image] = [:]
        for spec in specs {
            guard !Task.isCancelled else { break }
            results[spec] = await proof(spec, width: width)
        }
        return results
    }

    static func proof(_ spec: DrinkSpec, width: Int = 360) async -> Image? {
        await still(spec, width: width).map { Image(decorative: $0, scale: 1) }
    }

    /// The same still as plain pixels, for a menu page that is painted from it.
    static func still(_ spec: DrinkSpec, width: Int) async -> CGImage? {
        guard let scene = AtelierUniforms(proof: spec) else { return nil }
        return await AtelierPress.shared.image(scene, width: width)
    }

    /// Glass and ice options use small stills on the same paper as the live counter.
    @MainActor
    static func swatch(_ glass: Glassware, ice: Ice = .none) async -> UIImage? {
        guard let image = await AtelierPress.shared.swatch(glass, ice: ice) else { return nil }
        return UIImage(cgImage: image)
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

    func image(_ frame: AtelierUniforms, width: Int = 960) async -> CGImage? {
        guard let studio = await AtelierStudio.loading.value, !Task.isCancelled,
            ProcessInfo.processInfo.thermalState != .critical
        else { return nil }
        let samples = ProcessInfo.processInfo.thermalState == .serious ? 1 : 2
        return autoreleasepool { studio.image(frame, width: width, samples: samples) }
    }
}

struct AtelierSurface: View {
    let scene: AtelierUniforms
    var blueTea = false
    @State private var unavailable = false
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
                    if $0 { ready = true }
                    unavailable = !$0
                }
                .opacity(ready ? 1 : 0)
            }
            if !ready {
                if blueTea, let plate = UIImage(named: "AtelierBlue") {
                    Image(uiImage: plate).resizable().scaledToFit()
                } else if unavailable {
                    Image(systemName: "cube.transparent")
                } else {
                    ProgressView()
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task {
            let result = await AtelierStudio.loading.value
            if !Task.isCancelled {
                studio = result
                unavailable = result == nil
            }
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
        NotificationCenter.default.addObserver(
            self, selector: #selector(requestAfterCooling),
            name: ProcessInfo.thermalStateDidChangeNotification, object: nil)
    }

    @objc private nonisolated func requestAfterCooling() {
        Task { @MainActor [weak self] in self?.request() }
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
            // Suspend GPU work and keep the last successfully presented frame.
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

extension AtelierUniforms {
    /// A still needs the settled volume, ice and garnish. A film starts empty.
    init?(proof spec: DrinkSpec) {
        let look = spec.look
        guard look.fill.isFinite, let color = look.colors.last else { return nil }
        let layered = look.layered && look.colors.count > 1
        let frame = AtelierFrame(
            glass: spec.glass, ice: spec.ice, fill: look.fill, usesIllustratedLevel: true,
            color: color, lowerColor: layered ? look.colors.first : nil,
            lowerFraction: layered ? 0.5 : 0, fizz: look.bubbles ? 0.85 : 0,
            foam: look.foam ? 1 : 0, garnishes: spec.garnish, time: 9,
            crown: look.foamRise > 0 ? 1 : nil, strawDepth: look.straw ? 1 : 0,
            garnishSides: look.garnishSides)
        self.init(frame)
        straw = look.straw
        variation = Float(spec.seed & 65535) / 65536
    }
}
