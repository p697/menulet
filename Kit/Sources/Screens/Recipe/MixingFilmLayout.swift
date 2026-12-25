import Ink
import SwiftUI

/// A narrow film stacks its captions below the scene; a wide film places them beside the bar.
struct MixingFilmLayout: Layout {
    var allowsColumns = true
    var sceneAspectRatio: CGFloat
    var availableHeight: CGFloat?
    /// iPhone Duo's fold: the scene keeps to one side of it, the captions and controls to the other.
    var fold = PaperFold()
    private let spacing: CGFloat = 10

    /// Between the scene and the captions beside it.
    private var gap: CGFloat { fold.span.map { $0.upperBound - $0.lowerBound } ?? 30 }
    /// Under the scene.
    private var drop: CGFloat { fold.bend.map { $0.upperBound - $0.lowerBound + 14 } ?? spacing }

    private func sizes(width: CGFloat, subviews: Subviews) -> (Bool, [CGSize]) {
        guard !subviews.isEmpty else { return (false, []) }
        // A sheet taller than it is wide keeps the captions under the scene.
        let wide = fold.span != nil || (allowsColumns && width >= 780 && width > (availableHeight ?? 0))
        let sceneWidth = fold.span?.lowerBound ?? (wide ? (width - 30) * 0.62 : width)
        let wordsWidth = wide ? width - sceneWidth - gap : width
        let footer = subviews.dropFirst().map { $0.sizeThatFits(ProposedViewSize(width: wordsWidth, height: nil)) }
        // The replay and follow buttons already reserve their own safe area.
        // Measure the real captions and transport first, so smaller phones
        // keep a visible scrubber. Large type can still scroll when needed.
        let controls = wide ? 0 : footer.reduce(0) { $0 + $1.height + spacing }
        let ideal = sceneWidth / sceneAspectRatio
        if let bend = fold.bend { return (false, [CGSize(width: width, height: bend.lowerBound)] + footer) }
        let height = availableHeight.map { min(ideal, max(225, $0 - controls)) } ?? ideal
        return (wide, [CGSize(width: sceneWidth, height: height)] + footer)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 360
        let (wide, sizes) = sizes(width: width, subviews: subviews)
        let footer = sizes.dropFirst().reduce(0) { $0 + $1.height } + CGFloat(max(0, sizes.count - 2)) * spacing
        return CGSize(width: width, height: wide ? max(sizes.first?.height ?? 0, footer) : (sizes.first?.height ?? 0) + (sizes.count > 1 ? drop : 0) + footer)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let (wide, sizes) = sizes(width: bounds.width, subviews: subviews)
        // Beside the scene, the captions sit level with its middle.
        let words = sizes.dropFirst().reduce(0) { $0 + $1.height } + CGFloat(max(0, sizes.count - 2)) * spacing
        var y = bounds.minY + (wide ? max(0, (min(bounds.height, sizes.first?.height ?? 0) - words) / 2) : 0)
        for (index, subview) in subviews.enumerated() {
            let x = wide && index > 0 ? bounds.minX + sizes[0].width + gap : bounds.minX
            subview.place(at: CGPoint(x: x, y: index == 0 ? bounds.minY : y), anchor: .topLeading, proposal: ProposedViewSize(sizes[index]))
            if index > 0 { y += sizes[index].height + spacing } else if !wide { y += sizes[0].height + drop }
        }
    }
}

/// The names of a film's chapters over its line, each where its chapter begins. Names that would touch move along, and
/// when the line is too short for all of them they share it evenly and wrap.
struct StageRow: Layout {
    /// Where each chapter begins, from 0 to 1.
    let starts: [Double]
    private let gap: CGFloat = 10

    static func places(starts: [Double], widths: [CGFloat], in width: CGFloat, gap: CGFloat) -> [CGFloat]? {
        guard starts.count == widths.count, widths.reduce(0, +) + gap * CGFloat(max(0, widths.count - 1)) <= width else { return nil }
        var places: [CGFloat] = [], least: CGFloat = 0
        for (start, own) in zip(starts, widths) {
            places.append(max(least, width * start))
            least = places[places.count - 1] + own + gap
        }
        var most = width
        for index in places.indices.reversed() {
            places[index] = min(places[index], most - widths[index])
            most = places[index] - gap
        }
        return places
    }

    private func arrange(_ subviews: Subviews, _ width: CGFloat) -> [(x: CGFloat, size: CGSize)] {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        if let places = Self.places(starts: starts, widths: sizes.map(\.width), in: width, gap: gap) { return Array(zip(places, sizes)) }
        let column = (width - gap * CGFloat(max(0, subviews.count - 1))) / CGFloat(max(1, subviews.count))
        return subviews.enumerated().map { (CGFloat($0) * (column + gap), CGSize(width: column, height: $1.sizeThatFits(ProposedViewSize(width: column, height: nil)).height)) }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 320
        return CGSize(width: width, height: arrange(subviews, width).map(\.size.height).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, place) in zip(subviews, arrange(subviews, bounds.width)) {
            subview.place(at: CGPoint(x: bounds.minX + place.x, y: bounds.maxY), anchor: .bottomLeading, proposal: ProposedViewSize(place.size))
        }
    }
}
