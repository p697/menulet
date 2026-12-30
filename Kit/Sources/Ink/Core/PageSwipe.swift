import SwiftUI

extension View {
    /// Tells how far a finger swept across a page that turns. On a page opened out of a picture, the system closes the
    /// page when it is pulled down and goes back when it is pushed aside; it waits for this one. A pull down is the
    /// system's again when `pullsBack` says there is nothing before this page, and so is a swipe from the edge.
    public func onPageSwipe(pullsBack: Bool, perform: @escaping (CGSize) -> Void) -> some View {
        #if os(iOS)
        gesture(PageSwipe(pullsBack: pullsBack, perform: perform))
        #else
        highPriorityGesture(DragGesture(minimumDistance: 22).onEnded { perform($0.translation) })
        #endif
    }
}

#if os(iOS)
private struct PageSwipe: UIGestureRecognizerRepresentable {
    let pullsBack: Bool
    let perform: (CGSize) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.maximumNumberOfTouches = 1
        pan.delegate = context.coordinator
        context.coordinator.pullsBack = pullsBack
        return pan
    }

    func updateUIGestureRecognizer(_ pan: UIPanGestureRecognizer, context: Context) { context.coordinator.pullsBack = pullsBack }

    func handleUIGestureRecognizerAction(_ pan: UIPanGestureRecognizer, context: Context) {
        guard pan.state == .ended else { return }
        let moved = pan.translation(in: pan.view)
        perform(CGSize(width: moved.x, height: moved.y))
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var pullsBack = false

        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer, let window = pan.view?.window else { return true }
            let moved = pan.translation(in: window), start = pan.location(in: window).x - moved.x
            if abs(moved.x) > abs(moved.y) { return start > 24 && start < window.bounds.width - 24 }
            return !(pullsBack && moved.y > 0)
        }

        func gestureRecognizer(_: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
            other is UIPanGestureRecognizer
        }
    }
}
#endif
