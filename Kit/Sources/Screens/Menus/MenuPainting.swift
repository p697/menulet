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

    private var groups: [[MenuEntry]] { Self.groups(entries, menu) }

    private static func groups(_ entries: [MenuEntry], _ menu: DrinkMenu) -> [[MenuEntry]] {
        let most = menu.designOptions.month == nil ? menu.selectedPosterStyle.capacity : max(1, entries.count)
        return stride(from: 0, to: entries.count, by: most).map { Array(entries[$0..<min(entries.count, $0 + most)]) }
    }

    /// The paint of one page, laid out to dry before the page is needed.
    static func dry(_ menu: DrinkMenu, _ drinks: [DrinkMenu.Drink], catalog: Catalog, mirrored: Bool, press: MenuPress, for need: MenuPigments.Need = .page) async {
        let style = menu.selectedPosterStyle
        guard style.isPicture || [.dusk, .swatch, .light, .group].contains(style) else { return }
        let groups = groups(drinks.map { MenuEntry($0, in: menu, catalog: catalog) }, menu)
        for (index, group) in groups.enumerated() where !Task.isCancelled {
            // Only these carry their title inside the paint.
            let credit = style.isPicture && index == 0 ? MenuCredit(menu) : nil
            let scene = MenuCompositionScene(entries: group, style: style, paper: menu.selectedPaper, credit: credit, month: menu.designOptions.month)
            _ = await MenuPigments.printed(scene.order(mirrored: mirrored, press: press.joining(groups.count)), for: need)
        }
    }

    @Environment(\.menuPress) private var press

    var body: some View {
        let groups = groups
        let style = menu.selectedPosterStyle
        let credit = MenuCredit(menu)
        let inline = style == .group || style.isPicture || ((style == .cut || style == .poem) && credit?.compact == true)
        VStack(alignment: .leading, spacing: 0) {
            if style == .light, let credit {
                credit.block(size: 32).padding(.horizontal, 26).padding(.top, 23)
            }
            ForEach(groups.indices, id: \.self) { index in
                let signed = style == .poem ? index == groups.count - 1 : index == 0
                MenuCompositionScene(entries: groups[index], style: style, paper: menu.selectedPaper, credit: signed && inline ? credit : nil, month: menu.designOptions.month)
                    .environment(\.menuPress, press.joining(groups.count))
                    .frame(width: 440, height: style == .group || style.isPicture ? nil : style.paintedHeight)
                    .clipShape(PaintedArea(beside: press.spare * 440))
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
                if typography.strength || typography.measures || entry.note != nil || (style.isPicture ? entry.overrunsPlate : entry.needsKey) {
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
        .padding(.bottom, noted ? max(47, style.apron) : style.apron)
        .frame(width: 440, alignment: .leading)
    }

    /// Whether anything is printed below the painting.
    private var noted: Bool {
        menu.date != nil || typography.strength || typography.measures || !menu.designOptions.caption.isEmpty
            || entries.contains { $0.note != nil || (menu.selectedPosterStyle.isPicture && $0.overrunsPlate) }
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

extension DrinkMenu.PosterStyle {
    /// The part of a painted page that holds paint, for a page 440 wide.
    var paintedHeight: Double {
        switch self { case .light: 708; case .group: 625; case _ where isPicture: 587; default: 744 }
    }
}

extension MenuEntry {
    var upright: Bool { name.unicodeScalars.allSatisfy { $0.properties.isIdeographic } }
    var needsKey: Bool { name.count > (upright ? 8 : 19) }
    /// Two lines on a plate hold more than a line on a wash.
    var overrunsPlate: Bool { name.count > (upright ? 14 : 34) }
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
    let paper: DrinkMenu.Paper
    let credit: MenuCredit?
    /// Which month this is the picture of, when it has more drinks than a menu page.
    var month: Int?
    @Environment(\.menuTypography) var type
    @Environment(\.inkTheme) var theme
    @Environment(\.layoutDirection) var direction
    @Environment(\.menuPress) var press
    @Environment(\.monthBefore) private var monthBefore

    var body: some View {
        ZStack {
            switch style {
            case .dusk: evening
            case .swatch: swatches
            case .poem: poem
            case .light: shadows
            case .group: gathering
            case .cut: cutPaper
            case .window: window
            case _ where style.isPicture: picture
            default: EmptyView()
            }
        }
    }

    @ViewBuilder func title(_ entry: MenuEntry, size: CGFloat, upright: Bool = false, lines: Int = 2,
                              font: Font? = nil, alignment: TextAlignment = .leading) -> some View {
        let vertical = upright && entry.upright && !entry.needsKey
        let name = vertical ? entry.name.map(String.init).joined(separator: "\n") : entry.name
        let text = Text(verbatim: name)
            .font(font ?? (InkFont.isLatin ? .custom(InkFont.serif, fixedSize: size * type.scale * 1.11) : InkFont.menuTitle(size * type.scale)))
            .lineLimit(vertical ? max(1, entry.name.count) : lines)
            .minimumScaleFactor(0.54)
            .multilineTextAlignment(vertical ? .center : alignment)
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

    private var mirrored: Bool { direction == .rightToLeft }

    /// A sheet of paint with something printed on it. Coordinates come in page widths and always run from the left.
    func painting(@ViewBuilder over: @escaping (MenuPrint) -> some View) -> some View {
        PigmentPage(order: order(mirrored: mirrored, press: press), before: before) { print in
            over(print)
            places(print)
        }
        .frame(width: 440, height: height)
    }

    private var before: MenuPigments.Order? {
        guard let month, let count = monthBefore, count < entries.count else { return nil }
        let old = MenuCompositionScene(entries: Array(entries.prefix(count)), style: style, paper: paper, credit: credit, month: MenuPigments.Crowd.rows(count) > 0 ? month : nil)
        return old.order(mirrored: mirrored, press: press)
    }

    func order(mirrored: Bool, press: MenuPress) -> MenuPigments.Order {
        let chairs = style == .group ? seats.map { $0.applying(.init(scaleX: 1 / 440, y: 1 / 440)) } : []
        return MenuPigments.Order(style, entries, height: height / 440, chairs: chairs, mirrored: mirrored, press: press, paper: paper,
                                  head: (sign?.foot ?? heading.map { $0.atFoot ? 9 : $0.height } ?? 9) / 440, tail: (heading.map { $0.atFoot ? $0.height : 0 } ?? 0) / 440, month: month)
    }

    /// Without a graphics device the names still stand on their own colours.
    @ViewBuilder func plainWash(_ print: MenuPrint, _ mark: MenuPrint.Mark) -> some View {
        if print.sheet == nil, !print.bare {
            entries[mark.drink].watercolour.opacity(0.75)
                .frame(width: mark.size.width * 440 + 26, height: mark.size.height * 440)
                .position(x: mark.center.x * 440, y: mark.center.y * 440)
        }
    }

    var evening: some View {
        painting { print in
            ForEach(print.marks, id: \.drink) { mark in
                plainWash(print, mark)
                title(entries[mark.drink], size: mark.type * 440)
                    .foregroundStyle(mark.color.color)
                    .frame(width: 384, height: mark.size.height * 440, alignment: mirrored ? .trailing : .leading)
                    .position(x: 220, y: mark.center.y * 440)
            }
        }
    }

    var swatches: some View {
        painting { print in
            ForEach(print.marks, id: \.drink) { mark in
                plainWash(print, mark)
                title(entries[mark.drink], size: mark.type * 440)
                    .foregroundStyle(theme.isNight ? theme.ink : mark.color.color)
                    .frame(width: mark.size.width * 440 + 10, height: mark.size.height * 440 + 6)
                    .rotationEffect(.degrees(mark.angle))
                    .position(x: mark.center.x * 440, y: mark.center.y * 440)
            }
        }
    }
}

/// The page's own height, and as much paper beside it as the paint may use.
private struct PaintedArea: Shape {
    let beside: CGFloat
    func path(in rect: CGRect) -> Path { Path(rect.insetBy(dx: -beside, dy: 0)) }
}
