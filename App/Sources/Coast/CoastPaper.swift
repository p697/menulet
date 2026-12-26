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
                }
                if game.isTrial {
                    Button(CoastOrder.tr("回到随心调")) { game.freestyle(); dismiss() }
                        .frame(minHeight: 44)
                    Divider()
                }
                ForEach(game.recoverableTrials, id: \.template) { draft in
                    if let id = draft.template {
                        Button { game.recoverTrial(id); dismiss() } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "arrow.counterclockwise")
                                Text(CoastOrder.tr("继续调"))
                                Text(verbatim: draft.pendingTitle ?? draft.name).lineLimit(1)
                                Spacer()
                                Text(CoastVolume.live(draft.cup.volume)).font(InkFont.hand(19))
                            }
                            .frame(minHeight: 52).contentShape(Rectangle())
                        }
                        .accessibilityIdentifier("bar.recover." + id)
                        Divider()
                    }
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
    @Environment(\.inkTheme) private var theme
    @State private var early = false
    @State private var discarding = false

    var body: some View {
        VStack(spacing: fold.bend.map { $0.upperBound - $0.lowerBound } ?? 0) {
            VStack(spacing: 0) {
                header
                if wide {
                    HStack(spacing: fold.span.map { $0.upperBound - $0.lowerBound } ?? 8) {
                        CoastStage(game: game, close: close, paper: true, fromPan: fold.span == nil && !compact)
                            .frame(width: fold.span?.lowerBound)
                        if fold.span == nil {
                            workbench.containerRelativeFrame(.horizontal) { size, _ in size * 0.47 }
                        } else { workbench }
                    }
                } else {
                    CoastStage(game: game, close: close, paper: true, fromPan: fold.bend == nil)
                        .overlay(alignment: .top) { guidance }
                }
            }
            .frame(height: fold.bend?.lowerBound)
            if !wide {
                footer().frame(maxHeight: fold.bend == nil ? nil : .infinity)
            }
        }
        .frame(maxWidth: wide || fold.bend != nil ? .infinity : 620)
        .paperGutter()
        .environment(\.paperFold, fold)
        .font(InkFont.item(16))
        .overlayPreferenceValue(PanAnchors.self) { anchors in
            if fold.span == nil && fold.bend == nil && (!wide || !compact) && !game.reduced {
                CoastRibbon(game: game, anchors: anchors)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .confirmationDialog(CoastOrder.tr("关闭教程，保留这杯"), isPresented: $early, titleVisibility: .visible) {
            Button(CoastOrder.tr("出杯")) { game.setGuidance(false); game.serve() }
        }
    }

    private var workbench: some View {
        GeometryReader { area in
            let available = area.size.height - (game.practice == nil ? 0 : 88)
            let shortTray = game.isTrial && game.shelf == .tray
            let rows = compact || shortTray ? 2 : min(5, max(2, Int((available - 172) / 94)))
            // The expanded palette follows the available page, including
            // split-screen and a fold. Keep the controls by the bowl.
            ViewThatFits(in: .vertical) {
                VStack(spacing: 0) {
                    guidance
                    Spacer(minLength: 10)
                    footer(rows: rows)
                    Spacer(minLength: 12)
                        .frame(maxHeight: area.size.height * 0.12)
                }
                ScrollView { VStack(spacing: 10) { guidance; footer() } }
            }
            .frame(width: area.size.width, height: area.size.height)
        }
    }

    private var header: some View {
        HStack(spacing: 1) {
            Button(action: close) { Image(systemName: "arrow.backward").frame(width: 44, height: 44) }
                .accessibilityLabel(L10n.tr("返回")).accessibilityIdentifier("bar.close")
            if game.writing {
                Text(L10n.tr("写配方")).font(InkFont.title(19)).lineLimit(1).minimumScaleFactor(0.78)
            } else if !game.served {
                Button { game.present(.lessons) } label: {
                    Image(systemName: "book")
                        .foregroundStyle(game.practice == nil ? theme.inkSoft : theme.accent)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel(CoastOrder.tr(game.practice == nil ? "教程" : "教程中"))
                .accessibilityIdentifier("bar.lessons")
            }
            Spacer(minLength: 0)
            if !game.served {
                shelf
                if game.writing || game.cup.volume > 0 || game.practice != nil {
                    finish
                }
            }
            PaperMenu {
                Group {
                    Text(CoastOrder.tr("更换背景")).font(InkFont.caption(14)).foregroundStyle(theme.inkSoft).padding(.top, 12)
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
                    if game.canUndo {
                        Button(action: game.undo) {
                            Label(CoastOrder.tr("撤销"), systemImage: "arrow.uturn.backward")
                        }
                        .accessibilityIdentifier("bar.menu.undo")
                    }
                    Button(CoastOrder.tr("换杯")) { game.present(.glass) }
                    Button(CoastOrder.tr("清空酒杯"), role: .destructive) { game.clearGlass() }
                }
            } label: { Image(systemName: "ellipsis").frame(width: 44, height: 44) }
            .accessibilityLabel(L10n.tr("更多")).accessibilityIdentifier("bar.modes")
        }.padding(.horizontal, 10)
    }

    @ViewBuilder private var guidance: some View {
        if game.served {
            CoastRequest(game: game, small: compact).padding(.horizontal, 18)
        } else if game.isTrial, game.pendingTrial != nil {
            VStack(spacing: 3) {
                Text(L10n.tr("试调草稿已满，请先保存或清空一杯"))
                    .font(InkFont.item(16)).multilineTextAlignment(.center)
                Button { discarding = true } label: {
                    Text(CoastOrder.tr("清空酒杯") + " · " + game.title)
                        .foregroundStyle(theme.accent).lineLimit(1).frame(minHeight: 44)
                }
                .confirmationDialog(game.title, isPresented: $discarding, titleVisibility: .visible) {
                    Button(CoastOrder.tr("清空酒杯"), role: .destructive) { game.clearGlass() }
                }
            }.padding(.horizontal, 18)
        } else if let service = game.service {
            let count = game.goalSteps.count
            let gauge = CoastGauge(game: game)
            VStack(spacing: 0) {
                Button { game.present(.formula) } label: {
                    HStack {
                        Text(game.title)
                        Image(systemName: "chevron.down").font(.caption2)
                        Spacer()
                        Text("\(min(count, service.completed + 1))/\(count)").font(InkFont.hand(21)).handRoom().foregroundStyle(theme.accent)
                    }
                    .foregroundStyle(theme.inkSoft).frame(minHeight: 38).contentShape(Rectangle())
                }
                Button(action: gauge.perform) {
                    HStack {
                        Text(gauge.instruction).font(InkFont.item(compact ? 16 : 19)).lineLimit(2).minimumScaleFactor(0.72)
                        Spacer()
                        Image(systemName: "arrow.forward").foregroundStyle(theme.accent)
                    }
                    .frame(minHeight: compact ? 35 : 44).contentShape(Rectangle())
                }.accessibilityIdentifier("bar.gauge")
                HStack(spacing: 4) {
                    ForEach(0..<count, id: \.self) { i in
                        Rectangle().fill(i < service.completed ? theme.ink : i == service.completed ? theme.accent : theme.ink.opacity(0.15))
                    }
                }.frame(height: 2)
            }
            .background(theme.paper).padding(.horizontal, 22)
        } else if let notice = game.notice {
            Text(notice).font(InkFont.item(16)).foregroundStyle(theme.accent).padding(.horizontal, 20)

        }
    }

    @ViewBuilder private func footer(rows: Int = 2) -> some View {
        if game.served {
            CoastResult(game: game)
        } else {
            VStack(spacing: 0) {
                CoastTable(game: game, compact: compact)
                CoastPaintBox(game: game, compact: compact, roomy: wide && !compact, rows: rows)
            }
        }
    }

    private var shelf: some View {
        PaperMenu(CoastOrder.tr("原料")) {
            Button(CoastOrder.tr("找原料")) { game.present(.palette) }.accessibilityIdentifier("bar.search")
            ForEach(CoastSession.Shelf.allCases, id: \.self) { shelf in
                if shelf == .tray || game.palette.shelves[shelf]?.isEmpty == false {
                    Button(shelf.label) { game.selectShelf(shelf) }
                        .accessibilityAddTraits(shelf == game.shelf ? .isSelected : [])
                }
            }
        } label: {
            Image(systemName: "magnifyingglass")
                .frame(width: 44, height: 44)
        }
        .accessibilityLabel(CoastOrder.tr("原料"))
        .accessibilityValue(game.shelf.label)
        .accessibilityIdentifier("bar.ingredients")
    }

    private var finish: some View {
        let ready = game.writing ? game.movie == nil : game.cup.volume > 0
        return Button {
            if let record { record() }
            else if game.practice != nil && !game.ready { early = true } else { game.serve() }
        } label: {
            Text(game.writing ? L10n.tr("下一步") : CoastOrder.tr("出杯"))
                .font(InkFont.item(18)).lineLimit(1).minimumScaleFactor(0.72)
                .padding(.horizontal, 6)
                .frame(minWidth: 44, minHeight: 44)
                .overlay(alignment: .bottom) {
                    if ready { PaintStroke(RGB(hex: "#AE4028"), seed: 11).frame(height: 6).offset(y: -3) }
                }
                .contentShape(Rectangle())
        }
        .disabled(!ready)
        .accessibilityIdentifier(game.writing ? "recipe.record" : "bar.serve")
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
