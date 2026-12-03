import SwiftUI

/// Two paper panels keep the same identity while moving from a phone stack to a wide workbench.
public struct PaperColumns: Layout {
    public var enabled: Bool
    public var breakpoint: CGFloat
    public var spacing: CGFloat
    public var fraction: CGFloat
    /// A fold across the panels (see `readsFold`); side by side, they meet there instead.
    public var fold: ClosedRange<CGFloat>?

    public init(enabled: Bool = true, breakpoint: CGFloat = 780, spacing: CGFloat = 36, fraction: CGFloat = 0.44,
                fold: ClosedRange<CGFloat>? = nil) {
        self.enabled = enabled; self.breakpoint = breakpoint; self.spacing = spacing; self.fraction = fraction; self.fold = fold
    }

    /// The first panel's width and the gap after it.
    private func split(_ width: CGFloat) -> (CGFloat, CGFloat) {
        if let fold, fold.upperBound < width { return (fold.lowerBound, max(fold.upperBound - fold.lowerBound, spacing)) }
        return ((width - spacing) * fraction, spacing)
    }

    private func measurements(_ proposal: ProposedViewSize, _ views: Subviews) -> (CGFloat, Bool, [CGSize]) {
        let width = proposal.width ?? 390
        let wide = enabled && width >= breakpoint && views.count == 2
        let (first, gap) = split(width)
        let sizes = views.enumerated().map { index, view in
            let w = wide ? (index == 0 ? first : width - first - gap) : width
            return view.sizeThatFits(ProposedViewSize(width: w, height: nil))
        }
        return (width, wide, sizes)
    }

    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let (width, wide, sizes) = measurements(proposal, subviews)
        return CGSize(width: width, height: wide ? (sizes.map(\.height).max() ?? 0) : sizes.reduce(0) { $0 + $1.height })
    }

    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let (_, wide, sizes) = measurements(ProposedViewSize(width: bounds.width, height: nil), subviews)
        let (first, gap) = split(bounds.width)
        var origin = bounds.origin
        for (index, view) in subviews.enumerated() {
            view.place(at: origin, anchor: .topLeading, proposal: ProposedViewSize(sizes[index]))
            if wide { origin.x = bounds.minX + first + gap } else { origin.y += sizes[index].height }
        }
    }
}
