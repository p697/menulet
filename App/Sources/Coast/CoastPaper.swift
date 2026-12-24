import Catalog
import Engine
import Ink
import SwiftUI

extension BarInk {
    static let paper = Color(hex: "#FAF7EE")
}

enum PaperWash: Int, CaseIterable {
    case plain, mist, dusk, moss, lilac
    var label: String { CoastOrder.tr(["素纸", "雾蓝", "晚霞", "青苔", "紫藤"][rawValue]) }
    var disc: some View {
        let color = Color(hex: ["#FAF7EE", "#A6C9D3", "#EFAC85", "#A6BB8C", "#BDA6CD"][rawValue])
        return GeometryReader { area in
            Circle().fill(RadialGradient(colors: [color.opacity(0.24), color.opacity(0.48), color.opacity(0.28), .clear],
                                         center: .center, startRadius: 0, endRadius: area.size.width / 2))
        }
    }
}

struct PaperLessons: View {
    let game: CoastSession
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                if game.canRemix {
                    Button {
                        game.setGuidance(game.practice == nil)
                        dismiss()
                    } label: {
                        Label(game.practice == nil ? CoastOrder.tr("继续教程") + " · " + game.title : CoastOrder.tr("关闭教程，保留这杯"),
                              systemImage: game.practice == nil ? "book" : "pause")
                            .frame(maxWidth: .infinity, minHeight: 52)
                    }
                    .accessibilityIdentifier("bar.guide.toggle")
                    if game.practice != nil {
                        Button(CoastOrder.tr("带入成杯")) { game.togglePractice(); dismiss() }.accessibilityIdentifier("bar.togglePractice")
                            .frame(minHeight: 44)
                    }
                    Button(CoastOrder.tr("回到随心调")) { game.freestyle(); dismiss() }
                        .frame(minHeight: 44)
                    Divider()
                }
                ForEach(["negroni", "tequila_sunrise", "gin_tonic"], id: \.self) { id in
                    if let recipe = game.catalog.recipe(id) {
                        Button { game.startLesson(recipe); dismiss() } label: {
                            HStack(spacing: 18) {
                                FolioPlate(id).frame(width: 86, height: 106)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(recipe.name).font(InkFont.title(21))
                                    if recipe.name != recipe.nameEn {
                                        Text(recipe.nameEn).font(InkFont.english(19)).foregroundStyle(BarInk.brown)
                                    }
                                }
                                Spacer()
                                Image(systemName: "arrow.forward")
                            }
                            .padding(.vertical, 8)
                            .contentShape(Rectangle())
                        }
                        .accessibilityIdentifier("bar.lesson." + id)
                        Divider()
                    }
                }
            }
            .font(InkFont.item(17)).buttonStyle(.plain).padding(.horizontal, 22)
        }
    }
}

struct PaperCounter: View {
    let game: CoastSession
    let close: () -> Void
    let wide: Bool
    let compact: Bool
    /// iPhone Duo: the glass on one side of the fold, everything the hands reach for on the other.
    var fold = PaperFold()
    var record: (() -> Void)? = nil
    @State private var tools = false
    @State private var early = false

