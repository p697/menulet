import Catalog
import Engine
import Ink
import SwiftUI

extension MenuCompositionScene {
    /// One type size for the first drink, one for its companions.
    var poem: some View {
        let vertical = entries.allSatisfy { $0.upright && !$0.needsKey }
        return VStack(spacing: 20) {
            if vertical {
                HStack(alignment: .top, spacing: 0) {
                    ForEach(entries.indices.reversed(), id: \.self) { i in
                        let size: CGFloat = i == 0 ? 53 : 28
                        title(entries[i], size: min(size, 248 / CGFloat(max(1,entries[i].name.count))), upright: true)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                            .padding(.top, CGFloat((i*35)%69))
                    }
                }
                .padding(.horizontal, 27)
            } else {
                VStack(alignment: .leading, spacing: 5) {
                    ForEach(entries.indices, id: \.self) { i in
                        title(entries[i], size: i == 0 ? 42 : 27)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: i.isMultiple(of: 2) ? .leading : .trailing)
                    }
                }
                .padding(.horizontal, 37)
            }
            HStack(alignment: .bottom, spacing: 12) {
                MenuPlate(entries[0].recipe)
                VStack(alignment: .trailing, spacing: 11) {
                    if let credit { credit.seal }
                    entries[0].watercolour.mask { CoastArt("menu-bloom-0") }
                        .frame(width: 36, height: 36)
                }
                .frame(maxWidth: credit == nil ? 36 : 126, alignment: .trailing)
                .padding(.bottom, 4)
            }
            .frame(width: 372, height: 335)
            .padding(.bottom, 19)
        }
        .padding(.top, 58)
    }

    /// Late light through every glass: its colour runs along the cloth from the glass's own foot, with the name in it.
    var shadows: some View {
        painting { print in
            ForEach(print.marks, id: \.drink) { mark in
                let entry = entries[mark.drink], length = mark.size.width * 440, breadth = mark.size.height * 440, plate = print.plates[mark.drink]
                plainWash(print, mark)
                Group {
                    if entry.upright && !entry.needsKey {
                        title(entry, size: mark.type * 440, upright: true).frame(width: breadth, height: length + 12)
                    } else {
                        title(entry, size: mark.type * 440).frame(width: length + 12, height: breadth).rotationEffect(.degrees(90))
                    }
                }
                .foregroundStyle(theme.isNight ? theme.ink : mark.color.color)
                .rotationEffect(.degrees(mark.angle))
                .position(x: mark.center.x * 440, y: mark.center.y * 440)
                glass(entry, in: plate)
            }
        }
    }

    /// The painted glass alone, lifted off its own sheet.
    private func glass(_ entry: MenuEntry, in plate: CGRect) -> some View {
        MenuPlate(entry.recipe, onTable: true, square: true)
            .frame(width: plate.width * 440, height: plate.height * 440)
            .position(x: plate.midX * 440, y: plate.midY * 440)
    }

    /// Room, window, table. The document order reads back to front, left to right.
    var gathering: some View {
        VStack(alignment: .leading, spacing: 0) {
            portrait
                .frame(width: 440, height: 625, alignment: .top)
                .clipped()
            if let credit {
                credit.block(size: 29)
                    .padding(.horizontal, 26)
                    .padding(.bottom, 13)
            }
            ForEach(rows.indices, id: \.self) { index in
                HStack(alignment: .firstTextBaseline, spacing: 11) {
                    if rows.count > 1 {
                        Text(verbatim: rowName(index))
                            .font(InkFont.menuBody(15))
                            .foregroundStyle(theme.inkSoft)
                            .lineLimit(2).minimumScaleFactor(0.65)
                            .frame(width: 69, alignment: .leading)
                    }
                    ForEach(rows[index], id: \.self) { i in
                        title(entries[i], size: 19)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .frame(minHeight: 41)
                .padding(.horizontal, 26)
            }
            if credit == nil { Spacer().frame(height: 10) }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func rowName(_ index: Int) -> String {
        if index == 0 { return L10n.tr("后排") }
        return index == rows.count - 1 ? L10n.tr("前排") : L10n.tr("中排")
    }

    private var portrait: some View {
        painting { print in
            // Back row first, so nobody's glass is drawn over the one in front.
            ForEach(entries.indices.sorted { seats[$0].maxY < seats[$1].maxY }, id: \.self) { i in
                glass(entries[i], in: print.plates[i])
            }
        }
    }

    private var rows: [Range<Int>] {
        switch entries.count {
        case 1: [0..<1]
        case 2: [0..<1, 1..<2]
        case 3: [0..<1,1..<3]
        case 4: [0..<2,2..<4]
        case 5: [0..<2,2..<3,3..<5]
        default: [0..<2,2..<4,4..<6]
        }
    }

    var seats: [CGRect] {
        func seat(_ x: CGFloat,_ bottom: CGFloat,_ width: CGFloat,_ height: CGFloat) -> CGRect {
            CGRect(x: x-width/2, y: bottom-height, width: width, height: height)
        }
        switch entries.count {
        case 1: return [seat(220,572,360,540)]
        case 2: return [seat(145,457,240,416),seat(310,568,220,378)]
        case 3: return [seat(174,366,287,342),seat(117,568,213,282),seat(320,503,202,326)]
        case 4: return [seat(132,328,205,278),seat(319,308,196,279),
                        seat(97,565,177,311),seat(269,516,194,277)]
        case 5: return [seat(92,303,150,249),seat(324,273,152,238),seat(211,403,154,256),
                        seat(110,569,180,284),seat(329,534,157,270)]
        default: return [seat(131,244,160,211),seat(312,241,149,213),seat(76,393,138,214),
                         seat(364,397,135,218),seat(155,572,167,278),seat(295,550,139,241)]
        }
    }

}
