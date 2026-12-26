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

    /// Each wet shadow starts at its own glass's foot and follows the same late afternoon light.
    var shadows: some View {
        let breadth = 366 / CGFloat(entries.count)
        let base: CGFloat = entries.count > 4 ? 188 : 228
        return ZStack {
            ForEach(entries.indices, id: \.self) { i in
                let entry = entries[i]
                let x = 19 + (CGFloat(i)+0.5)*breadth
                let angle = -6.8 - 2.4 * (x-170)/170
                let length = 682 - base - CGFloat(entry.seed % 47)
                ZStack {
                    entry.watercolour.mask { CoastArt("menu-ray") }
                        .frame(width: min(breadth*1.04,125),height: length)
                    if entry.upright && !entry.needsKey {
                        title(entry, size: min(28,breadth*0.38), upright: true)
                            .frame(width: breadth-6,height: length*0.74)
                    } else {
                        title(entry, size: 25)
                            .frame(width: length-64,height: breadth-8)
                            .rotationEffect(.degrees(90))
                    }
                }
                .frame(width: breadth, height: length)
                .rotationEffect(.degrees(angle),anchor:.top)
                .position(x: x, y: base+length/2)
                let height = min(199, base - 15)
                MenuPlate(entry.recipe).frame(width: breadth * 0.87, height: height)
                    .position(x: x, y: base - height / 2)
            }
        }
        .frame(width: 440, height: 708)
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
        let wall = entries.map(\.pigment).min { $0.luminance < $1.luminance } ?? RGB(hex: "#94A0AA")
        let tint = wall.mix(RGB(hex: "#805B3C"), 0.71).color
        let seats = seats
        return ZStack {
            ZStack {
                tint.opacity(0.82)
                tint.mask { CoastArt("menu-wash-1").scaleEffect(1.5) }.blendMode(.multiply)
                LinearGradient(colors: [.clear,Color(hex: "#F0B578").opacity(0.54),.clear],startPoint:.bottomLeading,endPoint:.topTrailing)
                ForEach(0..<3, id: \.self) { i in
                    Color(hex: "#FFDC99").opacity(0.18).frame(width: 78,height: 890).blur(radius: 12)
                        .rotationEffect(.degrees(56))
                        .position(x: CGFloat(i)*211,y: 132)
                }
            }
            // The wet wall and the table both span the entire sheet. No hard
            // rectangle may intersect the irregular edge of the wash or a cast shadow.
            .frame(width: 440, height: 744)
            .mask { CoastArt("menu-wash-0").frame(width: 670, height: 586).position(x: 220, y: 8) }
            LinearGradient(stops: [.init(color: .clear, location: 0.20),
                                   .init(color: tint.opacity(0.21), location: 0.36),
                                   .init(color: Color(hex: "#FAC275").opacity(0.17), location: 0.57),
                                   .init(color: .clear, location: 0.83)],
                           startPoint: .top, endPoint: .bottom)
                .frame(width: 440, height: 744)
            ForEach(entries.indices, id: \.self) { i in
                let rect = seats[i]
                entries[i].pigment.mix(wall,0.38).color.opacity(0.55)
                    .mask { CoastArt("menu-bloom-0") }
                    .frame(width: rect.width*1.68, height: 39).blur(radius: 4)
                    .rotationEffect(.degrees(9))
                    .position(x: rect.midX+rect.width*0.45, y: rect.maxY+4)
                Ellipse().fill(wall.color.opacity(0.29))
                    .frame(width: rect.width * 0.63, height: 10).blur(radius: 3)
                    .position(x: rect.midX, y: rect.maxY)
            }
            // A back-row shadow must never wash across a glass in front of it.
            ForEach(entries.indices, id: \.self) { i in
                let rect = seats[i]
                MenuPlate(entries[i].recipe, onTable: true)
                    .frame(width: rect.width,height: rect.height)
                    .position(x: rect.midX,y: rect.midY)
            }
        }
        .frame(width: 440,height: 744)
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

    private var seats: [CGRect] {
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
