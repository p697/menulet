import Catalog
import Engine
import Ink
import SwiftUI

/// Print at document size. All interactive, on-shelf and export renderings share these plates.
/// Each movement fits its own sheet. An explicitly requested long image joins several movements.
struct MenuPainting: View {
    let menu: DrinkMenu
    let entries: [MenuEntry]
    @Environment(\.menuTypography) private var typography
    @Environment(\.inkTheme) private var theme

    private var groups: [[MenuEntry]] {
        let capacity = menu.selectedPosterStyle.capacity
        return stride(from: 0, to: entries.count, by: capacity).map { start in
            Array(entries[start..<min(entries.count, start + capacity)])
        }
    }

    var body: some View {
        let groups = groups
        let style = menu.selectedPosterStyle
        let credit = MenuCredit(menu)
        let inline = style == .group || ((style == .cut || style == .poem) && credit?.compact == true)
        VStack(alignment: .leading, spacing: 0) {
            if style == .light, let credit {
                credit.block(size: 32).padding(.horizontal, 26).padding(.top, 23)
            }
            ForEach(groups.indices, id: \.self) { index in
                let signed = style == .poem ? index == groups.count - 1 : index == 0
                MenuCompositionScene(entries: groups[index], style: style, credit: signed && inline ? credit : nil)
                    .frame(width: 440, height: style == .group ? nil : style == .light ? 708 : 744)
                    .clipped()
            }
            if !inline, style != .light, let credit {
                credit.block(size: 22).padding(.horizontal, 26).padding(.top, 15)
            }
            if let date = menu.date {
                Text(verbatim: L10n.date(date, template: "yMMMd"))
                    .font(InkFont.menuBody(13)).foregroundStyle(theme.inkSoft)
                    .padding(.horizontal, 26).padding(.top, 8)
            }
            // Print every requested line outside the image. Extremely long names also get
            // full-size text here, so the layout never drops a name to make the art fit.
            ForEach(entries) { entry in
                if typography.strength || typography.measures || entry.note != nil || entry.needsKey {
                    key(entry)
                }
            }
            if typography.strength {
                Text(L10n.tr("酒精度为估算值，实际随用料和融水变化。"))
                    .font(InkFont.menuBody(12)).foregroundStyle(theme.inkSoft)
                    .padding(.horizontal, 26).padding(.top, 14)
            }
            if !menu.designOptions.caption.isEmpty {
                Text(verbatim: menu.designOptions.caption).font(InkFont.menuBody(15))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 26).padding(.top, 20)
            }
        }
        .padding(.bottom, 54)
        .frame(width: 440, alignment: .leading)
    }

    private func key(_ entry: MenuEntry) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: entry.name).font(InkFont.menuTitle(18 * typography.scale))
                if typography.strength {
                    Spacer(minLength: 8)
                    Text(verbatim: entry.strength).font(InkFont.menuBody(14 * typography.scale))
                }
            }
            if let note = entry.note {
                Text(verbatim: note).font(InkFont.menuBody(14 * typography.scale))
            }
            if typography.measures {
                Text(amounts: entry.composition, size: 14 * typography.scale, artwork: true)
                    .font(InkFont.menuBody(14 * typography.scale)).foregroundStyle(theme.inkSoft)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 26).padding(.top, 20 * typography.spacing)
    }
}

extension MenuEntry {
    var upright: Bool { name.unicodeScalars.allSatisfy { $0.properties.isIdeographic } }
    var needsKey: Bool { name.count > (upright ? 8 : 19) }
    var pigment: RGB { ink(wash) }

    /// Expand the undertone of transparent drinks; don't leave holes in a pale menu.
    func ink(_ color: String) -> RGB {
        let c = RGB(hex: color)
        if c.saturation < 0.10 && c.luminance > 0.81 {
            if c.b >= c.r || c.g > c.r {
                return RGB(hex: "#A5BED1").mix(c.vivid, 0.08)
            }
            return RGB(hex: "#D9B779").mix(c.vivid, 0.28)
        }
        if c.luminance > 0.78 { return c.mix(c.vivid, 0.75) }
        return c.mix(RGB(hex: "#270E0D"), c.luminance < 0.35 ? 0 : 0.07)
    }

    var watercolour: LinearGradient {
        let colors = recipe.look.colors.reversed().map { ink($0).color }
        return LinearGradient(colors: colors.isEmpty ? [pigment.color] : colors,
                              startPoint: .top, endPoint: .bottom)
    }
}

