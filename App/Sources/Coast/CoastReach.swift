import Catalog
import Engine
import Ink
import SwiftUI

/// A pickup lives only between touch down and release. Never write a preview to
/// the journal, increment a score, or ask the catalogue for another suggestion.
@MainActor @Observable final class CoastReach {
    struct Target: Equatable {
        let rim: CGRect
        let left: Int
        let right: Int
        var radius: CGFloat { max(1, rim.width / 2) }

        init(frame: CGRect, cup: CoastCup, item: CoastPalette.Item) {
            rim = AtelierFrame.rim(for: cup.glass, in: frame)
            if case let .garnish(garnish) = item, garnish.canPlaceByHand {
                left = AtelierFrame.placementSide(for: garnish, preferred: -1, garnishes: cup.garnishes, sides: cup.garnishSides)
                right = AtelierFrame.placementSide(for: garnish, preferred: 1, garnishes: cup.garnishes, sides: cup.garnishSides)
            } else {
                left = 0
                right = 0
            }
        }

        /// A finger obscures a tiny glass. The hit area includes the upper bowl
        /// and has a minimum physical size even for a narrow flute or shot.
        func landing(at point: CGPoint) -> Landing? {
            let x = point.x - rim.midX, y = point.y - rim.midY
            guard rim.width > 0, rim.height > 0, abs(x) <= max(55, radius + 34),
                  y >= -max(60, 0.82 * radius), y <= max(74, (left == 0 ? 2.0 : 1.0) * radius)
            else { return nil }
            let side = x < 0 ? left : right
            let anchor = CGFloat(side) * 0.69
            // The drawing floats just above the fingertip. As it nears the
            // selected notch, the last few points settle under the renderer.
            let origin = CGPoint(x: anchor + 0.34 * (max(-1.3, min(1.3, x / radius)) - anchor),
                                 y: min(-0.14, max(-1.24, (y - 30) / radius * 0.52)))
            return Landing(side: side, origin: origin)
        }
    }

    struct Landing: Equatable {
        let side: Int
        let origin: CGPoint
    }

    @ObservationIgnored var glassFrame: CGRect = .zero
    private(set) var item: CoastPalette.Item?
    private(set) var target: Target?
    private(set) var landing: Landing?
    private(set) var point = CGPoint.zero
    @ObservationIgnored private var bare: AtelierFrame?
    @ObservationIgnored private var picked: AtelierFrame?
    @ObservationIgnored private var start = CGPoint.zero
    private(set) var returning = false

    func begin(_ item: CoastPalette.Item, at point: CGPoint, cup: CoastCup, catalog: Catalog) {
        self.item = item
        returning = false
        self.start = point
        self.point = point
        target = Target(frame: glassFrame, cup: cup, item: item)
        guard case let .garnish(fruit) = item, fruit.canPlaceByHand else { return }
        var copy = cup
        if cup.garnishes.contains(fruit) {
            try? copy.apply(.remove(fruit), in: catalog)
            bare = CoastMotion.still(copy, catalog: catalog)
        }
        // The liquid doesn't change during a drag. Build this once, then move
        // the fruit with two small camera coordinates, even at 120 Hz.
        if (try? copy.place(fruit, side: -1, in: catalog)) != nil {
            var frame = CoastMotion.still(copy, catalog: catalog)
            frame.activeGarnish = fruit
            frame.action = .garnish(progress: 0)
            picked = frame
        }
    }

    func move(_ item: CoastPalette.Item, to point: CGPoint) {
        guard item == self.item, !returning else { return }
        self.point = point
        let next = target?.landing(at: point)
        if next != landing { landing = next }
    }

    var preview: AtelierFrame? {
        guard let landing, var frame = picked, let fruit = frame.activeGarnish else { return bare }
        frame.garnishSides?[fruit.rawValue] = landing.side
        frame.garnishOrigin = landing.origin
        return frame
    }

    var inGlass: Bool { landing != nil && picked != nil }

    func sendBack(reduced: Bool) {
        guard !reduced else { cancel(); return }
        returning = true
        landing = nil
        withAnimation(.snappy(duration: 0.24), completionCriteria: .logicallyComplete) {
            point = start
        } completion: { [weak self] in
            guard self?.returning == true else { return }
            self?.cancel()
        }
    }

    func cancel() {
        item = nil
        target = nil
        landing = nil
        bare = nil
        picked = nil
        returning = false
    }
}

/// The thin guide follows the very same projected rim as the painting.
/// It disappears as soon as the player lets go.
struct CoastReachOverlay: View {
    let reach: CoastReach
    let catalog: Catalog
    let reduced: Bool

    var body: some View {
        GeometryReader { proxy in
            if let item = reach.item, let target = reach.target {
                let world = proxy.frame(in: .global)
                let rim = target.rim.offsetBy(dx: -world.minX, dy: -world.minY)
                let ready = reach.landing != nil
                if !reach.returning && rim.width > 0 {
                    Ellipse()
                        .stroke(ready ? BarInk.gilt : BarInk.chalk, style: StrokeStyle(
                            lineWidth: ready ? 2 : 1.3, lineCap: .round, dash: ready ? [] : [3, 4]))
                        .frame(width: rim.width + 8, height: rim.height + 6)
                        .position(x: rim.midX, y: rim.midY)
                        .shadow(color: BarInk.brown.opacity(0.75), radius: 1.5)
                    if target.left == -1 { marker(-1, rim: rim) }
                    if target.right == 1 { marker(1, rim: rim) }
                }
                if !reach.inGlass {
                    CoastIngredientArt(item: item, catalog: catalog)
                        .frame(width: 72, height: 82)
                        .shadow(color: BarInk.brown.opacity(0.28), radius: 3, y: 5)
                        .position(x: reach.point.x - world.minX, y: reach.point.y - world.minY - (reach.returning ? 7 : 32))
                }
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .sensoryFeedback(.selection, trigger: reach.landing?.side) { _, next in next != nil }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private func marker(_ side: Int, rim: CGRect) -> some View {
        let highlighted = reach.landing?.side == side
        return Image(systemName: "sparkle")
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(highlighted ? BarInk.gilt : BarInk.chalk)
            .shadow(color: BarInk.brown, radius: 1)
            .scaleEffect(highlighted ? 1.4 : 0.88)
            .position(x: rim.midX + CGFloat(side) * 0.47 * rim.width, y: rim.midY - 1)
            .animation(reduced ? nil : .easeOut(duration: 0.13), value: highlighted)
    }
}
