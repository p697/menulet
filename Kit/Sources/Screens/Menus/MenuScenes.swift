import Catalog
import Engine
import Ink
import SwiftUI

extension MenuCompositionScene {
    /// One type size for the first drink, one for its companions.
    var poem: some View {
        let vertical = entries.allSatisfy { $0.upright && !$0.needsKey }
        return VStack(spacing: 20) {
            if month != nil {
                verses()
            } else if vertical {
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

    /// A month reads on: the first drink stays the large one, and the others follow it in as many verses as they need.
    private func verses() -> some View {
        let rest = Array(entries.dropFirst()), rows = MenuPigments.Crowd.rows(entries.count) - 2, across = rows == 1 ? 11 : rows == 2 ? 10 : 12
        // A figure stands among characters as one of them.
        let vertical = entries.allSatisfy { $0.name.count <= 9 && !$0.name.contains { $0.isLetter && !$0.unicodeScalars.allSatisfy(\.properties.isIdeographic) } }
        let high = 340 / CGFloat(max(1, rows))
        return Group {
            if vertical {
                HStack(alignment: .top, spacing: 14) {
                    VStack(spacing: 0) {
                        ForEach(0..<max(1, rows), id: \.self) { v in
                            HStack(alignment: .top, spacing: 0) {
                                ForEach((0..<across).reversed(), id: \.self) { c in
                                    Group { if v * across + c < rest.count { column(rest[v * across + c], size: rows == 1 ? 20 : rows == 2 ? 19 : 15.5, high: high - 26) } else { Color.clear } }
                                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                                        .padding(.top, CGFloat(c * 5 % 3) * 5)
                                }
                            }
                            .frame(height: high)
                        }
                    }
                    column(entries[0], size: 44, high: 330).frame(width: 60, alignment: .top)
                }
                .padding(.horizontal, 24)
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    title(entries[0], size: 34, lines: 1).frame(height: 42).layoutPriority(1)
                    let columns = rest.count > 12 ? 3 : 2, lines = (rest.count + columns - 1) / columns
                    HStack(alignment: .top, spacing: 14) {
                        ForEach(0..<columns, id: \.self) { c in
                            VStack(alignment: .leading, spacing: 0) {
                                ForEach(Array(rest.enumerated()).filter { $0.offset / lines == c }, id: \.offset) { _, entry in
                                    title(entry, size: columns == 3 ? 15 : 19, lines: 1).frame(height: 276 / CGFloat(max(lines, 8)), alignment: .leading)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
                .frame(maxHeight: .infinity, alignment: .top)
                .padding(.horizontal, 30)
            }
        }
    }

    private func column(_ entry: MenuEntry, size: CGFloat, high: CGFloat) -> some View {
        let size = min(size, high / CGFloat(max(1, entry.name.count)) / 1.16)
        return VStack(spacing: 0) {
            ForEach(Array(entry.name.enumerated()), id: \.offset) { _, letter in
                Text(verbatim: String(letter)).font(InkFont.menuTitle(size * type.scale)).frame(height: size * 1.16)
            }
        }
        .fixedSize()
        .anchorPreference(key: MenuNameFrames.self, value: .bounds) { [entry.id: $0] }
        .accessibilityElement(children: .ignore).accessibilityLabel(entry.name)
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
                if month == nil { glass(entry, in: plate) }
            }
            // A month's rows stand before one another, and may have no names at all.
            if month != nil {
                ForEach(print.plates.indices.sorted { print.plates[$0].midY < print.plates[$1].midY }, id: \.self) { glass(entries[$0], in: print.plates[$0]) }
            }
        }
    }

    /// The painted glass alone, lifted off its own sheet.
    private func glass(_ entry: MenuEntry, in plate: CGRect) -> some View {
        MenuPlate(entry.recipe, onTable: true, square: true, small: month != nil)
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
            if month == nil || entries.count <= MenuPigments.Crowd.named {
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
                        title(entries[i], size: month == nil ? 19 : 15.5)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .frame(minHeight: 41)
                .padding(.horizontal, 26)
            }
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

    private var rows: [[Int]] {
        if month != nil {
            let seats = MenuPigments.Crowd.seats(entries.count)
            var start = 0
            return MenuPigments.Crowd.shape(entries.count).map { count in defer { start += count }; return Array(seats[start..<(start + count)]) }
        }
        return switch entries.count {
        case 1: [[0]]
        case 2: [[0], [1]]
        case 3: [[0], [1, 2]]
        case 4: [[0, 1], [2, 3]]
        case 5: [[0, 1], [2], [3, 4]]
        default: [[0, 1], [2, 3], [4, 5]]
        }
    }

    /// A month's glasses crowd round the same table: as many rows as they need, each in the gaps of the one before it.
    private var crowded: [CGRect] {
        let rows = rows, last = rows.count - 1, foot = 575.0, back = 262.0, step = (foot - back) / Double(max(1, last))
        var seats = [CGRect](repeating: .zero, count: entries.count)
        for (r, row) in rows.enumerated() {
            // What stands further off is smaller.
            let near = 1 - 0.07 * Double(last - r), high = (rows.count < 4 ? 214.0 : rows.count < 5 ? 178 : 152) * near, span = 418 * near
            let even = (r > 0 && rows[r - 1].count == row.count) || (r < last && rows[r + 1].count == row.count)
            let cell = span / (Double(row.count) + (even ? 0.5 : 0)), start = 220 - span / 2 + (even && r % 2 == 1 ? cell / 2 : 0)
            for (c, i) in row.enumerated() {
                let uneven = Double(entries[i].seed % 9) - 4
                seats[i] = CGRect(x: start + cell * Double(c) - cell * 0.03, y: back + step * Double(r) + uneven - high, width: cell * 1.06, height: high)
            }
        }
        return seats
    }

    var seats: [CGRect] {
        func seat(_ x: CGFloat,_ bottom: CGFloat,_ width: CGFloat,_ height: CGFloat) -> CGRect {
            CGRect(x: x-width/2, y: bottom-height, width: width, height: height)
        }
        if month != nil { return crowded }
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
