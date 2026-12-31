import SwiftUI

/// What a finger does to a page that turns, from the moment the page is sure it is meant. Ways are in points, counted from
/// there, so the page does not jump to catch up; speeds are in points a second.
public enum PageSwipe: Equatable, Sendable {
    case began(across: Bool)
    case moved(CGSize)
    case ended(CGSize, speed: CGSize)
    /// The system took the finger away. The page goes back to where it lay.
    case cancelled
}

extension View {
    /// Tells where a finger pulls a page that turns. On a page opened out of a picture, the system would close the
    /// page when it is pulled down and go back when it is pushed aside; it waits for this one, and only keeps a swipe from
    /// the edge. Whatever moves the page is no tap on it.
    public func onPageSwipe(perform: @escaping (PageSwipe) -> Void) -> some View {
        #if os(iOS)
        gesture(PagePan(perform: perform))
        #else
        modifier(PageDrag(perform: perform))
        #endif
    }
}

#if os(iOS)
private struct PagePan: UIGestureRecognizerRepresentable {
    let perform: (PageSwipe) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.maximumNumberOfTouches = 1
        pan.delegate = context.coordinator
        return pan
    }

    func handleUIGestureRecognizerAction(_ pan: UIPanGestureRecognizer, context: Context) {
        // Measured in the window: the page itself moves under the finger.
        let way = pan.translation(in: pan.view?.window), at = CGSize(width: way.x, height: way.y)
        let start = context.coordinator.start, moved = CGSize(width: at.width - start.width, height: at.height - start.height)
        switch pan.state {
        case .began:
            context.coordinator.start = at
            perform(.began(across: context.coordinator.across))
        case .changed: perform(.moved(moved))
        case .ended:
            let speed = pan.velocity(in: pan.view?.window)
            perform(.ended(moved, speed: CGSize(width: speed.x, height: speed.y)))
        case .cancelled, .failed: perform(.cancelled)
        default: break
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var start = CGSize.zero
        /// Known before the pan begins: a quick flick is counted from nothing again at that moment and has no direction yet.
        var across = false

        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer, let window = pan.view?.window else { return true }
            let moved = pan.translation(in: window), start = pan.location(in: window).x - moved.x
            across = abs(moved.x) > abs(moved.y)
            return !across || start > 24 && start < window.bounds.width - 24
        }

        func gestureRecognizer(_: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
            other is UIPanGestureRecognizer
        }
    }
}
#else
private struct PageDrag: ViewModifier {
    let perform: (PageSwipe) -> Void
    @State private var start: CGSize?

    func body(content: Content) -> some View {
        content.highPriorityGesture(DragGesture(minimumDistance: 10, coordinateSpace: .global)
            .onChanged { drag in
                let at = drag.translation
                guard let start else {
                    start = at
                    perform(.began(across: abs(at.width) > abs(at.height)))
                    return
                }
                perform(.moved(CGSize(width: at.width - start.width, height: at.height - start.height)))
            }
            .onEnded { drag in
                let from = start ?? .zero
                start = nil
                perform(.ended(CGSize(width: drag.translation.width - from.width, height: drag.translation.height - from.height), speed: drag.velocity))
            })
    }
}
#endif
