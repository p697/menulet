import SwiftUI

/// Equal columns, filled row by row. Lazy on device; a plain `Grid` in static renders,
/// where lazy containers draw nothing.
public struct InkGrid<Data: RandomAccessCollection, ID: Hashable, Cell: View>: View {
    let data: Data
    let id: KeyPath<Data.Element, ID>
    let columns: Int
    let spacing: CGFloat
    let rowSpacing: CGFloat
    let alignment: HorizontalAlignment
    let cell: (Data.Element) -> Cell
    @Environment(\.isStaticRender) private var isStatic

    public init(_ data: Data, id: KeyPath<Data.Element, ID>, columns: Int, spacing: CGFloat = 0, rowSpacing: CGFloat = 0,
                alignment: HorizontalAlignment = .center, @ViewBuilder cell: @escaping (Data.Element) -> Cell) {
        self.data = data
        self.id = id
        self.columns = max(columns, 1)
        self.spacing = spacing
        self.rowSpacing = rowSpacing
        self.alignment = alignment
        self.cell = cell
    }

    public var body: some View {
        if isStatic {
            let items = Array(data)
            Grid(horizontalSpacing: spacing, verticalSpacing: rowSpacing) {
                ForEach(Array(stride(from: 0, to: items.count, by: columns)), id: \.self) { start in
                    let end = min(start + columns, items.count)
                    GridRow(alignment: .top) {
                        ForEach(items[start..<end], id: id, content: slot)
                        // Keep every column, even when the items fill only part of a row.
                        ForEach(end..<start + columns, id: \.self) { _ in
                            Color.clear.frame(maxWidth: .infinity).gridCellUnsizedAxes(.vertical)
                        }
                    }
                }
            }
        } else {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: spacing, alignment: .top), count: columns),
                      spacing: rowSpacing) {
                ForEach(data, id: id, content: slot)
            }
        }
    }

    private func slot(_ item: Data.Element) -> some View {
        cell(item).frame(maxWidth: .infinity, alignment: Alignment(horizontal: alignment, vertical: .top))
    }
}

extension InkGrid where Data.Element: Identifiable, ID == Data.Element.ID {
    public init(_ data: Data, columns: Int, spacing: CGFloat = 0, rowSpacing: CGFloat = 0,
                alignment: HorizontalAlignment = .center, @ViewBuilder cell: @escaping (Data.Element) -> Cell) {
        self.init(data, id: \.id, columns: columns, spacing: spacing, rowSpacing: rowSpacing, alignment: alignment, cell: cell)
    }
}

/// Lays views out left to right and wraps onto new lines, for words of uneven width: choices, tags.
public struct FlowLayout: Layout {
    public var spacing: CGFloat
    public var lineSpacing: CGFloat

    public init(spacing: CGFloat = 8, lineSpacing: CGFloat = 8) {
        self.spacing = spacing
        self.lineSpacing = lineSpacing
    }

    public func makeCache(subviews: Subviews) -> [CGSize] { subviews.map { $0.sizeThatFits(.unspecified) } }

    public func updateCache(_ cache: inout [CGSize], subviews: Subviews) { cache = makeCache(subviews: subviews) }

    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout [CGSize]) -> CGSize {
        let lines = arrange(cache, width: proposal.width ?? .infinity)
        let height = lines.map(\.height).reduce(0, +) + lineSpacing * CGFloat(max(lines.count - 1, 0))
        return CGSize(width: proposal.width ?? lines.map(\.width).max() ?? 0, height: height)
    }

    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout [CGSize]) {
        var y = bounds.minY
        for line in arrange(cache, width: bounds.width) {
            var x = bounds.minX
            for index in line.indices {
                let size = cache[index]
                let width = min(size.width, bounds.width)
                subviews[index].place(at: CGPoint(x: x, y: y + (line.height - size.height) / 2),
                                      proposal: ProposedViewSize(width: width, height: size.height))
                x += width + spacing
            }
            y += line.height + lineSpacing
        }
    }

    private func arrange(_ sizes: [CGSize], width: CGFloat) -> [(indices: [Int], width: CGFloat, height: CGFloat)] {
        var lines: [(indices: [Int], width: CGFloat, height: CGFloat)] = []
        var current: (indices: [Int], width: CGFloat, height: CGFloat) = ([], 0, 0)
        for (index, size) in sizes.enumerated() {
            let itemWidth = min(size.width, width)
            let needed = current.indices.isEmpty ? itemWidth : current.width + spacing + itemWidth
            if needed > width, !current.indices.isEmpty {
                lines.append(current)
                current = ([index], itemWidth, size.height)
            } else {
                current = (current.indices + [index], needed, max(current.height, size.height))
            }
        }
        if !current.indices.isEmpty { lines.append(current) }
        return lines
    }
}

extension View {
    /// Pins `bar` to the bottom edge; content scrolls on beneath it under a paper fade.
    public func inkBottomBar<Bar: View>(@ViewBuilder _ bar: () -> Bar) -> some View {
        modifier(InkBottomBarHost(bar: bar()))
    }
}

private struct InkBottomBarHost<Bar: View>: ViewModifier {
    let bar: Bar
    @Environment(\.isStaticRender) private var isStatic

    func body(content: Content) -> some View {
        Group {
            // Static renders lay `InkScroll` out flat; give it the screen's height so the bar lands on the bottom edge.
            if isStatic {
                Color.clear.overlay(alignment: .top) { content }
            } else {
                content
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            bar
                .padding(.horizontal, 22)
                .padding(.top, 24)
                .padding(.bottom, 10)
                .background { PaperFade(edge: .bottom) }
        }
    }
}

/// Grained paper that fades out towards `edge`'s opposite side, so a pinned bar blends into the page under it.
public struct PaperFade: View {
    let edge: VerticalEdge
    let length: CGFloat?

    /// - Parameter length: points over which the paper fades in, solid after that; by default the outer 40%.
    ///   Give one when an outlined button sits in the bar, so nothing under the bar shows through it.
    public init(edge: VerticalEdge, length: CGFloat? = nil) {
        self.edge = edge
        self.length = length
    }

    public var body: some View {
        PaperBackground()
            .mask {
                GeometryReader { proxy in
                    let solid = length.map { min($0 / max(proxy.size.height, 1), 1) } ?? 0.4
                    LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: solid)],
                                   startPoint: edge == .bottom ? .top : .bottom, endPoint: edge == .bottom ? .bottom : .top)
                }
                .ignoresSafeArea()
            }
            .allowsHitTesting(false)
    }
}
