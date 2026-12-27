import Catalog
import Engine
import Ink
import SwiftUI

/// Fixed column pairs keep the selected paint underneath the finger, including
/// when more ingredients are added to the glass. Only this page is decoded.
struct CoastPaintBox: View {
    let game: CoastSession
    let compact: Bool
    let roomy: Bool
    var rows = 2
    @Environment(\.inkTheme) private var theme

    private var panHeight: CGFloat { compact ? 61 : roomy ? 94 : 75 }

    var body: some View {
        GeometryReader { proxy in
            let cellWidth: CGFloat = roomy ? (L10n.isChinese ? 74 : 90) : (L10n.isChinese ? 56 : 74)
            let columns = max(3, min(9, Int(proxy.size.width / cellWidth)))
            let slots = rows * columns
            let selection = game.shelfPage(slots: slots)
            let items = Array(selection.visible)
            let width = proxy.size.width / CGFloat(columns)
            HStack(spacing: 0) {
                ForEach(0..<columns, id: \.self) { index in
                    VStack(spacing: 0) {
                        ForEach(0..<rows, id: \.self) { row in
                            // Hold the first two rows in the phone's order
                            // when unfolding. Extra space reveals more paint.
                            let cell = row < 2 ? index * 2 + row : row * columns + index
                            slot(items, index: cell, pages: selection.pages)
                        }
                    }
                    .frame(width: width)
                }
            }
            .frame(width: proxy.size.width, height: panHeight * CGFloat(rows))
            .id(game.shelf.rawValue + String(selection.page))
            .transition(.opacity)
            .animation(game.reduced ? nil : .easeOut(duration: 0.18), value: selection.page)
            .onChange(of: slots, initial: true) { _, count in
                guard game.traySize != count else { return }
                game.page = game.page * game.traySize / count
                game.traySize = count
            }
            .overlay(alignment: .bottom) {
                if selection.pages > 1 {
                    let tab = min(21, 96 / CGFloat(selection.pages))
                    let shift = (CGFloat(selection.page) - CGFloat(selection.pages - 1) / 2) * tab
                    Capsule().fill(theme.inkFaint.opacity(0.23))
                        .frame(width: tab * CGFloat(selection.pages), height: 2)
                        .overlay {
                            Capsule().fill(theme.inkSoft).frame(width: tab)
                                .offset(x: shift)
                                .animation(game.reduced ? nil : .easeOut(duration: 0.18), value: selection.page)
                        }
                        .offset(y: 6)
                        .accessibilityHidden(true)
                }
            }
        }
        .frame(height: panHeight * CGFloat(rows))
        .padding(.horizontal, compact ? 10 : 14)
        .padding(.bottom, 9)
    }

    @ViewBuilder private func slot(_ items: [CoastPalette.Item], index: Int, pages: Int) -> some View {
        if items.indices.contains(index) {
            let item = items[index]
            CoastObject(game: game, item: item, pages: pages, compact: compact, display: .pan, roomy: roomy)
                .id(item)
                .frame(height: panHeight)
        } else {
            Color.clear.frame(height: panHeight)
        }
    }
}

struct CoastPan: View {
    let game: CoastSession
    let item: CoastPalette.Item
    let compact: Bool
    let roomy: Bool
    let touched: Bool
    let placed: Bool
    @Environment(\.inkTheme) private var theme

    private var active: Bool {
        if case let .pour(id, _) = game.movie?.move { return id.rawValue == item.id }
        return false
    }

