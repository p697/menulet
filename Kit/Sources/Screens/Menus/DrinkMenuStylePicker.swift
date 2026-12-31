import Catalog
import Engine
import Ink
import SwiftUI

/// Visual choices for artwork, not a text tab bar. Samples are cheap vector thumbnails on the paper each template
/// would print on, not full exports. Two trays: the paintings, and the plain ones.
public struct DrinkMenuStylePicker: View {
    let compact: Bool
    /// The plain list, and the older template a menu may still be printed in.
    let older: [DrinkMenu.PosterStyle]
    /// Whether the paper can be chosen as well. A month has none of its own.
    let choosesPaper: Bool
    @Binding var menu: DrinkMenu
    @State private var plain: Bool
    @Environment(\.inkTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduced
    @ScaledMetric(relativeTo: .caption) private var optionWidth: CGFloat = 90

    public init(menu: Binding<DrinkMenu>, compact: Bool = false, older: [DrinkMenu.PosterStyle] = [], choosesPaper: Bool = false) {
        _menu = menu; self.compact = compact; self.older = older; self.choosesPaper = choosesPaper
        _plain = State(initialValue: !DrinkMenu.PosterStyle.scenes.contains(menu.wrappedValue.selectedPosterStyle))
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 22) { tray(L10n.tr("画"), of: false); tray(L10n.tr("简约"), of: true); Spacer(minLength: 0); papers }.padding(.horizontal, 9)
            samples
        }
        .onChange(of: menu.selectedPosterStyle) { _, style in plain = !DrinkMenu.PosterStyle.scenes.contains(style) }
    }

    private func tray(_ name: String, of plain: Bool) -> some View {
        let open = self.plain == plain
        return Button { self.plain = plain } label: {
            Text(verbatim: name).font(InkFont.caption(15)).foregroundStyle(open ? theme.ink : theme.inkSoft)
                .overlay(alignment: .bottom) {
                    if open {
                        PaintStroke(RGB(hex: theme.isNight ? "#E7986C" : "#AE4028"), seed: 84).frame(height: 5).offset(y: 6).accessibilityHidden(true)
                    }
                }
                .frame(minWidth: 44, minHeight: 44, alignment: .leading).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .accessibilityAddTraits(open ? .isSelected : [])
        .accessibilityIdentifier(plain ? "menu.styles.plain" : "menu.styles.scenes")
    }

    /// A painting on its own sheet has no paper to choose.
    @ViewBuilder private var papers: some View {
        if choosesPaper, !menu.selectedPosterStyle.isPicture {
            HStack(spacing: 0) {
                ForEach(DrinkMenu.Paper.allCases, id: \.self) { paper in
                    let chosen = menu.selectedPaper == paper
                    Button { menu.selectedPaper = paper } label: {
                        Circle().fill(paper.theme.paper).overlay { Circle().strokeBorder(chosen ? theme.accent : theme.inkSoft.opacity(0.45), lineWidth: chosen ? 2 : 0.7) }
                            .frame(width: 20, height: 20).frame(width: 40, height: 44).contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(paper.name).accessibilityAddTraits(chosen ? .isSelected : [])
                    .accessibilityIdentifier("menu.paper.\(paper.rawValue)")
                }
            }
        }
    }

    private var samples: some View {
        ScrollViewReader { proxy in
            InkScroll(.horizontal) {
                HStack(alignment: .top, spacing: compact ? 11 : 14) {
                    ForEach(plain ? DrinkMenu.PosterStyle.plain + older : DrinkMenu.PosterStyle.scenes, id: \.self) { style in
                        let selected = menu.selectedPosterStyle == style
                        Button { menu.selectedPosterStyle = style } label: {
                            VStack(spacing: compact ? 5 : 9) {
                                MenuStyleSample(style: style, paper: menu.paper(for: style))
                                    .frame(width: compact ? 61 : 78, height: compact ? 78 : 100)
                                    .overlay {
                                        HandFrame(seed: 191, color: selected ? theme.accent : theme.inkFaint.opacity(0.5))
                                            .padding(-4)
                                    }
                                PlusName(style, chosen: selected, size: 13)
                                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                                    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                            }.frame(width: min(compact ? optionWidth * 0.8 : optionWidth, 170)).padding(.vertical, 6).contentShape(.rect)
                        }
                        .buttonStyle(.plain).id(style)
                        .accessibilityLabel(style.name)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                        .accessibilityIdentifier("menu.style.\(style.rawValue)")
                    }
                }.padding(.horizontal, 6)
            }
            .onAppear { proxy.scrollTo(menu.selectedPosterStyle, anchor: .center) }
            .onChange(of: menu.selectedPosterStyle) { _, style in withAnimation(reduced ? nil : .smooth) { proxy.scrollTo(style, anchor: .center) } }
        }
        .id(plain)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L10n.tr("样式"))
        .accessibilityIdentifier("menu.appearance")
    }
}

struct MenuStyleSample: View {
    let style: DrinkMenu.PosterStyle
    let paper: DrinkMenu.Paper
    private var palette: InkTheme { paper.theme }