    var body: some View {
        VStack(spacing: fold.bend.map { $0.upperBound - $0.lowerBound } ?? 0) {
            VStack(spacing: 0) {
                header
                if wide {
                    HStack(spacing: fold.span.map { $0.upperBound - $0.lowerBound } ?? 8) {
                        CoastStage(game: game, close: close, paper: true).frame(width: fold.span?.lowerBound)
                        if fold.span == nil {
                            ScrollView { workbench }.containerRelativeFrame(.horizontal) { size, _ in size * 0.47 }
                        } else {
                            // The counter fills its page: ingredients at the thumb, the words above them.
                            ViewThatFits(in: .vertical) {
                                VStack(spacing: 0) {
                                    guidance
                                    if game.served { Spacer(minLength: 0) }
                                    footer.padding(.top, 24).padding(.bottom, 12)
                                }
                                ScrollView { workbench }
                            }
                        }
                    }
                } else {
                    CoastStage(game: game, close: close, paper: true)
                        .overlay(alignment: .top) { guidance }
                }
            }
            .frame(height: fold.bend?.lowerBound)
            if !wide {
                footer.frame(maxHeight: fold.bend == nil ? nil : .infinity)
            }
        }
        .frame(maxWidth: wide || fold.bend != nil ? .infinity : 620)
        .paperGutter()
        .environment(\.paperFold, fold)
        .font(InkFont.item(16))
        .onAppear {
            game.page = game.page * game.traySize / 4
            game.traySize = 4
        }
        .onChange(of: game.practice != nil) { tools = false }
        .confirmationDialog(CoastOrder.tr("关闭教程，保留这杯"), isPresented: $early, titleVisibility: .visible) {
            Button(CoastOrder.tr("出杯")) { game.setGuidance(false); game.serve() }
        }
    }

    /// With a whole page of an open iPhone Duo to themselves, the bottles stand taller and further apart.
    private var roomy: Bool { fold != PaperFold() }

    private var workbench: some View {
        VStack(spacing: 0) { guidance; footer }
    }

    private var header: some View {
        HStack(spacing: 1) {
            Button(action: close) { Image(systemName: "arrow.backward").frame(width: 44, height: 44) }
                .accessibilityLabel(CoastOrder.tr("离开酒馆")).accessibilityIdentifier("bar.close")
            if game.writing {
                Text(L10n.tr("写配方")).font(InkFont.title(22))
            }
            Spacer()
            if !game.served {
                if !game.writing {
                Button { game.present(.lessons) } label: {
                    Label(CoastOrder.tr(game.practice == nil ? "教程" : "教程中"), systemImage: "book")
                        .foregroundStyle(game.practice == nil ? BarInk.dark : BarInk.red)
                        .frame(minHeight: 44).padding(.horizontal, 6)
                }.accessibilityIdentifier("bar.lessons")
                }
                Button(action: game.undo) { Image(systemName: "arrow.uturn.backward").frame(width: 44, height: 44) }
                    .disabled(!game.canUndo).opacity(game.canUndo ? 1 : 0.27)
                    .accessibilityLabel(CoastOrder.tr("撤销")).accessibilityIdentifier("bar.undo")
            }
            PaperMenu {
                Group {
                    Text(CoastOrder.tr("更换背景")).font(InkFont.caption(14)).foregroundStyle(BarInk.brown).padding(.top, 12)
                    ForEach(PaperWash.allCases, id: \.rawValue) { wash in
                        Button { game.wash = wash.rawValue } label: {
                            if game.wash == wash.rawValue { Label(wash.label, systemImage: "checkmark") }
                            else { Text(wash.label) }
                        }
                    }
                }
                Button(CoastOrder.tr(game.sound ? "关闭声音" : "打开声音")) { game.sound.toggle() }
                if !game.writing {
                    Button(CoastOrder.tr("海岸酒馆")) { game.present(.guests) }
                    Button(CoastOrder.tr("试调册")) { game.present(.passport) }
                }
                if !game.served {
                    Button(CoastOrder.tr("清空酒杯"), role: .destructive) { game.receive(.empty) }
                }
            } label: { Image(systemName: "ellipsis").frame(width: 44, height: 44) }
            .accessibilityLabel(L10n.tr("更多")).accessibilityIdentifier("bar.modes")
        }.padding(.horizontal, 10)
    }