struct MenuCompositionScene: View {
    let entries: [MenuEntry]
    let style: DrinkMenu.PosterStyle
    let credit: MenuCredit?
    @Environment(\.menuTypography) var type
    @Environment(\.inkTheme) var theme
    @Environment(\.layoutDirection) var direction

    var body: some View {
        ZStack {
            switch style {
            case .dusk: evening
            case .swatch: swatches
            case .poem: poem
            case .light: shadows
            case .group: gathering
            case .cut: cutPaper
            default: EmptyView()
            }
        }
    }

    @ViewBuilder func title(_ entry: MenuEntry, size: CGFloat, upright: Bool = false, lines: Int = 2) -> some View {
        let vertical = upright && entry.upright && !entry.needsKey
        let name = vertical ? entry.name.map(String.init).joined(separator: "\n") : entry.name
        let text = Text(verbatim: name)
            .font(InkFont.isLatin ? .custom(InkFont.serif, fixedSize: size * type.scale * 1.11)
                                  : InkFont.menuTitle(size * type.scale))
            .lineLimit(vertical ? max(1, entry.name.count) : lines)
            .minimumScaleFactor(0.54)
            .multilineTextAlignment(vertical ? .center : .leading)
            .contentShape(.rect)
            .anchorPreference(key: MenuNameFrames.self, value: .bounds) { [entry.id: $0] }
            .accessibilityLabel(entry.name)
        if let select = type.select {
            text.onTapGesture { select(entry.id) }
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { select(entry.id) }
        } else {
            // In the library, the full-size hit target over the scaled ink owns this name.
            text
        }
    }

    /// The day ends in a narrow horizon. The list reads in the order the host gave it.
    private func band(_ index: Int) -> CGRect {
        let n = entries.count
        let weights: [CGFloat] = [1.43,1.06,0.93,0.87,1.03,0.92,1.01]
        let total = weights.prefix(n).reduce(0,+)
        let unit = 732 / total
        return CGRect(x: 0, y: weights.prefix(index).reduce(0,+) * unit, width: 440,
                      height: unit * weights[index])
    }

    private func pigmentBand(_ entry: MenuEntry, _ index: Int) -> some View {
        let row = band(index)
        let height = row.height * 1.56
        let mask = "menu-wash-\(index % 2)"
        return ZStack {
            entry.watercolour
                .mask { CoastArt(mask).scaleEffect(x: index % 3 == 1 ? -1 : 1, y: 1) }
            entry.pigment.color.opacity(0.67)
                .mask { CoastArt("menu-wash-\(1-index%2)").scaleEffect(x: -1, y: 0.97) }
                .blendMode(.multiply)
        }
        .frame(width: 440, height: height)
        .position(x: row.midX, y: row.midY)
        .allowsHitTesting(false)
    }

    var evening: some View {
        ZStack {
            ForEach(entries.indices, id: \.self) { i in
                pigmentBand(entries[i], i)
            }
            let horizon = entries.count > 1 ? band(entries.count-1).minY : 546
            let seam = min(282, 1100 / CGFloat(entries.count))
            ForEach(entries.indices, id: \.self) { i in
                let row = band(i)
                if i > 0 {
                    entries[i].pigment.color
                        .mask { CoastArt("menu-ridge-\(i%2)") }
                        .scaleEffect(x: i%3 == 0 ? -1 : 1, y: 1)
                        .frame(width: 440,height: seam)
                        .opacity(0.52)
                        .blendMode(.multiply)
                        .position(x: 220,y: row.minY + 0.08*seam)
                }
            }
            let sky = entries[0].pigment.mix(RGB(hex: "#9DB9CE"), 0.76)
            sky.color.mask { CoastArt("menu-ridge-1").scaleEffect(x: -1,y: -1) }
                .frame(width: 440,height: 201)
                .position(x: 220,y: -18)
            // The wash has feathered top/bottom edges but keeps pigment at both sides.
            // Let those edges fall outside the sheet, even when the gradient mirrors.
            LinearGradient(stops: [.init(color: .clear, location: 0.46),
                                   .init(color: .white.opacity(0.68), location: 0.86),
                                   .init(color: .white.opacity(0.46), location: 1)],
                           startPoint: .leading, endPoint: .trailing)
                .mask { CoastArt("menu-wash-1") }
                .frame(width: 450, height: 36)
                .position(x: 220, y: horizon - 6)
            CoastArt("menu-ripples")
                .frame(width: 440,height: 121)
                .position(x: 220,y: horizon+36)
            CoastArt("menu-ripples").scaleEffect(x: 1, y: -1)
                .frame(width: 440, height: 36)
                .position(x: 220, y: horizon - 36)
            ForEach(entries.indices, id: \.self) { i in
                let row = band(i), entry = entries[i]
                let bright = entry.pigment.luminance > 0.465
                title(entry, size: min(55, row.height * 0.36))
                    .foregroundStyle(Color(hex: bright ? "#13211D" : "#FFFBF1"))
                    .frame(width: 382, height: row.height * 0.72, alignment: .leading)
                    .position(x: row.midX, y: row.midY)
            }
        }
        .frame(width: 440, height: 744)
        .mask(alignment: .top) {
            VStack(spacing: 0) {
                Color.white.frame(height: 676)
                CoastArt("menu-wash-1").frame(width: 440, height: 146).offset(y: -77)
            }.frame(height: 744, alignment: .top)
        }
    }

