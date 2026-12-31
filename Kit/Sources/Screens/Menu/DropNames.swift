import SwiftUI

/// The names of a few drops on the colour card, each beside its own: to the right where there is room, else to the left, below or above,
/// and never over another name or another of the drops.
struct DropNames: Layout {
    /// How many can be named without filling the sheet with words.
    static let few = 6

    let centers: [CGPoint]
    let cell: CGFloat
    let sheet: CGRect

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let places = Self.places(for: subviews.map { $0.sizeThatFits(ProposedViewSize(width: sheet.width * 0.6, height: nil)) }, at: centers, cell: cell, sheet: sheet)
        for (view, place) in zip(subviews, places) {
            view.place(at: CGPoint(x: bounds.minX + place.minX, y: bounds.minY + place.minY), proposal: ProposedViewSize(place.size))
        }
    }

    static func places(for sizes: [CGSize], at centers: [CGPoint], cell: CGFloat, sheet: CGRect) -> [CGRect] {
        let drops = centers.map { CGRect(x: $0.x - cell / 2, y: $0.y - cell / 2, width: cell, height: cell) }
        var taken: [CGRect] = []
        for (size, center) in zip(sizes, centers) {
            let half = cell / 2 + 1, beside = center.y - size.height / 2
            let centred = min(max(center.x - size.width / 2, sheet.minX), sheet.maxX - size.width)
            let below = center.y + half, above = center.y - half - size.height
            var corners: [CGPoint] = [CGPoint(x: center.x + half, y: beside), CGPoint(x: center.x - half - size.width, y: beside),
                                      CGPoint(x: centred, y: below), CGPoint(x: centred, y: above)]
            // Two in one corner of the sheet: a row further away is still nearer than on top of each other.
            for step in [cell, cell * 2] { corners += [CGPoint(x: centred, y: below + step), CGPoint(x: centred, y: above - step)] }
            let choices: [CGRect] = corners.map { CGRect(origin: $0, size: size) }
            func isFree(_ place: CGRect) -> Bool {
                guard place.minX >= sheet.minX - 6, place.maxX <= sheet.maxX + 6 else { return false }
                return !taken.contains { $0.intersects(place) } && !drops.contains { $0.insetBy(dx: 2, dy: 2).intersects(place) }
            }
            taken.append(choices.first(where: isFree) ?? choices[0])
        }
        return taken
    }
}