    @ViewBuilder private var guidance: some View {
        if game.served {
            CoastRequest(game: game, small: compact).padding(.horizontal, 18)
        } else if let service = game.service {
            let count = game.goalSteps.count
            let gauge = CoastGauge(game: game)
            VStack(spacing: 0) {
                Button { game.present(.formula) } label: {
                    HStack {
                        Text(game.title)
                        Image(systemName: "chevron.down").font(.caption2)
                        Spacer()
                        Text("\(min(count, service.completed + 1))/\(count)").font(InkFont.hand(21)).foregroundStyle(BarInk.red)
                    }
                    .foregroundStyle(BarInk.brown).frame(minHeight: 30).contentShape(Rectangle())
                }
                Button(action: gauge.perform) {
                    HStack {
                        Text(gauge.instruction).font(InkFont.item(compact ? 16 : 19)).lineLimit(2).minimumScaleFactor(0.72)
                        Spacer()
                        Image(systemName: "arrow.forward").foregroundStyle(BarInk.red)
                    }
                    .frame(minHeight: compact ? 35 : 44).contentShape(Rectangle())
                }.accessibilityIdentifier("bar.gauge")
                HStack(spacing: 4) {
                    ForEach(0..<count, id: \.self) { i in
                        Rectangle().fill(i < service.completed ? BarInk.forest : i == service.completed ? BarInk.red : BarInk.dark.opacity(0.15))
                    }
                }.frame(height: 2)
            }
            .background(BarInk.paper).padding(.horizontal, 22)
        } else if let notice = game.notice {
            Text(notice).font(InkFont.item(16)).foregroundStyle(BarInk.red).padding(.horizontal, 20)

        }
    }

    @ViewBuilder private var footer: some View {
        if game.served {
            CoastResult(game: game)
        } else {
            VStack(spacing: compact ? 0 : roomy ? 14 : 6) {
                HStack(spacing: roomy ? 28 : 14) {
                    glass
                    Divider().frame(height: 14)
                    ice
                    Divider().frame(height: 14)
                    mix
                }.frame(height: 44)
                PaperContents(game: game)
                if roomy { Spacer(minLength: 0) }
                shelf
                if roomy { Spacer(minLength: 0) }
                navigation
            }.padding(.horizontal, compact ? 12 : 20).padding(.bottom, 5)
        }
    }

    private var glass: some View {
        Button { game.present(.glass) } label: {
            tool(game.cup.glass.name, "chevron.down")
        }.accessibilityIdentifier("bar.glass")
    }
    private var ice: some View {
        let needs = game.hint?.key == "ice" || game.service?.correction == .ice
        let remove = game.cup.hasIce && (!needs || game.goalIce == .none)
        let enabled = CoastCup.acceptsIce(game.cup.glass)
        return Button { game.receive(.ice(remove ? .none : game.goalIce)) } label: {
            tool(CoastOrder.tr(remove ? "去冰" : "加冰"), "cube")
        }.foregroundStyle(needs ? BarInk.red : BarInk.dark).disabled(!enabled).opacity(enabled ? 1 : 0.32)
            .accessibilityIdentifier("bar.ice")
    }
    private var mix: some View {
        let press = game.prefersMuddler
        let shake = game.prefersShaker
        let enabled = press || game.cup.volume > 0
        return Button {
            if press { game.receive(.muddle) } else { game.receive(.mix(shake ? .shake : .stir)) }
        } label: {
            tool(L10n.tr(press ? "捣压" : shake ? "摇和" : "搅拌"), "spoon")
        }
        .foregroundStyle(["muddle", "shake", "stir"].contains(game.hint?.key ?? "") ? BarInk.red : BarInk.dark)
        .mixingOptions(game)
        .disabled(!enabled).opacity(enabled ? 1 : 0.32).accessibilityIdentifier("bar.mix")
    }
    private func tool(_ name: String, _ icon: String) -> some View {
        HStack(spacing: 5) {
            if icon == "spoon" {
                Canvas { context, _ in
                    var spoon = Path(ellipseIn: CGRect(x: 1, y: 10, width: 3.5, height: 6))
                    spoon.move(to: CGPoint(x: 2.75, y: 10))
                    spoon.addLine(to: CGPoint(x: 2.75, y: 0))
                    context.stroke(spoon, with: .foreground, lineWidth: 1.1)
                }.frame(width: 6, height: 16).rotationEffect(.degrees(36)).padding(.horizontal, 4)
            } else if icon != "chevron.down" { Image(systemName: icon).font(.system(size: 15)) }
            Text(name).lineLimit(1).minimumScaleFactor(0.65)
            if icon == "chevron.down" { Image(systemName: icon).font(.caption2) }
        }.frame(minHeight: 44).contentShape(Rectangle())
    }

