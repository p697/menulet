import Catalog
import Engine
import Ink
import SwiftUI

/// How far a page has scrolled, read only by what moves with it.
@MainActor @Observable final class PaintScroll {
    var y: CGFloat = 0
    /// Where a page that lays itself out around large type has left room for the glass, before it is scrolled.
    var room: CGRect?
}

struct PaintFrame: Equatable {
    var size = CGSize(width: 393, height: 700)
    /// The top left of the safe area, on the screen.
    var origin = CGPoint.zero
    /// iPhone Duo standing half open: the glass stays on the half that faces the reader (`Fold.bend`).
    var bend: ClosedRange<CGFloat>?
}

/// The page's own size, known before anything on it is laid out. A gallery sheet has no window to ask and gets a phone's.
struct PaintPage<Content: View>: View {
    @ViewBuilder let content: (PaintFrame) -> Content
    @Environment(\.isStaticRender) private var isStatic
    @Environment(\.foldReading) private var foldReading

    var body: some View {
        if isStatic {
            content(PaintFrame())
        } else {
            GeometryReader { proxy in
                let _ = foldReading
                content(PaintFrame(size: proxy.size, origin: proxy.frame(in: .global).origin, bend: Fold.bend(in: proxy, leaving: 240)))
            }
        }
    }
}

/// The painted sheet behind a scrolling page, bars included. It rides along as the page scrolls and stops drawing once it
/// is out of sight.
struct PaintBackdrop: View {
    let stage: PaintStage
    /// What the stage is about to show.
    let drink: PaintDrink?
    let page: PaintFrame
    /// Where the glass stands, from the top left of the page inside its safe area.
    let area: CGRect
    var fade: CGFloat = 96
    var aside: CGFloat = 0
    let scroll: PaintScroll
    @Environment(\.isFacingPane) private var isFacingPane
    @Environment(\.layoutDirection) private var direction

    var body: some View {
        // The sheet runs to every edge, under the bars and the tabs beside the page; only it knows how far that is.
        GeometryReader { sheet in
            let corner = sheet.frame(in: .global).origin
            let left = page.origin.x - corner.x, top = page.origin.y - corner.y
            let stand = PaintStand(stage.drink ?? drink, in: area.offsetBy(dx: left, dy: top), fade: top + area.maxY + fade, aside: aside)
            Group {
                let canvas = PaintCanvas(stage, stand: stand, print: drink?.print)
                if isFacingPane { canvas.mask { thinning } } else { canvas }
            }
            .frame(width: sheet.size.width, height: stand.fade)
            .offset(y: -max(0, scroll.y))
            .opacity(scroll.y > stand.fade ? 0 : 1)
        }
        // Coordinates on the sheet run from the left in every language.
        .environment(\.layoutDirection, .leftToRight)
        .ignoresSafeArea()
    }

    /// Beside another page the paint thins out before the fold.
    private var thinning: some View {
        let mirrored = direction == .rightToLeft
        return LinearGradient(colors: [.clear, .black], startPoint: mirrored ? .trailing : .leading, endPoint: UnitPoint(x: mirrored ? 0.82 : 0.18, y: 0.5))
    }
}

extension EnvironmentValues {
    /// This page is laid out where nobody sees it, only to have been laid out once. It leaves everything it shares alone.
    @Entry public var isRehearsal = false
}

/// How a recipe page frames its glass. The first page works out the same frame before it hands the glass over, so the
/// drink moves once and the page turns around it.
public enum RecipeStand {
    /// The glass is in sight, so the page it came from can take it back.
    @MainActor public internal(set) static var isInSight = true
    /// The recipe page as it was last laid out on this phone: its safe top and its height.
    @MainActor static var last: (top: CGFloat, height: CGFloat)?

    static func height(for page: CGFloat) -> CGFloat { min(300, max(170, page * 0.42)) }
    static func area(width: CGFloat, page: CGFloat) -> CGRect {
        CGRect(x: 24, y: 2, width: max(1, width - 48), height: height(for: page) - 30)
    }
}

/// One ingredient's paint, as long as its measure and as much as is still on the brush.
struct PaintMeasure: View {
    let stage: PaintStage?
    let drink: PaintDrink
    let index: Int
    /// Its length beside the longest stroke, 0–1, and how long that one is.
    let share: Double
    let room: CGFloat
    var dry = false

    var body: some View {
        let poured = stage?.drink?.id == drink.id ? stage?.poured ?? 1 : 1
        let left = poured < 1 ? 1 - drink.share(of: index, poured: poured) : 1
        PaintStroke(drink.paints[index].color, seed: index + drink.id.count, left: dry ? 1 : left, dry: dry)
            .animation(.easeOut(duration: 0.5), value: poured >= 1)
            .frame(width: max(15, room * share), height: 11)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The whole recipe as one line: its ice, its paints, each as wide as its part, and what goes on last.
struct PaintBar: View {
    let stage: PaintStage
    let drink: PaintDrink

    var body: some View {
        let isShown = stage.drink?.id == drink.id, poured = isShown ? stage.poured : 1
        HStack(spacing: 6) {
            if drink.hasIce {
                IceMark(drink.iceKind).frame(width: 19, height: 19)
                    .opacity(!isShown || poured >= 1 || stage.hasIceWaiting ? 1 : 0.3)
            }
            GeometryReader { row in
                let gap: CGFloat = 4, total = drink.paints.reduce(0) { $0 + max($1.volume, 3) }
                let room = row.size.width - gap * CGFloat(drink.paints.count - 1)
                HStack(spacing: gap) {
                    ForEach(Array(drink.paints.enumerated()), id: \.offset) { index, paint in
                        PaintStroke(paint.color, seed: index + drink.id.count, left: poured < 1 ? 1 - drink.share(of: index, poured: poured) : 1)
                            .frame(width: max(2, room * max(paint.volume, 3) / total))
                    }
                }
            }
            .frame(height: 11)
            if isShown {
                HStack(spacing: 3) {
                    ForEach(Array(stage.fruit.enumerated()), id: \.offset) { _, piece in
                        Image(decorative: piece, scale: 3).resizable().scaledToFit().frame(maxWidth: 22, maxHeight: 20)
                    }
                }
                .fixedSize().opacity(stage.isGarnishing ? 0.3 : 1)
            }
        }
        // A glass that is full puts the paint back on the brushes.
        .animation(.easeOut(duration: 0.5), value: poured >= 1)
        .animation(.easeOut(duration: 0.3), value: stage.hasIceWaiting)
        .animation(.easeOut(duration: 0.3), value: stage.isGarnishing)
        .frame(height: 20)
        // The page puts the row in its place at once; only what is on it moves.
        .geometryGroup()
        .accessibilityHidden(true)
    }
}