    var body: some View {
        let palette = palette
        Canvas { context, size in
            context.scaleBy(x: size.width / 78, y: size.height / 100)
            let ink = palette.ink, soft = palette.inkFaint, accent = palette.accent
            func line(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ color: Color, _ weight: CGFloat = 1) {
                var p = Path(); p.move(to: CGPoint(x: x, y: y)); p.addLine(to: CGPoint(x: x + width, y: y))
                context.stroke(p, with: .color(color), lineWidth: weight)
            }
            func centred(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ color: Color, _ weight: CGFloat = 1) {
                line(x - width / 2, y, width, color, weight)
            }
            func wash(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ hex: String) {
                context.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r * 0.9, width: r * 2, height: r * 1.8)),
                             with: .color(Color(hex: hex).opacity(palette.isNight ? 0.35 : 0.42)))
            }
            func glass(_ x: CGFloat, _ y: CGFloat, _ scale: CGFloat = 1, _ color: Color = Color(hex: "#E2A35B")) {
                var bowl = Path()
                bowl.move(to: CGPoint(x: x - 7 * scale, y: y))
                bowl.addQuadCurve(to: CGPoint(x: x + 7 * scale, y: y), control: CGPoint(x: x, y: y + 15 * scale))
                bowl.closeSubpath(); context.fill(bowl, with: .color(color.opacity(0.7)))
                context.stroke(bowl, with: .color(ink), lineWidth: 0.7)
                var stem = Path(); stem.move(to: CGPoint(x: x, y: y + 7 * scale)); stem.addLine(to: CGPoint(x: x, y: y + 16 * scale))
                stem.move(to: CGPoint(x: x - 4 * scale, y: y + 16 * scale)); stem.addLine(to: CGPoint(x: x + 4 * scale, y: y + 16 * scale))
                context.stroke(stem, with: .color(ink), lineWidth: 0.7)
            }
            switch style {
            case .dusk:
                for (i, hex) in ["#A9C5D5", "#DB4A41", "#E58E27", "#75442D"].enumerated() {
                    let y = CGFloat(i*20)
                    context.fill(Path(CGRect(x: 0, y: y, width: 78, height: 21)),with: .color(Color(hex:hex)))
                    line(7, y+11, 27, i%2 == 0 ? ink : .white, 2.2)
                }
                line(7,92,36,ink,1.9)
            case .swatch:
                for (x,y,r,hex) in [(CGFloat(61),CGFloat(12),CGFloat(27),"#F57922"),(16,29,13,"#9FBA54"),(32,59,15,"#C83121"),(59,78,11,"#477BAD")] {
                    wash(x,y,r,hex); centred(x, y+r+2, 14, ink, 1.6)
                }
            case .group:
                wash(45,10,68,"#BA795A")
                glass(31,9,2.2); glass(54,30,1.75,Color(hex:"#D28255")); glass(20,46,1.9,Color(hex:"#BE482B"))
                line(7,87,33,ink,2); line(7,93,59,soft)
            case .poem:
                for i in 0..<5 {
                    let x = CGFloat(14+i*12)
                    for j in 0..<(3+i%3) { centred(x,CGFloat(11+j*7+i%2*4),5,ink,3) }
                }
                glass(30,53,2.4)
            case .cut:
                for (x,y,hex) in [(CGFloat(0),CGFloat(0),"#135052"),(40,0,"#3D6784"),(0,51,"#A62F19"),(40,51,"#E7A338")] {
                    context.fill(Path(CGRect(x:x,y:y,width:38,height:49)),with:.color(Color(hex:hex)))
                    glass(x+20,y+6,1.7); line(x+6,y+41,20,.white,2)
                }
            case .light:
                line(5,14,41,ink,2)
                for i in 0..<4 {
                    let x = CGFloat(10+i*15)
                    glass(x,24,0.76)
                    var p = Path(); p.move(to: .init(x:x,y:36)); p.addLine(to:.init(x:x+17,y:90))
                    context.stroke(p, with:.color(accent.opacity(0.26)),lineWidth:10)
                }
            case .window:
                let lead = Color(hex: "#17151B")
                let panes = [["#2A4FC4", "#4A5FC0", "#7B1FA0"], ["#2F86B8", "#F0D78A", "#A8408E"], ["#0E8A7D", "#E9B65A", "#C2185B"], ["#1E6BD6", "#4B47B8", "#5A2FC0"]]
                context.fill(Path(CGRect(x: 0, y: 0, width: 78, height: 100)), with: .color(lead))
                for (row, colours) in panes.enumerated() {
                    for (column, hex) in colours.enumerated() {
                        let x = CGFloat(column) * 26, y = 18 + CGFloat(row) * 21, lean = CGFloat((row + column) % 2 == 0 ? 4 : -4)
                        var pane = Path()
                        pane.addLines([CGPoint(x: x, y: y), CGPoint(x: x + 26, y: y + lean), CGPoint(x: x + 26 + lean, y: y + 21), CGPoint(x: x + lean, y: y + 21 - lean)])
                        pane.closeSubpath()
                        context.fill(pane, with: .color(Color(hex: hex))); context.stroke(pane, with: .color(lead), lineWidth: 1.8)
                    }
                }
                glass(39, 36, 2.1, Color(hex: "#D8402C"))
                context.fill(Path(CGRect(x: 0, y: 0, width: 78, height: 18)), with: .color(lead)); centred(39, 10, 40, Color(hex: "#FFE9B0"), 3)
                context.fill(Path(CGRect(x: 22, y: 75, width: 34, height: 10)), with: .color(lead)); centred(39, 80, 22, Color(hex: "#FFE9B0"), 2)
                context.stroke(Path(CGRect(x: 0, y: 0, width: 78, height: 100)), with: .color(lead), lineWidth: 6)
            case .lily, .dots, .woodcut, .engraving, .crayon, .memphis,
                 .tower, .mobile, .impasto, .field, .shape, .ledger, .night, .curtain:
                style.painter?.thumbnail(PictureThumbnail(context: context))
            case .signature:
                centred(39, 29, 36, ink, 1.6)
                for (x, y, hex) in [(CGFloat(20), CGFloat(34), "#E8A27A"), (58, 34, "#E4D693"),
                                    (39, 54, "#C9A17C"), (20, 70, "#D99AAA"), (58, 70, "#9CC59A")] {
                    wash(x - 2, y + 6, 7, hex); glass(x, y, 0.8)
                    centred(x, y + 16, 18, ink, 1.3); centred(x, y + 20, 22, soft, 0.7)
                }
            case .signatureList:
                centred(39, 9, 40, ink, 2.2)
                for (index, y) in [CGFloat(18), 46, 74].enumerated() {
                    let left = index % 2 == 1, x: CGFloat = left ? 21 : 55
                    wash(x - 2, y + 8, 8, ["#E8A27A", "#9CC59A", "#C9A3D6"][index]); glass(x, y)
                    let copy: CGFloat = left ? 35 : 6
                    line(copy, y + 3, 24, ink, 1.8); line(copy, y + 8, 30, accent, 0.7); line(copy, y + 12, 27, soft, 0.7)
                }
            case .handwritten:
                line(20, 9, 38, ink, 1.6)
                line(16, 6, 0, ink); line(16, 6, 2, ink); line(60, 12, 2, ink)
                for row in 0..<3 {
                    for column in 0..<2 {
                        let x = CGFloat(10 + column * 34), y = CGFloat(20 + row * 26)
                        glass(x + 3, y, 0.62)
                        line(x + 11, y + 2, 18, ink, 1.4); line(x + 11, y + 6, 20, ink, 0.4)
                        line(x + 11, y + 10, 16, soft, 0.6); line(x + 11, y + 13, 19, soft, 0.6)
                    }
                }
            case .gilded:
                let gold = paper.gold
                context.stroke(Path(CGRect(x: 4, y: 4, width: 70, height: 92)), with: .color(gold), lineWidth: 0.8)
                context.stroke(Path(CGRect(x: 6.5, y: 6.5, width: 65, height: 87)), with: .color(gold.opacity(0.7)), lineWidth: 0.4)
                centred(39, 14, 30, ink, 1.6); centred(39, 18, 16, gold, 0.6)
                for row in 0..<3 {
                    for column in 0..<3 {
                        let x = CGFloat(19 + column * 20), y = CGFloat(25 + row * 23)
                        glass(x, y, 0.62); centred(x, y + 14, 12, ink, 0.9)
                    }
                }
            case .cellar:
                centred(39, 10, 30, ink, 1.4)
                for (x, y, scale) in [(CGFloat(18), CGFloat(22), CGFloat(1.1)), (43, 30, 0.9), (63, 20, 1), (24, 58, 0.95), (52, 62, 1.15)] {
                    glass(x, y, scale); centred(x, y + 19 * scale, 12, soft, 0.8)
                }
                for (x, y) in [(CGFloat(68), CGFloat(46)), (8, 44), (36, 88)] {
                    context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 3, height: 3)), with: .color(Color(hex: "#E7A1B0")))
                    context.fill(Path(ellipseIn: CGRect(x: x + 3, y: y + 2, width: 2.5, height: 2.5)), with: .color(Color(hex: "#7C9F5B")))
                }
            case .list:
                context.stroke(Path(CGRect(x: 4, y: 4, width: 70, height: 92)), with: .color(soft), lineWidth: 0.5)
                line(20, 16, 38, ink, 3); line(10, 25, 58, soft)
                for y in [CGFloat(34), 55, 76] {
                    glass(18, y, 1, accent); line(33, y + 2, 31, ink, 2); line(33, y + 8, 27, soft); line(33, y + 13, 30, soft)
                }
            }
        }
        .overlay(alignment: .top) {
            if style == .signature {
                let scene = MenuComposition.landscape([], paper: paper)
                GeometryReader { box in
                    VStack(spacing: 0) {
                        CoastArt(scene).frame(height: box.size.height * 0.26)
                        Spacer()
                        CoastArt(scene.replacingOccurrences(of: "menu-", with: "menu-tide-"))
                            .frame(height: box.size.height * 0.09)
                    }
                }
            }
        }
        .background(palette.paper).accessibilityHidden(true)
    }
}