    private var shelf: some View {
        let (pages, page, visible) = game.shelfPage(slots: 4)
        return HStack(spacing: 0) {
            if tools {
                toolItem("obj3", "换杯") { game.present(.glass) }
                toolItem("obj0", game.cup.hasIce ? "去冰" : "加冰") { game.receive(.ice(game.cup.hasIce ? .none : game.goalIce)) }
                toolItem("tool-shaker", "摇和") { game.receive(.mix(.shake)) }
                toolItem("tool-orangeWheel", "装饰") { game.selectShelf(.garnish); tools = false }
            } else {
                ForEach(visible) { item in
                    CoastObject(game: game, item: item, pages: pages, compact: compact, roomy: roomy)
                }
                ForEach(0..<(4 - visible.count), id: \.self) { _ in Color.clear.frame(maxWidth: .infinity) }
            }
        }
        .frame(height: compact ? 96 : roomy ? 194 : 124)
        .overlay(alignment: .bottom) {
            if !tools && pages > 1 {
                Capsule().fill(BarInk.dark.opacity(0.13)).frame(width: 44, height: 2)
                    .overlay(alignment: .leading) {
                        Capsule().fill(BarInk.forest).frame(width: 44 / CGFloat(pages))
                            .offset(x: CGFloat(page) * 44 / CGFloat(pages))
                    }
            }
        }
    }
    private func toolItem(_ art: String, _ key: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 0) {
                FolioPlate(art).frame(height: compact ? 66 : roomy ? 150 : 94)
                Text(CoastOrder.tr(key)).font(InkFont.item(14)).frame(height: 30)
            }.frame(maxWidth: .infinity)
        }
    }

    private var navigation: some View {
        HStack(spacing: 0) {
            PaperMenu(CoastOrder.tr("原料")) {
                Button(CoastOrder.tr("找原料")) { tools = false; game.present(.palette) }.accessibilityIdentifier("bar.search")
                ForEach(CoastSession.Shelf.allCases, id: \.self) { shelf in
                    if shelf == .tray || game.palette.shelves[shelf]?.isEmpty == false {
                        Button(shelf.label) { tools = false; game.selectShelf(shelf) }
                    }
                }
            } label: {
                HStack(spacing: 5) {
                    Text(game.shelf == .tray ? CoastOrder.tr("原料") : game.shelf.label)
                    Image(systemName: "chevron.down").font(.caption2)
                }.frame(minHeight: 46)
                    .overlay(alignment: .bottom) { if !tools { underline } }
            }
            .accessibilityIdentifier("bar.ingredients")
            Spacer(minLength: 4)
            Button(CoastOrder.tr("器具")) { tools.toggle() }
                .frame(minHeight: 46).overlay(alignment: .bottom) { if tools { underline } }
            Spacer(minLength: 4)
            Button(L10n.tr("配方")) { game.present(.formula) }.frame(minHeight: 46).accessibilityIdentifier("bar.ledger")
            Spacer(minLength: 8)
            Button {
                if let record { record() }
                else if game.practice != nil && !game.ready { early = true } else { game.serve() }
            } label: {
                HStack { Text(game.writing ? L10n.tr("下一步") : CoastOrder.tr("出杯")); Image(systemName: "arrow.forward") }
                    .frame(minWidth: 84, minHeight: 46).padding(.horizontal, compact ? 6 : 13)
                    .foregroundStyle(BarInk.paper).background(BarInk.forest, in: RoundedRectangle(cornerRadius: 7))
            }
            .disabled(game.writing ? game.movie != nil : game.cup.volume <= 0)
            .opacity((game.writing ? game.movie == nil : game.cup.volume > 0) ? 1 : 0.35)
            .accessibilityIdentifier(game.writing ? "recipe.record" : "bar.serve")
        }.lineLimit(1).minimumScaleFactor(0.68)
    }
    private var underline: some View { Rectangle().fill(BarInk.forest).frame(height: 1) }
}