    private struct Dot {
        let x, y, diameter: CGFloat
        init(_ x: CGFloat, _ y: CGFloat, _ diameter: CGFloat) {
            self.x = x; self.y = y; self.diameter = diameter
        }
    }

    private var layout: [Dot] {
        switch entries.count {
        case 1: [.init(202,288,520)]
        case 2: [.init(293,152,375), .init(95,502,281)]
        case 3: [.init(324,124,362), .init(74,216,183), .init(185,534,286)]
        case 4: [.init(313,116,362), .init(70,203,171), .init(155,504,235), .init(335,551,192)]
        case 5: [.init(314,94,389), .init(78,183,169), .init(143,457,188), .init(49,546,120), .init(339,594,189)]
        case 6: [.init(308,91,325), .init(65,152,174), .init(120,393,177), .init(319,380,155), .init(317,601,204), .init(90,580,126)]
        default: [.init(318,102,294), .init(72,160,154), .init(46,365,116), .init(179,342,160), .init(341,391,134), .init(110,576,187), .init(308,611,145)]
        }
    }

    private func spot(_ entry: MenuEntry, _ dot: Dot) -> some View {
        let size = dot.diameter
        return ZStack {
            entry.watercolour.mask {
                CoastArt("menu-bloom-\(entry.seed % 2)")
                    .rotationEffect(.degrees(Double(entry.seed % 180)))
            }
            .frame(width: size, height: size)
            .scaleEffect(x: 1.05, y: 0.97)
            .position(x: dot.x, y: dot.y)
            entry.watercolour.mask { CoastArt("menu-bloom-1") }
                .frame(width: size*0.83, height: size*0.64)
                .blur(radius: size*0.026)
                .opacity(0.47).blendMode(.multiply)
                .position(x: dot.x+size*0.055, y: dot.y+size*0.13)
            ForEach(0..<4, id: \.self) { n in
                let a = Double((entry.seed % 314) + UInt64(n*13)) * 0.1
                let r = size * (0.46 + CGFloat(n)*0.024)
                let side = CGFloat(n == 1 ? 7 : n + 2)
                entry.pigment.color.mask { CoastArt("menu-bloom-1") }
                    .frame(width: side, height: side)
                    .position(x: dot.x + r*cos(a), y: dot.y + r*sin(a))
            }
        }
        .allowsHitTesting(false)
    }

    private func caption(_ index: Int, dot: Dot, x: CGFloat) -> CGPoint {
        switch (entries.count, index) {
        case (5,2): return CGPoint(x: 305,y: 435)
        case (5,3): return CGPoint(x: 91,y: 640)
        case (7,2): return CGPoint(x: 78,y: 477)
        case (7,3): return CGPoint(x: 208,y: 449)
        case (7,4): return CGPoint(x: 356,y: 486)
        default: return CGPoint(x: x,y: min(710, dot.y + dot.diameter*0.46 + 28))
        }
    }

    var swatches: some View {
        let dots = layout
        return ZStack {
            ForEach(entries.indices, id: \.self) { i in
                spot(entries[i], dots[i]).blendMode(theme.isNight ? .normal : .multiply)
            }
            ForEach(entries.indices, id: \.self) { i in
                let dot = dots[i]
                let width = min(394, entries.count == 1 ? 383 : dot.diameter + 25, entries.count < 5 ? 211 : (i == 0 ? 230 : 143))
                let x = min(max(16 + width/2, dot.x), 424 - width/2)
                let position = caption(i, dot: dot, x: x)
                title(entries[i], size: i == 0 ? 31 : 21)
                    .frame(width: width, height: 47)
                    .position(position)
            }
        }
        .frame(width: 440, height: 744)
    }
}
