import Catalog
import SwiftUI

/// One page of one menu, in one painting.
struct MenuLeaf: Hashable { let menu: UUID, style: DrinkMenu.PosterStyle, page: Int }

/// How a page that follows the finger decides, once let go, whether it turns.
enum PageThrow {
    /// Where the page is held back, it still gives a little, less and less.
    static func rubber(_ pull: CGFloat, over distance: CGFloat) -> CGFloat {
        guard distance > 0 else { return 0 }
        return (pull < 0 ? -1 : 1) * distance * (1 - 1 / (abs(pull) * 0.55 / distance + 1)) * 0.5
    }

    /// Faster than this, in points a second, a page is thrown and not laid down.
    private static let thrown: CGFloat = 500

    /// Far enough that letting go turns it.
    static func passes(_ pull: CGFloat, over distance: CGFloat) -> Bool { distance > 0 && abs(pull) >= distance * 0.3 }

    /// Pulled far enough, or thrown there. A page thrown back stays, however far it had come.
    static func turns(_ pull: CGFloat, speed: CGFloat, over distance: CGFloat) -> Bool {
        guard distance > 0, pull != 0 else { return false }
        let way: CGFloat = pull < 0 ? -1 : 1, landing = (pull + 0.12 * speed) * way
        if speed * way < -120 { return landing > distance * 0.5 }
        // A short quick flick lands nowhere near half of a tall page, and is meant all the same.
        return passes(pull, over: distance) || landing > distance * 0.5 || speed * way >= thrown
    }

    /// The speed that counts for turning. A finger that pulled the page one way and brought it home again only wants it back,
    /// even where it runs a little past home at the end. `farthest` is the finger's own way, from where it took hold.
    static func speed(_ speed: CGFloat, at pull: CGFloat, farthest: CGFloat) -> CGFloat { abs(farthest) > 24 && farthest * pull < 0 ? 0 : speed }

    /// The first page pulled down, back to where it came from.
    static func leaves(_ pull: CGFloat, speed: CGFloat) -> Bool { pull >= 90 && speed > -120 || pull > 0 && speed >= thrown }

    /// Goes on at the speed the finger left it with. `left` is what remains, towards the place it settles in.
    static func settle(_ left: CGFloat, speed: CGFloat, reduced: Bool) -> Animation {
        if reduced { return .easeOut(duration: 0.2) }
        return .interpolatingSpring(duration: 0.42, bounce: 0.16, initialVelocity: abs(left) < 1 ? 0 : min(9, max(-3, speed / left)))
    }
}

/// What the finger holds, and where the page under it is drawn at this moment, also halfway through turning, so that it can be
/// caught there.
@MainActor final class PageHand {
    /// The page's place on the sheet, and how far its own print is scrolled up.
    var seen = CGSize.zero, scrolled: CGFloat = 0
    var across = false
    var holding = false
    /// Where the page lay when it was taken hold of.
    var base: CGFloat = 0
    /// The farthest this finger has been from there.
    var farthest: CGFloat = 0
    var ticked = false
}

/// Lays a page aside by `place` and says where it is on every frame.
struct PageOffset: ViewModifier, Animatable {
    var place: CGSize
    var seen: ((CGSize) -> Void)?
    nonisolated var animatableData: CGSize.AnimatableData {
        get { place.animatableData }
        set { place.animatableData = newValue }
    }

    func body(content: Content) -> some View {
        let _ = seen?(place)
        content.offset(place)
    }
}