/// Only the two readings follow the pour clock. The rest of the counter stays still.
private struct PourReading<Content: View>: View {
    let game: CoastSession
    @ViewBuilder let content: (CoastCup, IngredientID?, Double) -> Content

    var body: some View {
        if let motion = game.movie, case let .pour(id, _) = motion.move {
            TimelineView(.animation(minimumInterval: 1 / 24)) { _ in
                content(motion.before, id, motion.amount(at: max(0, CoastSession.now - motion.start)))
            }
        } else {
            content(game.cup, nil, 0)
        }
    }
}

struct PaperLevel: View {
    let game: CoastSession
    let scene: CGFloat
    let originY: CGFloat
    let width: CGFloat

    var body: some View {
        PourReading(game: game) { cup, id, addition in
            let ml = cup.volume + addition
            if ml > 0 {
                let point = surface(cup, ml: ml)
                VStack(spacing: 0) {
                    if let id {
                        Text("+" + CoastVolume.label(addition, id: id, live: true) + " ").font(InkFont.hand(17))
                            .foregroundStyle(BarInk.brown).accessibilityIdentifier("bar.pouring")
                    }
                    // The handwriting leans past its own width; the space keeps its last stroke from being cut off.
                    Text(CoastVolume.live(ml) + " ").font(InkFont.hand(23))
                        .accessibilityLabel(CoastVolume.live(ml)).accessibilityIdentifier("bar.total")
                    Path { p in
                        p.move(to: CGPoint(x: 42, y: 1))
                        p.addQuadCurve(to: CGPoint(x: 2, y: 15), control: CGPoint(x: 36, y: 14))
                        p.move(to: CGPoint(x: 9, y: 10))
                        p.addLine(to: CGPoint(x: 2, y: 15))
                        p.addLine(to: CGPoint(x: 10, y: 19))
                    }.stroke(lineWidth: 1.1).frame(width: 52, height: 20)
                }
                .foregroundStyle(BarInk.red).lineLimit(1).minimumScaleFactor(0.66)
                .frame(width: 74, height: 80, alignment: .bottom)
                .rotationEffect(.degrees(-5))
                .position(x: point.x, y: point.y - 35)
            }
        }.allowsHitTesting(false)
    }
    // Project through the same fixed camera as the rim hit target. The arrow
    // marks the resting surface, ignoring individual ripples and tilted ice.
    private func surface(_ cup: CoastCup, ml: Double) -> CGPoint {
        let vessel = AtelierVessel(cup.glass)
        let rig = vessel.rig
        var state = AtelierUniforms(vessel: vessel)
        state.interactive = true
        state.ice = cup.ice
        state.volume = Float(min(1, ml / cup.capacity))
        state.fill = vessel == .coupe ? 0.89 : 0.94
        let v = state.volume
        let fraction: Float
        switch vessel {
        case .wine: fraction = 0.92 * pow(v, 0.78)
        case .martini: fraction = 0.934 * pow(v, 0.368)
        case .coupe: fraction = state.fill * pow(v, 0.58) + 0.047 * v
        case .nickAndNora: fraction = state.fill * pow(v, 0.71)
        case .margarita: fraction = 0.925 * pow(v, 0.41)
        default: fraction = state.fill * v
        }
        let level = cup.hasIce ? AtelierIce.occupied(state, filled: fraction, entry: 1) : fraction
        let height = vessel == .flute ? state.fluteSurface : rig.bottom + (rig.rim - rig.bottom) * level
        let camera = vessel.camera()
        let slope = camera.z
        let dy = height - camera.y
        let distance = 14 * (1 + slope * slope) - slope * dy
        let scale = scene * 14 / CGFloat(camera.x)
        let x = width / 2 + scale * CGFloat(rig.outer * sqrt(1 + slope * slope) / distance)
        return CGPoint(x: min(width - 39, x + 30), y: originY - scale * CGFloat(dy / distance))
    }
}

