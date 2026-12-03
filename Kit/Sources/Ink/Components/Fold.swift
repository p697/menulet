import SwiftUI

/// Where iPhone Duo's fold crosses a view. Two panes meet there rather than reading across it.
public enum Fold {
    /// The span of a vertical fold across this proxy's view, in its own coordinates, when it leaves at least
    /// `side` points on each side. Flat and half open alike, so a split never jumps as the hinge moves.
    public static func span(in proxy: GeometryProxy, leaving side: CGFloat) -> ClosedRange<CGFloat>? {
        guard #available(iOS 27.1, macOS 27.1, *) else { return nil }
        let width = proxy.size.width
        return proxy.reservedRegions(kind: .division, options: .includeInactive)
            .map(\.frame)
            .first { $0.height > $0.width && $0.minX >= side && width - $0.maxX >= side }
            .map { $0.minX...$0.maxX }
    }
}

extension View {
    /// Keeps `fold` at the span of a vertical fold across this view, or nil when none leaves `side` points on each side.
    public func readsFold(_ fold: Binding<ClosedRange<CGFloat>?>, leaving side: CGFloat) -> some View {
        onGeometryChange(for: ClosedRange<CGFloat>?.self) { Fold.span(in: $0, leaving: side) } action: { fold.wrappedValue = $0 }
    }
}
