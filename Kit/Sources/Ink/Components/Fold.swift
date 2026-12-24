import SwiftUI

/// Where iPhone Duo's fold crosses a view. Pages meet there rather than reading across it. Everything here is nil on
/// a device without a fold, and before iOS 27.1.
public enum Fold {
    /// The span of a vertical fold across this proxy's view, measured from its leading edge, when it leaves at least
    /// `side` points on each side. Flat and half open alike, so a split never jumps as the hinge moves.
    public static func span(in proxy: GeometryProxy, leaving side: CGFloat,
                            direction: LayoutDirection = .leftToRight) -> ClosedRange<CGFloat>? {
        guard #available(iOS 27.1, macOS 27.1, *) else { return nil }
        return span(across: proxy.reservedRegions(kind: .division, options: .includeInactive).map(\.frame),
                    size: proxy.size, leaving: side, direction: direction)
    }

    /// The span of a horizontal fold across this proxy's view while the device stands half open, like a laptop: what
    /// lies above it faces the reader, what lies below it lies flat. Nil when flat, where one page reads as one page.
    public static func bend(in proxy: GeometryProxy, leaving side: CGFloat) -> ClosedRange<CGFloat>? {
        guard #available(iOS 27.1, macOS 27.1, *) else { return nil }
        return bend(across: proxy.reservedRegions(kind: .division).map(\.frame), size: proxy.size, leaving: side)
    }

    nonisolated static func span(across regions: [CGRect], size: CGSize, leaving side: CGFloat,
                                 direction: LayoutDirection) -> ClosedRange<CGFloat>? {
        regions.first { $0.height > $0.width && $0.minX >= side && size.width - $0.maxX >= side }
            .map { direction == .rightToLeft ? (size.width - $0.maxX)...(size.width - $0.minX) : $0.minX...$0.maxX }
    }

    nonisolated static func bend(across regions: [CGRect], size: CGSize, leaving side: CGFloat) -> ClosedRange<CGFloat>? {
        regions.first { $0.width > $0.height && $0.minY >= side && size.height - $0.maxY >= side }
            .map { $0.minY...$0.maxY }
    }
}

extension View {
    /// Keeps `fold` at the span of a vertical fold across this view, or nil when none leaves `side` points on each side.
    public func readsFold(_ fold: Binding<ClosedRange<CGFloat>?>, leaving side: CGFloat) -> some View {
        modifier(FoldReader(fold: fold, side: side))
    }
}

private struct FoldReader: ViewModifier {
    @Binding var fold: ClosedRange<CGFloat>?
    let side: CGFloat
    @Environment(\.layoutDirection) private var direction
    @Environment(\.foldReading) private var reading

    func body(content: Content) -> some View {
        content.onGeometryChange(for: ClosedRange<CGFloat>?.self) { [side, direction, reading] in
            _ = reading
            return Fold.span(in: $0, leaving: side, direction: direction)
        } action: { fold = $0 }
    }
}

/// Both ways iPhone Duo's fold can cross a page, in that page's own coordinates. Read once by the screen
/// (`readsPaperFold`) and handed down, so parts that move, such as turning pages, all agree on where it is.
public struct PaperFold: Equatable, Sendable {
    /// Lying open sideways: the gap between the left and right pages, from the leading edge.
    public var span: ClosedRange<CGFloat>?
    /// Standing half open: the gap between the page facing the reader and the one lying flat.
    public var bend: ClosedRange<CGFloat>?

    public init(span: ClosedRange<CGFloat>? = nil, bend: ClosedRange<CGFloat>? = nil) {
        self.span = span
        self.bend = bend
    }

    public init(in proxy: GeometryProxy, leaving side: CGFloat, direction: LayoutDirection) {
        self.init(span: Fold.span(in: proxy, leaving: side, direction: direction),
                  bend: Fold.bend(in: proxy, leaving: min(side, 200)))
    }

    /// The same fold, seen from content inset by `margin` on both sides.
    public func inset(by margin: CGFloat) -> ClosedRange<CGFloat>? {
        span.map { ($0.lowerBound - margin)...($0.upperBound - margin) }
    }
}

extension EnvironmentValues {
    @Entry public var paperFold = PaperFold()
}

extension View {
    /// Reads the fold across this view and hands it to everything inside as `paperFold`.
    public func readsPaperFold(leaving side: CGFloat = 300) -> some View { modifier(PaperFoldReader(side: side)) }
}

private struct PaperFoldReader: ViewModifier {
    let side: CGFloat
    @State private var fold = PaperFold()
    @Environment(\.layoutDirection) private var direction
    @Environment(\.foldReading) private var reading

    func body(content: Content) -> some View {
        content
            .environment(\.paperFold, fold)
            .onGeometryChange(for: PaperFold.self) { [side, direction, reading] in
                _ = reading
                return PaperFold(in: $0, leaving: side, direction: direction)
            } action: { fold = $0 }
    }
}

extension EnvironmentValues {
    /// Counts up whenever the fold may have to be read again (see `refreshesFold`). Whatever reads the fold reads this.
    @Entry public var foldReading = 0
}

extension View {
    /// Has every page read the fold again when the hinge reports in. At launch the system says where the fold is only
    /// after the first pages are laid out, and a busy device can miss that: the book would open as one wide page.
    public func refreshesFold() -> some View { modifier(FoldRefresher()) }
}

private struct FoldRefresher: ViewModifier {
    @State private var reading = 0

    func body(content: Content) -> some View {
        if #available(iOS 27.1, macOS 27.1, *) {
            content
                .environment(\.foldReading, reading)
                .onHingeChange { old, new in
                    if old.hinge?.status != new.hinge?.status { reading += 1 }
                }
        } else {
            content
        }
    }
}