private struct PaperContents: View {
    let game: CoastSession

    var body: some View {
        Button { game.present(.formula) } label: {
            HStack(spacing: 12) {
                Text(CoastOrder.tr("杯中")).foregroundStyle(BarInk.brown)
                PourReading(game: game) { cup, id, addition in
                    summary(cup, id, addition)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .lineLimit(2).minimumScaleFactor(0.85).multilineTextAlignment(.leading)
                }
                Image(systemName: "chevron.forward").font(.caption)
            }
            .font(InkFont.item(14)).frame(height: 60).contentShape(Rectangle())
            .overlay(alignment: .top) { rule }.overlay(alignment: .bottom) { rule }
        }.accessibilityIdentifier("bar.contents")
    }

    /// Drawn rather than a `Divider`, which stands upright beside the glass in the wide layout.
    private var rule: some View { Rectangle().fill(BarInk.dark.opacity(0.16)).frame(height: 0.5) }

    private func summary(_ cup: CoastCup, _ id: IngredientID?, _ addition: Double) -> Text {
        var result = AttributedString()
        func add(_ name: String, _ amount: String = "") {
            if !result.characters.isEmpty { result.append(AttributedString("  ")) }
            result.append(AttributedString(name))
            if !amount.isEmpty {
                var number = AttributedString(" " + amount + " ")
                number.foregroundColor = BarInk.red
                number.font = InkFont.hand(18)
                result.append(number)
            }
        }
        if cup.hasIce { add(cup.ice.name) }
        if let mint = cup.mint { add(CoastOrder.tr("薄荷叶"), Serving.text(for: .init(Double(mint.leaves), .leaf))) }
        if let sugar = cup.sugar, let item = CoastPalette.Item.solid(sugar.key) {
            add(item.label(game.catalog), Serving.text(for: sugar.amount))
        }
        for row in cup.measures {
            let live = row.id == id
            add(game.catalog[row.id]?.name ?? "", CoastVolume.label(row.ml + (live ? addition : 0), id: row.id, live: live))
        }
        if let id, cup.amount(id) == 0, addition > 0 {
            add(game.catalog[id]?.name ?? "", CoastVolume.label(addition, id: id, live: true))
        }
        for garnish in cup.garnishes { add(garnish.name) }
        if result.characters.isEmpty { add(CoastOrder.tr("轻点自动倒入，按住控制分量")) }
        return Text(result)
    }
}

/// The usual technique stays a single tap. A hold offers both techniques,
/// with the same choices available to VoiceOver without a timed gesture.
private struct MixingOptions: ViewModifier {
    let game: CoastSession
    @State private var showing = false

    func body(content: Content) -> some View {
        content
            .highPriorityGesture(LongPressGesture().onEnded { _ in showing = true })
            .accessibilityAction(named: Text(L10n.tr("搅拌"))) { game.receive(.mix(.stir)) }
            .accessibilityAction(named: Text(L10n.tr("摇和"))) { game.receive(.mix(.shake)) }
            .sheet(isPresented: $showing) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(L10n.tr("调法")).font(InkFont.title(22))
                        Spacer()
                        InkCloseButton { showing = false }
                    }
                    Divider()
                    Button(L10n.tr("搅拌")) { showing = false; game.receive(.mix(.stir)) }
                        .buttonStyle(.inkQuiet)
                    Button(L10n.tr("摇和")) { showing = false; game.receive(.mix(.shake)) }
                        .buttonStyle(.inkQuiet)
                }
                .padding(22)
                .presentationDetents([.height(224)])
                .presentationBackground { PaperBackground() }
            }
    }
}

extension View {
    func mixingOptions(_ game: CoastSession) -> some View { modifier(MixingOptions(game: game)) }
}
