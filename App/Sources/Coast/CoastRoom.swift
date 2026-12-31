import Catalog
import Engine
import Ink
import Screens
import SwiftUI

/// The game lives above the current browser / recipe and gives its navigation back on exit.
struct CoastRoom: View {
    let recipe: Recipe?
    var entry: Router.CounterEntry? = nil
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var session: CoastSession?

    var body: some View {
        Group {
            if let session {
                CoastCounter(game: session, close: { if !session.returnToFinished() { dismiss() } })
            } else {
                BarInk.ivory.ignoresSafeArea()
            }
        }
        .statusBarHidden()
        .onAppear {
            if session == nil {
                let game = CoastSession(catalog: model.catalog, owned: model.pantry.owned, recipe: recipe, book: model.practiceBook)
                switch entry {
                case .letter(let letter): game.read(letter)
                case .freestyle: game.freestyle()
                case nil:
                    // Mixing one's own always opens there, whichever table was left last. The others keep their glasses.
                    if recipe == nil { game.freestyle() }
                }
                session = game
            }
            session?.reduced = reduced
        }
        .onChange(of: reduced) { _, value in session?.reduced = value }
        .onChange(of: phase) { _, value in if value != .active { session?.settle() } }
        .onDisappear { session?.leave() }
    }
}

enum BarInk {
    static let forest = Color(hex: "#113F35")
    static let dark = Color(hex: "#102F2A")
    static let brass = Color(hex: "#B17C40")
    static let gilt = Color(hex: "#F4CD86")
    static let ivory = Color(hex: "#FFF6DE")
    static let brown = Color(hex: "#5D331D")
    static let red = Color(hex: "#963A1F")
    static let chalk = Color(hex: "#FFF9E9")
}

