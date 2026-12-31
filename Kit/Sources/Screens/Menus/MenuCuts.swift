import Catalog
import Ink
import SwiftUI

extension MenuCompositionScene {
    var cutPaper: some View {
        let grid = cutGrid
        return ZStack {
            if let credit, let slot = grid.signature { credit.cutout(slot) }
            ForEach(entries.indices, id: \.self) { i in
                cutCell(entries[i], index: i, in: grid.cells[i])
            }
        }
        .frame(width: 440, height: 744)
    }

    private func cutCell(_ entry: MenuEntry, index: Int, in rect: CGRect) -> some View {
        let colours = ["#0F494D", "#557C96", "#BD3A2C", "#DAA446", "#1F343D", "#728566"]
        let stock = RGB(hex: colours[index]).mix(entry.pigment, 0.09)
        let upright = rect.width < 200 && rect.height > rect.width * 1.16 && entry.upright && !entry.needsKey
        let wide = rect.width > rect.height * 1.35
        let plate = MenuPlate(entry.recipe, cutPaper: stock)
        return Group {
            if upright {
                HStack(alignment: .top, spacing: 0) {
                    title(entry, size: min(26, rect.width * 0.15), upright: true)
                        .frame(width: rect.width * 0.21, height: rect.height - 32, alignment: .top)
                        .padding(.top, 16).padding(.leading, 7)
                    plate.scaleEffect(1.12, anchor: .leading)
                }
            } else if wide {
                HStack(spacing: 2) {
                    title(entry, size: 31, lines: 3)
                        .frame(width: rect.width * 0.33, alignment: .leading)
                        .padding(.leading, 13)
                    plate
                }
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    title(entry, size: min(index == 0 ? 44 : 34, rect.width * 0.15))
                        .frame(maxWidth: .infinity, maxHeight: min(99, rect.height * 0.25), alignment: .leading)
                        .padding(.horizontal, 13)
                    plate.scaleEffect(index == 0 ? 1.05 : 1, anchor: .top)
                }
            }
        }
        .frame(width: rect.width - 2, height: rect.height - 2)
        .foregroundStyle(Color(hex: stock.luminance < 0.52 ? "#FBF1D9" : "#152023"))
        .background(stock.color)
        .clipped()
        .position(x: rect.midX, y: rect.midY)
    }

    /// The prototype reserves its own coloured block for the title, among the
    /// glasses. Its neighbour takes that space back whenever the title is hidden.
    private var cutGrid: (signature: CGRect?, cells: [CGRect]) {
        func cell(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
            CGRect(x: x, y: y, width: w, height: h)
        }
        let signed = credit != nil
        switch entries.count {
        case 1:
            let top: CGFloat = signed ? 108 : 0
            return (cell(0, 0, 440, top), [cell(0, top, 440, 744 - top)])
        case 2:
            let width: CGFloat = signed ? 291 : 440
            return (cell(width, 0, 440 - width, 352), [cell(0, 0, width, 352), cell(0, 352, 440, 392)])
        case 3:
            let top: CGFloat = signed ? 126 : 0
            return (cell(268, 0, 172, top),
                    [cell(0, 0, 268, 408), cell(268, top, 172, 408 - top), cell(0, 408, 440, 336)])
        case 4:
            let end: CGFloat = signed ? 263 : 391
            return (cell(255, end, 185, 391 - end),
                    [cell(0, 0, 255, 391), cell(255, 0, 185, end),
                     cell(0, 391, 185, 353), cell(185, 391, 255, 353)])
        case 5:
            let top: CGFloat = signed ? 433 : 307
            return (cell(0, 307, 176, top - 307),
                    [cell(0, 0, 268, 307), cell(268, 0, 172, 307), cell(0, top, 176, 744 - top),
                     cell(176, 307, 264, 227), cell(176, 534, 264, 210)])
        default:
            let top: CGFloat = signed ? 107 : 0
            return (cell(268, 0, 172, top),
                    [cell(0, 0, 268, 294), cell(268, top, 172, 294 - top),
                     cell(0, 294, 255, 218), cell(0, 512, 255, 232),
                     cell(255, 294, 185, 202), cell(255, 496, 185, 248)])
        }
    }
}