    var body: some View {
        let hint = game.hint?.key == item.id || game.discovery?.addition?.id.rawValue == item.id
        let label = game.catalog[IngredientID(item.id)]?.panName ?? item.label(game.catalog)
        let short = L10n.isChinese && label.count <= 5
        let height: CGFloat = compact ? (short ? 43 : 34) : roomy ? (short ? 68 : 56) : (short ? 54 : 44)
        VStack(spacing: 0) {
            Group {
                if case let .drink(id) = item, let ingredient = game.catalog[id] {
                    PaintPan(ingredient, wet: touched || active || game.cup.amount(id) > 0)
                        .aspectRatio(58.0 / 54.0, contentMode: .fit)
                        .anchorPreference(key: PanAnchors.self, value: .bounds) { [id.rawValue: $0] }
                } else {
                    CoastIngredientArt(item: item, catalog: game.catalog)
                        .opacity(placed ? 0.34 : 1)
                }
            }
            .frame(height: height)
            .scaleEffect(touched && !game.reduced ? 0.94 : 1)
            .offset(y: touched && !game.reduced ? 1.5 : 0)
            .animation(game.reduced ? nil : .spring(duration: 0.22), value: touched)
            Text(verbatim: label)
                .multilineTextAlignment(.center)
                .font(InkFont.item(roomy ? 15 : short ? 13 : 12))
                .lineLimit(short ? 1 : 2).minimumScaleFactor(0.78)
                .allowsTightening(true)
                .foregroundStyle(hint ? theme.accent : theme.ink)
                .padding(.horizontal, 2)
                .frame(height: roomy ? (short ? 20 : 32) : (short ? 17 : 27), alignment: .top)
                .overlay(alignment: .bottom) {
                    if hint { PaintStroke(RGB(hex: "#AE4028"), seed: 4).frame(width: 24, height: 3) }
                }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .opacity(game.reach.item == item ? 0.28 : 1)
    }
}

extension CoastPalette.Item {
    var angle: Double {
        switch self {
        case .ice: -7
        case .garnish(.lemonWheel): -16
        case .garnish(.limeWedge): -24
        case .garnish(.cherry): 6
        case .garnish(.orangeSlice): 12
        case .garnish(.mint): -14
        default: 0
        }
    }
}

/// The fruit and ice lie in reach on either side of the wet brush. Vertical
/// offsets are on the drawings, not on the neighbouring controls' hit boxes.
struct CoastTable: View {
    let game: CoastSession
    let compact: Bool
    @Environment(\.inkTheme) private var theme
    @State private var stroke = 0
    var body: some View {
        let height: CGFloat = compact ? 62 : 84
        GeometryReader { g in
            let space = g.size.width
            let small = space < 346
            let side = min(57, max(44, (space - 105) / 6))
            let length = max(44, min(120, space - side * 6))
            HStack(alignment: .center, spacing: 0) {
                ice.frame(width: side, height: 46).offset(y: compact ? -7 : -13)
                fruit(.lemonWheel, side: side, y: 9)
                fruit(.limeWedge, side: side, y: -5)
                Button {
                    if !game.reduced { stroke += 1 }
                    game.undo()
                } label: {
                    CounterBrush()
                        .frame(width: length, height: small ? 18 : 22)
                        .rotationEffect(.degrees(-12))
                        .frame(width: length, height: 44)
                        .overlay(alignment: .topLeading) {
                            if game.canUndo {
                                Image(systemName: "arrow.uturn.backward")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(theme.inkSoft)
                                    .rotationEffect(.degrees(-9))
                                    .offset(x: length * 0.14, y: 2)
                                    .accessibilityHidden(true)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .disabled(!game.canUndo)
                .opacity(game.canUndo ? 1 : 0.59)
                .offset(y: compact ? 5 : 14)
                .keyframeAnimator(initialValue: 0.0, trigger: stroke) { view, t in
                    view.offset(x: -t * 20, y: -t * min(space * 0.32, 102))
                        .rotationEffect(.degrees(t * -19))
                } keyframes: { _ in
                    CubicKeyframe(1, duration: 0.21)
                    CubicKeyframe(0, duration: 0.28)
                }
                .accessibilityLabel(CoastOrder.tr("撤销"))
                .accessibilityIdentifier("bar.undo")
                .zIndex(1)
                fruit(.cherry, side: side, y: 5)
                fruit(.orangeSlice, side: side, y: -14)
                fruit(.mint, side: side, y: 12)
            }
            .frame(width: space, height: height)
        }
        .frame(height: height)
    }

    private var ice: some View {
        let enabled = CoastCup.acceptsIce(game.cup.glass)
        return CoastObject(game: game, item: .ice, pages: 1, compact: compact, display: .fruit)
            .disabled(!enabled)
            .opacity(enabled ? 1 : 0.16)
    }

    private func fruit(_ garnish: Garnish, side: CGFloat, y: CGFloat) -> some View {
        CoastObject(game: game, item: .garnish(garnish), pages: 1, compact: compact, display: .fruit)
            .frame(width: side, height: 44)
            .offset(y: compact ? y * 0.58 : y)
    }
}

private struct CounterBrush: View {
    var body: some View {
        Canvas { ctx, size in
            ctx.scaleBy(x: size.width / 112, y: size.height / 22)
            var shaft = Path()
            shaft.move(to: .init(x: 37, y: 6))
            shaft.addQuadCurve(to: .init(x: 111, y: 10), control: .init(x: 72, y: 6))
            shaft.addLine(to: .init(x: 111, y: 12))
            shaft.addQuadCurve(to: .init(x: 37, y: 16), control: .init(x: 72, y: 16))
            shaft.closeSubpath()
            ctx.fill(shaft, with: .linearGradient(Gradient(colors: [
                Color(hex: "#63917F"), Color(hex: "#2D5448"), Color(hex: "#183C32")
            ]), startPoint: .init(x: 0, y: 6), endPoint: .init(x: 0, y: 16)))
            var tip = Path()
            tip.move(to: .init(x: 1, y: 12))
            tip.addQuadCurve(to: .init(x: 31, y: 6), control: .init(x: 14, y: 3))
            tip.addLine(to: .init(x: 31, y: 16))
            tip.addQuadCurve(to: .init(x: 1, y: 12), control: .init(x: 16, y: 19))
            ctx.fill(tip, with: .linearGradient(Gradient(colors: [Color(hex: "#624632"), Color(hex: "#CDAC88")]),
                                              startPoint: .zero, endPoint: .init(x: 32, y: 0)))
            for y in [7, 9, 11, 14] {
                var hair = Path()
                hair.move(to: .init(x: 6, y: 11))
                hair.addQuadCurve(to: .init(x: 30, y: y), control: .init(x: 17, y: y - 2))
                ctx.stroke(hair, with: .color(InkTheme.day.shine.opacity(0.35)), lineWidth: 0.55)
            }
            ctx.fill(Path(CGRect(x: 30, y: 6, width: 13, height: 10)), with: .linearGradient(
                Gradient(colors: [Color(hex: "#F3EAD4"), Color(hex: "#D2CDC0"), Color(hex: "#74847B")]),
                startPoint: .init(x: 0, y: 6), endPoint: .init(x: 0, y: 16)))
            for x in [32, 34, 39] {
                ctx.fill(Path(CGRect(x: x, y: 6, width: 1, height: 10)), with: .color(BarInk.forest.opacity(0.39)))
            }
        }
    }
}