struct CoastCounter: View {
    @Bindable var game: CoastSession
    let close: () -> Void
    var record: (() -> Void)? = nil
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.foldReading) private var foldReading
    @Environment(\.inkTheme) private var theme
    @Environment(Router.self) private var router
    @State private var nextCreation: String?

    var body: some View {
        GeometryReader { proxy in
            let _ = foldReading
            let fold = PaperFold(in: proxy, leaving: 320)
            let wide = fold.span != nil || (fold.bend == nil && proxy.size.width > proxy.size.height * 1.1)
            // Standing half open, or open like a book, each half has room for full-size tools.
            let compact = proxy.size.height < 680 && fold == PaperFold()
            ZStack {
                if game.usesPaper {
                    PaperCounter(game: game, close: close, wide: wide, compact: compact, fold: fold, record: record)
                } else {
                    backdrop(wide: wide)
                    if wide {
                        wideBody(proxy.size)
                    } else {
                        VStack(spacing: 0) {
                            CoastStage(game: game, close: close)
                                .frame(maxWidth: 870)
                            CoastGauge(game: game)
                                .frame(height: compact ? 52 : 65)
                            if game.served {
                                CoastResult(game: game)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .frame(minHeight: compact ? 142 : 170)
                                    .transition(.move(edge: .bottom).combined(with: .opacity))
                            } else {
                                CoastRack(game: game, compact: compact,
                                          slots: max(5, min(9, Int(proxy.size.width / 88))))
                                    .frame(height: compact ? 142 : 170)
                                    .transition(.opacity)
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .overlay { CoastReachOverlay(reach: game.reach, catalog: game.catalog, reduced: game.reduced) }
            .animation(game.reduced ? nil : .easeInOut(duration: 0.4), value: game.served)
        }
        .background {
            if game.usesPaper {
                counterTheme.paper.overlay {
                    Image(decorative: PaperGrain.image, scale: 2)
                        .resizable(resizingMode: .tile).blendMode(.multiply).opacity(0.09)
                }.ignoresSafeArea()
            } else { BarInk.forest.ignoresSafeArea() }
        }
        .foregroundStyle(counterTheme.ink)
        .environment(\.inkTheme, counterTheme)
        .buttonStyle(.plain)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .sheet(item: $game.sheet, onDismiss: {
            guard let id = nextCreation else { return }
            nextCreation = nil
            router.visitRecipeFromBar(id)
        }) { item in
            CoastSheet(game: game, page: item) { nextCreation = $0 }
                .dynamicTypeSize(size)
        }
    }

    private var counterTheme: InkTheme {
        game.usesPaper && !game.served ? theme : .day
    }

    @ViewBuilder private func wideBody(_ size: CGSize) -> some View {
        let right = min(size.width * 0.4, 505)
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                CoastStage(game: game, close: close, showingSlip: size.height >= 570)
                CoastGauge(game: game).frame(height: 57)
            }
            VStack(spacing: 0) {
                CoastLedger(game: game, compact: size.height < 570)
                if game.served { CoastResult(game: game).fixedSize(horizontal: false, vertical: true).frame(minHeight: size.height < 500 ? 142 : 185) }
                else {
                    CoastRack(game: game, compact: size.height < 560, slots: right < 311 ? 4 : 5)
                        .frame(height: size.height < 560 ? 142 : 170)
                }
            }
            .frame(width: right)
            .background(BarInk.ivory.opacity(0.91).ignoresSafeArea())
        }
    }

    private func backdrop(wide: Bool) -> some View {
        GeometryReader { proxy in
            ZStack {
                CoastArt(wide ? "coast" : (game.isNight ? "dusk" : "shore"))
                    .scaledToFill()
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .clipped()
                if game.isNight && wide { Color.indigo.opacity(0.14).blendMode(.multiply) }
                RadialGradient(colors: [BarInk.chalk.opacity(game.served ? 0.89 : 0.38), BarInk.chalk.opacity(game.served ? 0.74 : 0)],
                               center: .center, startRadius: 0, endRadius: proxy.size.height * 0.54)
            }
            .animation(game.reduced ? nil : .easeInOut(duration: 1.25), value: game.served)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

struct CoastStage: View {
    let game: CoastSession
    let close: () -> Void
    var showingSlip = false
    var paper = false
    var fromPan = false
    @State private var roomForFoam: Bool?
    @State private var lastAngle: Double?
    @State private var turns = 0.0
    @State private var path = 0.0
    @GestureState private var tracing = false
    @State private var triedShake = false

    var body: some View {
        GeometryReader { g in
            let h = g.size.height
            let w = g.size.width
            let small = h < 408
            let short = [.rocks, .margarita, .coupe, .martini, .nickAndNora, .shot].contains(game.cup.glass)
            let regularScene = min(w * (short ? 0.925 : 1.095), max(1, h - 4) * (short ? 0.71 : 0.77))
            // Reserve space for the straw before the first pour, so the camera
            // stays in the same place when the foam reaches the rim.
            // A letter has three wishes below the portrait. Leave a strip of
            // paper above a tall mint sprig, even before it has been placed.
            let wishes = game.letter != nil
            let title = wishes ? (small ? 145.0 : 178.0) : (small ? 121.0 : 154.0)
            let header = title + (UIDevice.current.userInterfaceIdiom == .pad ? 25 : 0)
            let reserved = (roomForFoam ?? game.needsCrownSpace) ? 1.115 : (wishes ? 0.96 : 0)
            let scene = paper ? paperScene(width: w, height: h, short: short)
                : (reserved > 0 ? min(regularScene, max(1, h - header) / reserved) : regularScene)
            let y = paper ? max(1, h - scene * 0.61 - 6) : h - scene * 0.566 - (small ? 10 : 15)
            let plate = paper ? game.referencePlate ?? game.finishedPlate : nil
            ZStack(alignment: .top) {
                if paper, let wash = PaperWash(rawValue: game.wash), wash != .plain {
                    wash.disc.frame(width: scene * 0.86, height: scene * 0.86)
                        .position(x: w / 2, y: h * 0.5)
                }
                artwork
                    .frame(width: max(w, scene), height: scene * 4 / 3)
                    .anchorPreference(key: PanAnchors.self, value: .bounds) { [".glass": $0] }
                    .opacity(plate == nil ? 1 : 0)
                    .animation(game.reduced ? nil : .easeOut(duration: plate == nil ? 0.12 : 0.52), value: plate)
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
                        game.reach.glassFrame = frame
                    }
                    .position(x: w / 2, y: y)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                if let plate {
                    let side = min(w * 0.90, h * 0.94)
                    CoastBloom(plate: plate, reduced: game.reduced)
                        .frame(width: side, height: side)
                        .position(x: w / 2, y: h - side * 0.45)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                        .id(plate)
                }
                Color.clear
                    .frame(width: w * 0.58, height: h * 0.56)
                    .contentShape(Rectangle())
                    .gesture(mixGesture(in: CGSize(width: w * 0.58, height: h * 0.56)))
                    .position(x: w / 2, y: h * (paper ? 0.59 : 0.71))
                    .accessibilityHidden(true)
                    .allowsHitTesting(!game.served && (game.cup.volume > 0 || game.prefersMuddler)
                                      && game.movie?.phase != .holding && !game.reduced)
                    .onChange(of: tracing) { _, active in
                        if !active {
                            if [.circling, .pressing, .shaking].contains(game.movie?.phase) { game.cancelGesture() }
                            triedShake = false
                            lastAngle = nil
                            path = 0
                            turns = 0
                        }
                    }
                if paper {
                    if !game.served {
                        let bounds = CGRect(x: (w - scene) / 2, y: y - scene * 2 / 3, width: scene, height: scene * 4 / 3)
                        CoastMargin(game: game, size: g.size, rim: AtelierFrame.rim(for: game.cup.glass, in: bounds))
                    }
                } else {
                    if !game.served {
                        tools(small: small)
                            .padding(.horizontal, max(8, w * 0.041))
                            .frame(width: w, height: h * 0.48)
                            .position(x: w / 2, y: h * 0.723)
                            .transition(.opacity)
                    }
                    VStack(spacing: small ? 0 : 7) {
                        topBar
                        if !small || game.served || game.visiting || game.letter != nil || game.isTrial || game.discovery != nil {
                            Group {
                                if game.finishedSet {
                                    CoastSignature(game: game, small: small)
                                } else if let letter = game.letter {
                                    CoastLetterView(game: game, letter: letter, small: small)
                                } else {
                                    CoastRequest(game: game, small: small, showingSlip: showingSlip)
                                }
                            }
                                .id(game.order?.id ?? game.letter?.id ?? "studio")
                                .opacity(hideRequest ? 0.0 : 1)
                                .allowsHitTesting(!hideRequest)
                                .animation(game.reduced ? nil : .easeInOut(duration: 0.2), value: hideRequest)
                        }
                    }
                    .padding(.top, UIDevice.current.userInterfaceIdiom == .pad ? 29 : 4)
                }
            }
            .frame(width: w, height: h)
            .clipped()
            .task(id: game.needsCrownSpace) {
                let wanted = game.needsCrownSpace
                if roomForFoam == nil || game.reduced || game.isTrial {
                    roomForFoam = wanted
                } else if let movie = game.movie, case .mix(.shake) = movie.move, wanted {
                    // In freestyle we only learn about the tall head after shaking.
                    // Reframe while the shaker exits, before the serving glass returns.
                    let remaining = movie.shakeTransfer - (CoastSession.now - movie.start)
                    if remaining > 0 { try? await Task.sleep(for: .seconds(remaining)) }
                    guard !Task.isCancelled else { return }
                    roomForFoam = wanted
                } else {
                    withAnimation(.easeInOut(duration: 0.38)) { roomForFoam = wanted }
                }
            }
        }
    }

    /// Crop camera air rather than shrinking a low tumbler to the height
    /// of a tall drink. The projected lip stays inside the margin for a hand.
    private func paperScene(width: CGFloat, height: CGFloat, short: Bool) -> CGFloat {
        let reserved: CGFloat = game.served ? 94 : game.practice != nil ? 85 : 0
        let room = max(1, height - reserved)
        let rocks = game.cup.glass == .rocks
        let hasFoam = roomForFoam ?? game.needsCrownSpace
        let relativeHeight: CGFloat = hasFoam ? 0.83 : rocks ? 1.10 : short ? 0.95 : 0.91
        return min(width * (rocks ? 1.08 : short ? 0.94 : 1.10), room * relativeHeight)
    }

    private var hideRequest: Bool {
        guard !paper, !game.served else { return false }
        if game.reach.item != nil && !game.reach.returning { return true }
        guard let motion = game.movie, !game.reduced else { return false }
        switch motion.move {
        case .pour, .mix, .muddle, .garnish, .ice, .leaves, .sugar: return true
        default: return false
        }
    }

    private var artwork: some View {
        // Preserve the same Metal view from the first frame through the end of the wash.
        let hasStroke = fromPan && game.ribbonIngredient != nil
        return TimelineView(.animation(minimumInterval: 1 / 60, paused: game.movie == nil || game.shakerAtRest)) { _ in
            AtelierGlass(frame: paperFrame, fromPan: hasStroke)
        }
    }

    /// A dab seeps through the page as the glass fills. Use the existing
    /// pigment pass and let the final bloom continue from the wet edge.
    private var paperFrame: AtelierFrame {
        var frame = game.reach.preview ?? game.movie?.frame(at: CoastSession.now, catalog: game.catalog)
            ?? CoastMotion.still(game.cup, catalog: game.catalog, bloom: game.served ? 2.65 : nil)
        guard paper, frame.fill > 0 else { return frame }
        let damp = min(0.86, sqrt(frame.fill) * 1.52)
        frame.bloom = damp + (frame.bloom ?? 0) * (1 - damp / 2.5)
        return frame
    }

    private var topBar: some View {
        HStack(spacing: 3) {
            icon("chevron.backward", CoastOrder.tr("离开酒馆"), id: "close", action: close)
            icon(game.sound ? "speaker.wave.2" : "speaker.slash", CoastOrder.tr(game.sound ? "关闭声音" : "打开声音"), id: "sound") {
                game.sound.toggle()
            }
            Spacer(minLength: 0)
            Button { game.present(.guests) } label: {
                HStack(spacing: 5) {
                    Text(CoastOrder.tr(game.letter != nil ? "酒馆来信" : (game.visiting ? "海岸酒馆" : game.practice != nil ? "去试调" : "随心调"))).font(InkFont.headline(17))
                    Image(systemName: "chevron.down").font(.caption2.weight(.semibold))
                }
                .lineLimit(1).minimumScaleFactor(0.65)
                .foregroundStyle(BarInk.ivory)
                .padding(.horizontal, 15)
                .frame(minWidth: 95, minHeight: 35)
                .background(BarInk.forest, in: Capsule())
                .overlay(Capsule().inset(by: 2.2).stroke(BarInk.gilt.opacity(0.83), lineWidth: 0.7))
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .accessibilityIdentifier("bar.modes")
            Spacer(minLength: 0)
            icon("arrow.uturn.backward", CoastOrder.tr("撤销"), id: "undo", action: game.undo)
                .disabled(!game.canUndo || game.served)
                .opacity(game.canUndo && !game.served ? 1 : 0.66)
            icon("book.closed", CoastOrder.tr("杯中配方"), id: "ledger") { game.present(.formula) }
        }
        .shadow(color: .black.opacity(0.14), radius: 4, y: 2)
        .padding(.horizontal, 9)
    }

    private func icon(_ symbol: String, _ label: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .medium))
                .frame(width: 34, height: 34)
                .background(BarInk.ivory.opacity(0.98), in: Circle())
                .overlay(Circle().inset(by: 1.6).stroke(BarInk.brass, lineWidth: 0.75))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(label)
        .accessibilityIdentifier("bar." + id)
    }

    private func tools(small: Bool) -> some View {
        let ice = game.cup.hasIce
        let muddle = game.prefersMuddler
        let shouldShake = game.prefersShaker
        let edge: CGFloat = small ? 42 : 52
        return HStack(alignment: .bottom) {
            VStack(spacing: small ? 1 : 11) {
                tool("glass", label: "换杯", art: "obj3", edge: edge, lit: !game.draft.blind && game.service?.correction == .glass) { game.present(.glass) }
                let needsIce = game.hint?.key == "ice" || (!game.draft.blind && game.service?.correction == .ice)
                let removeIce = ice && (!needsIce || game.goalIce == .none)
                tool("ice", label: removeIce ? "去冰" : "加冰", art: "obj0", edge: edge, lit: needsIce) {
                    game.receive(.ice(removeIce ? .none : game.goalIce))
                }
                .disabled(!CoastCup.acceptsIce(game.cup.glass))
                .opacity(CoastCup.acceptsIce(game.cup.glass) ? 1 : 0.44)
            }
            Spacer()
            VStack(spacing: small ? 1 : 11) {
                tool("mix", label: muddle ? "捣压" : shouldShake ? "摇和" : "搅拌",
                     art: muddle ? "tool-muddler" : shouldShake ? "tool-shaker" : "obj1",
                     edge: edge, lit: muddle || ["stir", "shake"].contains(game.hint?.key ?? "")) {
                    if muddle { game.receive(.muddle) }
                    else { game.receive(.mix(shouldShake ? .shake : .stir)) }
                }
                .mixingOptions(game)
                tool("serve", label: "出杯", art: nil, edge: edge + 3, lit: game.ready) { game.serve() }
            }
        }
    }

    private func tool(_ id: String, label: String, art: String?, edge: CGFloat, lit: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 0) {
                ZStack {
                    Circle().fill(art == nil ? BarInk.forest : BarInk.chalk)
                    Circle().inset(by: 2.1).stroke(art == nil ? BarInk.gilt : BarInk.brass, lineWidth: 0.85)
                    if let art {
                        FolioPlate(art)
                            .environment(\.inkTheme, .day)
                            .padding(6)
                            .rotationEffect(.degrees(art == "tool-shaker" ? 19 : 0))
                    } else {
                        Image(systemName: "sparkles").font(.title3).foregroundStyle(BarInk.gilt)
                    }
                }
                .frame(width: edge, height: edge)
                .shadow(color: BarInk.brown.opacity(0.2), radius: 3, y: 2)
                .overlay {
                    if lit {
                        Circle().inset(by: -2).stroke(BarInk.brass, lineWidth: 2)
                        Image(systemName: "sparkle").font(.callout).foregroundStyle(BarInk.red)
                            .offset(x: edge * 0.39, y: -edge * 0.38)
                    }
                }
                Text(CoastOrder.tr(label)).font(InkFont.headline(13))
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .padding(.horizontal, 5).padding(.vertical, 1)
                    .background(BarInk.chalk.opacity(0.86), in: Capsule())
            }
            .frame(width: edge + 13)
            .contentShape(Rectangle())
        }
        .accessibilityIdentifier("bar." + id)
    }

    private func mixGesture(in size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 6)
            .updating($tracing) { _, active, _ in active = true }
            .onChanged { value in
                if game.prefersMuddler {
                    let distance = min(115, size.height * 0.46)
                    game.pressMint(depth: value.translation.height / max(52, distance))
                    return
                }
                if game.prefersShaker || game.movie?.phase == .shaking {
                    let movement = value.translation
                    guard !triedShake || game.movie?.phase == .shaking,
                          triedShake || hypot(movement.width, movement.height) >= 14 else { return }
                    triedShake = true
                    let span = min(100, max(75, size.width * 0.4))
                    game.shake(x: movement.width / span, y: movement.height / span)
                    return
                }
                let angle = atan2((value.location.y - size.height / 2) * 1.6, value.location.x - size.width / 2)
                if let lastAngle {
                    let change = angle - lastAngle
                    let delta = atan2(sin(change), cos(change)) / (2 * .pi)
                    turns += delta
                    path += abs(delta)
                    if path > 0.06 && !game.prefersShaker { game.circle(turns: turns) }
                }
                lastAngle = angle
            }
            .onEnded { _ in
                if game.movie?.phase == .pressing { game.liftMuddler() }
                else if game.movie?.phase == .shaking { game.finishShake() }
                else { game.finishCircle() }
                triedShake = false
                lastAngle = nil
                path = 0
                turns = 0
            }
    }
}
