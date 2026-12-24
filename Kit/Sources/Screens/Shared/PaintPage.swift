import Catalog
import Engine
import Ink
import SwiftUI

/// How far a page has scrolled, read only by what moves with it.
@MainActor @Observable final class PaintScroll { var y: CGFloat = 0 }

struct PaintFrame: Equatable {
    var size = CGSize(width: 393, height: 700)
    var insets = EdgeInsets()
}

/// The page's own size, known before anything on it is laid out. A gallery sheet has no window to ask and gets a phone's.
struct PaintPage<Content: View>: View {
    @ViewBuilder let content: (PaintFrame) -> Content
    @Environment(\.isStaticRender) private var isStatic

    var body: some View {
        if isStatic {
            content(PaintFrame())
        } else {
            GeometryReader { content(PaintFrame(size: $0.size, insets: $0.safeAreaInsets)) }
        }
    }
}

/// The painted sheet behind a scrolling page, bars included. It rides along as the page scrolls and stops drawing once it
/// is out of sight.
struct PaintBackdrop: View {
    let stage: PaintStage
    let page: PaintFrame
    /// Where the glass stands, from the top left of the page inside its safe area.
    let area: CGRect
    var fade: CGFloat = 96
    let scroll: PaintScroll
    @Environment(\.layoutDirection) private var direction

    var body: some View {
        let insets = page.insets
        let left = direction == .rightToLeft ? insets.trailing : insets.leading
        let stand = PaintStand(stage.drink, in: area.offsetBy(dx: left, dy: insets.top), fade: insets.top + area.maxY + fade)
        let gone = scroll.y > stand.fade
        PaintCanvas(stage, stand: stand)
            // Coordinates on the sheet run from the left in every language.
            .environment(\.layoutDirection, .leftToRight)
            .frame(width: page.size.width + insets.leading + insets.trailing, height: stand.fade)
            .offset(y: -max(0, scroll.y))
            .opacity(gone ? 0 : 1)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .ignoresSafeArea()
    }
}

/// How a recipe page frames its glass. The first page works out the same frame before it hands the glass over, so the
/// drink moves once and the page turns around it.
enum RecipeStand {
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
    /// The room a full stroke takes, 0–1 of the row.
    let share: Double

    var body: some View {
        let poured = stage?.drink?.id == drink.id ? stage?.poured ?? 1 : 1
        let left = poured < 1 ? 1 - drink.share(of: index, poured: poured) : 1
        GeometryReader { row in
            PaintStroke(drink.paints[index].color, seed: index + drink.id.count, left: left)
                .frame(width: max(15, row.size.width * share))
        }
        .frame(height: 9)
    }
}

/// The whole recipe as one line of paint, each ingredient as wide as its part.
struct PaintBar: View {
    let stage: PaintStage
    let drink: PaintDrink

    var body: some View {
        let poured = stage.drink?.id == drink.id ? stage.poured : 1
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
        .frame(height: 9)
        .accessibilityHidden(true)
    }
}
