import SwiftUI
#if os(iOS)
import UIKit

/// Hosts the same SwiftUI artwork that is exported. Its height is measured at print width;
/// zooming changes the viewport only, never the saved composition.
struct MenuZoomCanvas: UIViewRepresentable {
    let identity: Int
    var fitsPage: Bool?
    let content: AnyView

    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeUIView(context: Context) -> UIScrollView {
        let scroll = MeasuringScrollView()
        scroll.delegate = context.coordinator
        scroll.alwaysBounceVertical = true
        scroll.delaysContentTouches = false
        scroll.backgroundColor = .clear
        // The surrounding SwiftUI workspace already owns navigation and keyboard safe areas.
        scroll.contentInsetAdjustmentBehavior = .never
        let host = context.coordinator.host
        host.safeAreaRegions = []
        host.view.backgroundColor = .clear
        let canvas = context.coordinator.canvas
        canvas.backgroundColor = .clear
        canvas.addSubview(host.view)
        scroll.addSubview(canvas)
        scroll.onLayout = { [weak coordinator = context.coordinator, weak scroll] in
            guard let scroll else { return }; coordinator?.layout(scroll)
        }
        return scroll
    }
    func updateUIView(_ scroll: UIScrollView, context: Context) {
        let coordinator = context.coordinator
        let reset = coordinator.identity != identity || coordinator.fitsPage != fitsPage
        if coordinator.identity != identity { coordinator.place = 0 }
        coordinator.fitsPage = fitsPage
        coordinator.identity = identity
        coordinator.content = content
        coordinator.measurer.rootView = content
        coordinator.needsMeasurement = true
        coordinator.needsContent = true
        coordinator.needsReset = coordinator.needsReset || reset
        coordinator.layout(scroll)
    }

    final class Coordinator: NSObject, UIScrollViewDelegate {
        let host = UIHostingController(rootView: AnyView(EmptyView()))
        let measurer = UIHostingController(rootView: AnyView(EmptyView()))
        let canvas = UIView()
        var content = AnyView(EmptyView())
        var needsContent = true
        var baseScale: CGFloat = 1
        var identity = -1
        var needsReset = true
        var layingOut = false
        var fitsPage: Bool?
        var needsMeasurement = true
        var measured = CGSize.zero
        var previousSize = CGSize.zero
        /// How far down the page the reader is, at print size. The page changes size while it is being read: bars give way,
        /// a panel opens, iPhone Duo is folded. Each time it comes back to this place.
        var place: CGFloat = 0
        func viewForZooming(in scrollView: UIScrollView) -> UIView? { canvas }
        func layout(_ scroll: UIScrollView) {
            guard scroll.bounds.width > 0, scroll.bounds.height > 0, !layingOut, !scroll.isZooming else { return }
            layingOut = true
            defer { layingOut = false }
            if needsMeasurement {
                measurer.safeAreaRegions = []
                measured = measurer.sizeThatFits(in: CGSize(width: DrinkMenuPoster.width, height: .greatestFiniteMagnitude))
                needsMeasurement = false
            }
            let size = measured
            guard size.height.isFinite, size.height > 0 else { return }
            let widthFit = (scroll.bounds.width - 24) / size.width
            let heightFit = (scroll.bounds.height - 24) / size.height
            // On first open show the whole composition if it costs at most a quarter
            // of the reading width. Long sheets stay scrollable. The editor is explicit.
            let whole = fitsPage ?? (heightFit >= widthFit * 0.75)
            let fit = max(0.1, whole ? min(widthFit, heightFit) : widthFit)
            let fitted = abs(scroll.zoomScale - 1) < 0.01
            let fittedSize = CGSize(width: size.width * fit, height: size.height * fit)
            // Fit inside SwiftUI, where Canvas receives the correct drawing transform.
            // Applying a sub-1 UIKit zoom to a hosting view can clip its Canvas layers.
            // UIKit still supplies panning and pinch-to-enlarge above this fitted base.
            if needsContent || baseScale != fit {
                host.rootView = AnyView(content
                    .frame(width: size.width, height: size.height)
                    .scaleEffect(fit, anchor: .topLeading)
                    .frame(width: fittedSize.width, height: fittedSize.height, alignment: .topLeading))
                needsContent = false
            }
            let previousScale = baseScale
            let resized = needsReset || previousSize != scroll.bounds.size || previousScale != fit
            // A page shown whole has no place of its own, so the last one stays for when it is long again.
            if !resized, fitted, scroll.contentSize.height > scroll.bounds.height {
                place = max(0, scroll.contentOffset.y + scroll.contentInset.top) / fit
            }
            baseScale = fit
            canvas.bounds = CGRect(origin: .zero, size: fittedSize)
            host.view.frame = CGRect(origin: .zero, size: fittedSize)
            scroll.minimumZoomScale = 1
            scroll.maximumZoomScale = max(4, 2 / fit)
            if needsReset || fitted { scroll.zoomScale = 1 }
            else if previousScale != fit { scroll.zoomScale = min(scroll.maximumZoomScale, max(1, scroll.zoomScale * previousScale / fit)) }
            scroll.contentSize = CGSize(width: fittedSize.width * scroll.zoomScale, height: fittedSize.height * scroll.zoomScale)
            canvas.center = CGPoint(x: scroll.contentSize.width / 2, y: scroll.contentSize.height / 2)
            scroll.contentInset = UIEdgeInsets(top: max(12, (scroll.bounds.height - scroll.contentSize.height) / 2), left: max(12, (scroll.bounds.width - scroll.contentSize.width) / 2), bottom: 12, right: 12)
            if needsReset || fitted && resized {
                let top = -scroll.contentInset.top
                let end = max(top, scroll.contentSize.height + scroll.contentInset.bottom - scroll.bounds.height)
                scroll.setContentOffset(CGPoint(x: -scroll.contentInset.left, y: min(top + place * fit, end)), animated: false)
            }
            needsReset = false
            previousSize = scroll.bounds.size
        }
    }

    private final class MeasuringScrollView: UIScrollView {
        var onLayout: (() -> Void)?
        override func layoutSubviews() { super.layoutSubviews(); onLayout?() }
    }
}
#else
struct MenuZoomCanvas: View {
    let identity: Int
    var fitsPage: Bool?
    let content: AnyView
    var body: some View { ScrollView([.horizontal, .vertical]) { content } }
}
#endif
