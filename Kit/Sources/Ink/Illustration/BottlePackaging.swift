import SwiftUI

/// Packaging in the same 60 × 100 space as the bottle silhouettes. Paper labels use
/// the same light ink strokes and colour band as the original spirit bottles.
extension BottleRenderer {
    static func finishCan(_ parts: inout Parts) {
        var side = Path()
        side.move(to: CGPoint(x: 39.5, y: 43))
        side.addQuadCurve(to: CGPoint(x: 39.5, y: 94), control: CGPoint(x: 41.5, y: 69))
        side.addLine(to: CGPoint(x: 43, y: 92))
        side.addLine(to: CGPoint(x: 43, y: 44))
        side.closeSubpath()
        parts.fills.append((side, .shade))
        // Rolled aluminium edges, with an inset lid and a small pull ring.
        parts.fills.append((Path(ellipseIn: CGRect(x: 18, y: 37.5, width: 24, height: 5)), .metal))
        parts.details.append(Path(ellipseIn: CGRect(x: 20, y: 38.5, width: 20, height: 2.7)))
        parts.details.append(Path(ellipseIn: CGRect(x: 27.5, y: 38.5, width: 5, height: 2.5)))
        var foot = Path()
        foot.move(to: CGPoint(x: 18, y: 92.5))
        foot.addQuadCurve(to: CGPoint(x: 42, y: 92.5), control: CGPoint(x: 30, y: 96))
        foot.addLine(to: CGPoint(x: 41, y: 96))
        foot.addQuadCurve(to: CGPoint(x: 19, y: 96), control: CGPoint(x: 30, y: 99))
        foot.closeSubpath()
        parts.fills.append((foot, .metal))
        parts.details.append(foot)

        addPaperLabel(to: &parts, in: CGRect(x: 20.5, y: 59.5, width: 19, height: 20))
    }

    static func finishCarton(_ parts: inout Parts) {
        // A folded side, not a house-shaped flat cutout. Preserve the existing pouring tip.
        var side = Path()
        side.move(to: CGPoint(x: 38.5, y: 40))
        side.addLine(to: CGPoint(x: 30, y: 28))
        side.addLine(to: CGPoint(x: 44, y: 40))
        side.addLine(to: CGPoint(x: 44, y: 96))
        side.addLine(to: CGPoint(x: 38.5, y: 96))
        side.closeSubpath()
        parts.fills.append((side, .shade))
        var fold = Path()
        fold.move(to: CGPoint(x: 30, y: 28))
        fold.addLine(to: CGPoint(x: 38.5, y: 40))
        fold.addLine(to: CGPoint(x: 38.5, y: 96))
        parts.details.append(fold)

        addPaperLabel(to: &parts, in: CGRect(x: 19, y: 59, width: 16.5, height: 23))
    }

    static func finishJar(_ parts: inout Parts) {
        addPaperLabel(to: &parts, in: CGRect(x: 19, y: 67, width: 22, height: 17))
        // A few lid ribs, not a dense barcode that turns to noise in the picker.
        for x: CGFloat in [20, 25, 30, 35, 40] {
            var rib = Path()
            rib.move(to: CGPoint(x: x, y: 48.5))
            rib.addLine(to: CGPoint(x: x, y: 52))
            parts.capDetails.append(rib)
        }
    }

    static func addPaperLabel(to parts: inout Parts, in box: CGRect) {
        let paper = Path(roundedRect: box, cornerRadius: 1.3)
        parts.fills.append((paper, .label))
        parts.details.append(paper)

        // These open strokes go through the same pressure, taper and wobble as the
        // gin/vodka labels. Leave them suggestive rather than drawing a logo or type.
        for i in 0..<2 {
            let y = box.minY + box.height * (i == 0 ? 0.22 : 0.42)
            var line = Path()
            line.move(to: CGPoint(x: box.minX + 2.8, y: y))
            line.addQuadCurve(to: CGPoint(x: box.minX + box.width * (i == 0 ? 0.8 : 0.61), y: y + 0.15),
                              control: CGPoint(x: box.midX, y: y - 0.25))
            parts.details.append(line)
        }
        // A small uneven wash echoes the bottles' colour band without a hard emblem.
        let y = box.minY + box.height * 0.65
        var band = Path()
        band.move(to: CGPoint(x: box.minX + 0.5, y: y))
        band.addQuadCurve(to: CGPoint(x: box.maxX - 0.5, y: y + 0.2),
                          control: CGPoint(x: box.midX, y: y - 0.25))
        band.addLine(to: CGPoint(x: box.maxX - 0.5, y: y + box.height * 0.14))
        band.addQuadCurve(to: CGPoint(x: box.minX + 0.5, y: y + box.height * 0.13),
                          control: CGPoint(x: box.midX, y: y + box.height * 0.18))
        band.closeSubpath()
        parts.fills.append((band, .accent))
    }
}
