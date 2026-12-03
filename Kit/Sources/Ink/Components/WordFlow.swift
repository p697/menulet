import Catalog
import SwiftUI

/// Lays words out left to right and wraps them, like writing across a page.
/// A word wider than the line is offered the full width, so it wraps inside itself instead of running off the page.
public struct WordFlow: Layout {
    var spacing: CGFloat = 0
    var lineSpacing: CGFloat = 0
    var rightToLeft = L10n.isRTL

    public init(spacing: CGFloat = 0, lineSpacing: CGFloat = 0, rightToLeft: Bool = L10n.isRTL) {
        self.spacing = spacing; self.lineSpacing = lineSpacing; self.rightToLeft = rightToLeft
    }

    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(subviews, width: proposal.width ?? .infinity)
        let width = rows.map(\.width).max() ?? 0
        let height = rows.map(\.height).reduce(0, +) + lineSpacing * CGFloat(max(rows.count - 1, 0))
        return CGSize(width: proposal.width ?? width, height: height)
    }

    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(subviews, width: bounds.width) {
            var x = rightToLeft ? bounds.maxX : bounds.minX
            for (index, size) in row.items {
                let origin = rightToLeft ? x - size.width : x
                subviews[index].place(at: CGPoint(x: origin, y: y + (row.height - size.height) / 2), proposal: ProposedViewSize(size))
                x += (rightToLeft ? -1 : 1) * (size.width + spacing)
            }
            y += row.height + lineSpacing
        }
    }

    private struct Row {
        var items: [(index: Int, size: CGSize)] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> [Row] {
        var rows: [Row] = []
        var row = Row()
        for index in subviews.indices {
            var size = subviews[index].sizeThatFits(.unspecified)
            if size.width > width { size = subviews[index].sizeThatFits(ProposedViewSize(width: width, height: nil)) }
            if !row.items.isEmpty, row.width + spacing + size.width > width {
                rows.append(row)
                row = Row()
            }
            row.width += (row.items.isEmpty ? 0 : spacing) + size.width
            row.height = max(row.height, size.height)
            row.items.append((index, size))
        }
        if !row.items.isEmpty { rows.append(row) }
        return rows
    }
}
