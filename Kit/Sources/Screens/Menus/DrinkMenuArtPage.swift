import Catalog
import Engine
import Ink
import SwiftUI

/// One page of a paged template. The same view is rendered for preview, editing and the exported image.
public struct DrinkMenuArtPage: View {
    /// Nominal size retained for thumbnail callers; the actual page height follows its content.
    public static let size = CGSize(width: DrinkMenuPoster.width, height: (DrinkMenuPoster.width * 16 / 9).rounded())

    let menu: DrinkMenu
    let catalog: Catalog
    let page: Int
    let hidesStickers: Bool
    let selectDrink: ((UUID) -> Void)?

    public init(menu: DrinkMenu, catalog: Catalog, page: Int, hidesStickers: Bool = false, selectDrink: ((UUID) -> Void)? = nil) {
        self.menu = menu; self.catalog = catalog; self.page = page; self.hidesStickers = hidesStickers; self.selectDrink = selectDrink
    }

    /// Paints a page away from the screen, so an export doesn't hold the app while its colours run.
    public static func prepare(_ menu: DrinkMenu, catalog: Catalog, page: Int) async {
        let pages = menu.artworkPages(in: catalog)
        guard pages.indices.contains(page) else { return }
        await MenuPainting.dry(menu, pages[page], catalog: catalog, mirrored: L10n.isRTL, press: MenuPress())
    }

    public var body: some View {
        let pages = menu.artworkPages(in: catalog)
        let drinks = pages.indices.contains(page) ? pages[page] : []
        let entries = drinks.map { MenuEntry($0, in: menu, catalog: catalog) }
        let paper = menu.selectedPaper
        // Some paintings bring their own sheet, whatever paper the menu has: a window is lead all round.
        let own = entries.isEmpty ? nil : menu.selectedPosterStyle.ownGround
        let theme = own.map { ($0.night ? DrinkMenu.Paper.chalkboard : .ivory).theme } ?? paper.theme
        Group {
            if menu.selectedPosterStyle.isPainting && !entries.isEmpty {
                MenuPainting(menu: menu, entries: entries)
                    .overlay(alignment: .bottomTrailing) {
                        MenuImprint(page: page, count: pages.count)
                            .padding(.bottom, own == nil ? 20 : 13).padding(.horizontal, 26)
                    }
            } else {
                traditional(entries: entries, drinks: drinks, pages: pages.count)
            }
        }
        .foregroundStyle(theme.ink)
        .background { if let own { own.color.color } else { MenuPaper(paper: paper).environment(\.inkTheme, theme) } }
        .overlay {
            if !hidesStickers {
                MenuStickerLayer(stickers: menu.artworkStickers(in: catalog).filter { $0.page == page })
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .environment(\.inkTheme, theme)
        .environment(\.colorScheme, theme.isNight ? .dark : .light)
        .environment(\.menuTypography, MenuTypography(scale: menu.designOptions.textScale, spacing: menu.designOptions.spacing, strength: menu.designOptions.showsStrength, measures: menu.showsMeasures, select: selectDrink))
        .dynamicTypeSize(.large)
        .environment(\.isStaticRender, true)
    }

    private func traditional(entries: [MenuEntry], drinks: [DrinkMenu.Drink], pages: Int) -> some View {
        let paper = menu.selectedPaper
        let landscape = menu.designOptions.showsTitle && menu.selectedPosterStyle == .signature && menu.designOptions.stickers == nil
            ? MenuComposition.landscape(entries.map { $0.caption(scale: 1, measures: false) }, paper: paper) : nil
        let cellar = menu.designOptions.showsTitle && menu.selectedPosterStyle == .cellar
        return MenuPrintLayout(width: Self.size.width, coast: landscape != nil, cellar: cellar) {
            VStack(spacing: 0) {
                if menu.designOptions.showsTitle {
                    MenuPageTitle(menu: menu, coastal: landscape != nil).padding(.bottom, 12)
                }
                Group {
                    switch menu.selectedPosterStyle {
                    case .signature: SignatureSpread(entries: entries)
                    case .signatureList: SignatureRows(entries: entries, layout: menu.designOptions.layout, page: page)
                    case .handwritten: HandwrittenColumns(entries: entries)
                    case .gilded: GildedGrid(entries: entries)
                    case .cellar:
                        CellarStillLife(entries: entries,
                                        props: drinks.map { drink in
                                            MenuStickerMatcher.ranked(for: [drink], catalog: catalog)
                                                .first { ![.rosemary, .cinnamon].contains($0) }
                                                .flatMap { ProduceIllustration.Kind(rawValue: $0.rawValue) }
                                        })
                    case .dusk, .swatch, .group, .poem, .cut, .light, .window, .lily, .dots, .woodcut, .engraving, .crayon, .memphis, .tower, .mobile, .impasto, .field, .shape, .ledger, .night, .curtain: EmptyView()
                    case .list:
                        var portion = menu
                        let _ = portion.drinks = drinks
                        DrinkMenuPoster(menu: portion, catalog: catalog, showsHeaderAndFooter: false)
                    }
                }
                .padding(.vertical, 4)
                MenuPageNotes(menu: menu)
            }
            MenuImprint(page: page, count: pages)
            if landscape == nil && !cellar && menu.designOptions.showsTitle && menu.designOptions.stickers == nil {
                CoastArt("menu-crest").frame(width: 112, height: 44)
            }
        }
        .frame(width: Self.size.width)
        .overlay(alignment: .top) {
            if let landscape {
                CoastArt(landscape).frame(height: 164).padding(.top, -20).clipped()
            } else if cellar {
                ZStack {
                    HStack {
                        CoastArt("menu-flower").frame(width: 102, height: 102)
                        Spacer()
                        CoastArt("menu-flower").frame(width: 102, height: 102).scaleEffect(x: -1)
                    }
                    if let base = Self.base(of: drinks, in: catalog) {
                        BottleIllustration(base).frame(width: 57, height: 95)
                    }
                }.padding(.top, 6)
            }
        }
        .overlay(alignment: .bottom) {
            if let landscape {
                CoastArt(landscape.replacingOccurrences(of: "menu-", with: "menu-tide-")).frame(height: 80)
            }
        }
        .overlay {
            if menu.selectedPosterStyle == .gilded { GildedFrame(gold: paper.gold) }
            if menu.selectedPosterStyle == .signatureList {
                PrintBorder()
            }
        }
    }

    /// The spirit most of `drinks` are built on, the first of them on a tie.
    private static func base(of drinks: [DrinkMenu.Drink], in catalog: Catalog) -> Ingredient? {
        let bases = drinks.compactMap { drink in
            drink.snapshot.recipe.base.flatMap { drink.snapshot.catalog(merging: catalog)[$0] }
        }
        let counts = Dictionary(grouping: bases, by: \.id).mapValues(\.count)
        return bases.max { counts[$0.id, default: 0] < counts[$1.id, default: 0] }
    }
}

/// A drink as one page prints it, with the menu's own wording where the user changed it.
struct MenuEntry: Identifiable {
    let id: UUID
    let recipe: Recipe
    let name: String
    /// The original name under a translated one, where it tells the reader something.
    let english: String?
    let note: String?
    let strength: String
    let composition: String
    let personal: Bool
    let wash: String
    let illustrationOnRight: Bool?

    init(_ drink: DrinkMenu.Drink, in menu: DrinkMenu, catalog: Catalog) {
        let copy = menu.designOptions.text[drink.id.uuidString]
        let recipe = drink.snapshot.recipe
        id = drink.id
        self.recipe = recipe
        name = menu.drinkName(drink)
        english = copy?.name == nil && !recipe.isPersonal && L10n.showsEnglishEcho(recipe.nameEn, title: recipe.name)
            ? recipe.nameEn : nil
        let note = copy?.note ?? recipe.tagline
        self.note = menu.showsDescriptions && !note.isEmpty ? note : nil
        strength = drink.strength(in: catalog)?.label ?? L10n.tr("酒精度待确认")
        composition = drink.composition(in: catalog, measures: menu.showsMeasures)
        personal = recipe.isPersonal
        wash = PortraitLight.signature(of: recipe.look.colors)
        illustrationOnRight = copy?.illustrationOnRight
    }

    func caption(scale: Double, measures: Bool, fallback: Bool = false) -> MenuComposition.Caption {
        var detail = note ?? ""
        if measures || (fallback && note == nil) { detail += "\n" + composition }
        return .init(name: name, detail: detail, scale: scale, color: wash)
    }

    var seed: UInt64 { InkRandom.hash(recipe.id) }

    /// The composition set for a narrow column, ingredients joined by `separator`. In Chinese a short name is kept on
    /// one line, so a wrap falls between ingredients rather than splitting 青柠 from 汁.
    func composition(separator: String) -> String {
        composition.components(separatedBy: " · ").map { name in
            L10n.isChinese && name.count <= 10 ? name.map(String.init).joined(separator: "\u{2060}") : name
        }.joined(separator: separator)
    }
}

/// The menu's name and subtitle, set in the template's own voice.
struct MenuPageTitle: View {
    let menu: DrinkMenu
    let coastal: Bool
    @Environment(\.inkTheme) private var theme

    var body: some View {
        let template = menu.selectedPosterStyle
        VStack(spacing: 3) {
            switch template {
            case .handwritten:
                Text(verbatim: InkFont.isLatin ? menu.displayTitle : "「\(menu.displayTitle)」")
                    .font(InkFont.isLatin ? .custom(InkFont.hand, fixedSize: 40) : InkFont.menuTitle(30))
            case .cellar:
                Text(menu.displayTitle).font(InkFont.isLatin ? .custom(InkFont.hand, fixedSize: 46) : InkFont.menuTitle(31))
            case .gilded:
                headline(size: 31)
            default:
                headline(size: coastal ? 35 : 33)
            }
            if !menu.subtitle.isEmpty && menu.subtitle != menu.displayTitle {
                if template == .gilded {
                    HStack(spacing: 10) {
                        flourish
                        subtitle
                        flourish.scaleEffect(x: -1)
                    }
                } else { subtitle }
            }
            if let date = menu.date {
                Text(verbatim: L10n.date(date, template: "yMMMd")).font(InkFont.menuBody(12)).foregroundStyle(theme.inkSoft)
            }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 44)
        .frame(maxWidth: .infinity)
    }

    private func headline(size: CGFloat) -> some View {
        BalancedText(menu.displayTitle, alignment: .center, evenLines: true) { title in
            title.font(InkFont.isLatin ? .custom(InkFont.serif, fixedSize: size * 1.16) : InkFont.menuTitle(size * 0.9))
                .tracking(InkFont.isLatin || L10n.isRTL ? 0 : size * 0.07)
        }
    }

    private var subtitle: some View {
        Text(menu.subtitle)
            .font(menu.subtitle.utf8.allSatisfy { $0 < 128 } ? InkFont.english(19) : InkFont.menuBody(14))
            .foregroundStyle(theme.inkSoft)
    }

    private var flourish: some View {
        Canvas { context, size in
            var line = Path()
            line.move(to: CGPoint(x: 0, y: size.height / 2))
            line.addLine(to: CGPoint(x: size.width - 6, y: size.height / 2))
            line.addEllipse(in: CGRect(x: size.width - 4, y: size.height / 2 - 1.5, width: 3, height: 3))
            context.stroke(line, with: .color(menu.selectedPaper.gold), lineWidth: 0.8)
        }
        .frame(width: 34, height: 8)
        .accessibilityHidden(true)
    }
}

/// Measure all user copy as one unit. Only the printer's mark can fall
/// inside the viewer controls. Stickers are positioned on the finished sheet.
private struct MenuPrintLayout: Layout {
    let width: CGFloat
    let coast: Bool
    let cellar: Bool

    private func measure(_ width: CGFloat, _ views: Subviews) -> (body: CGFloat, top: CGFloat, bottom: CGFloat) {
        let body = views[0].sizeThatFits(.init(width: width, height: nil)).height
        let margins = MenuComposition.Margins(content: body, coast: coast, cellar: cellar)
        let extra = max(0, width - body - margins.top - margins.bottom) / 2
        return (body, margins.top + extra, margins.bottom + extra)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = measure(width, subviews)
        return CGSize(width: width, height: sizes.top + sizes.body + sizes.bottom)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let sizes = measure(bounds.width, subviews)
        let center = bounds.midX
        subviews[0].place(at: CGPoint(x: center, y: bounds.minY + sizes.top), anchor: .top,
                          proposal: .init(width: bounds.width, height: nil))
        if subviews.count > 2 {
            let crest = bounds.minY + max(49, sizes.top / 2)
            subviews[2].place(at: CGPoint(x: center, y: crest), anchor: .center, proposal: .unspecified)
        }
        let offset = max(26, (sizes.bottom - (coast ? 80 : 0)) * 0.42)
        subviews[1].place(at: CGPoint(x: center, y: bounds.minY + sizes.top + sizes.body + offset),
                          anchor: .center, proposal: .unspecified)
    }
}

private struct MenuPageNotes: View {
    let menu: DrinkMenu
    @Environment(\.inkTheme) private var theme

    var body: some View {
        VStack(spacing: 10) {
            if !menu.designOptions.caption.isEmpty {
                Text(menu.designOptions.caption).font(InkFont.menuBody(14)).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true).padding(.top, 14)
            }
            if !menu.designOptions.showsTitle, let date = menu.date {
                Text(verbatim: L10n.date(date, template: "yMMMd")).font(InkFont.menuBody(12))
            }
        }
        .foregroundStyle(theme.inkSoft)
        .padding(.horizontal, 40)
    }
}

private struct MenuImprint: View {
    let page: Int
    let count: Int
    @Environment(\.inkTheme) private var theme

    var body: some View {
        HStack(spacing: 12) {
            BrandWordmark(size: 17)
            if count > 1 {
                Text(verbatim: "\(page + 1) / \(count)").font(.custom(InkFont.hand, fixedSize: 17))
                    .foregroundStyle(theme.inkSoft)
            }
        }
        .environment(\.layoutDirection, .leftToRight)
    }
}

/// The square plate includes the cast shadow. Personal stills scale to fit.
struct MenuGlass: View {
    let entry: MenuEntry
    let width: CGFloat
    var wash = true
    @Environment(\.menuTypography) private var typography

    var body: some View {
        FolioDrink(recipe: entry.recipe, wash: wash)
            .frame(width: width, height: width)
            .contentShape(.rect)
            .onTapGesture { typography.select?(entry.id) }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(entry.name)
            .accessibilityAddTraits(typography.select == nil ? [] : .isButton)
            .accessibilityAction { typography.select?(entry.id) }
    }
}

/// A decoration drawn by hand, the same fruit and table pieces the recipe cards use.
public struct MenuStickerImage: View {
    public let asset: String
    public init(asset: String) { self.asset = asset }
    public var body: some View {
        if let kind = MenuStickerAsset(rawValue: asset).flatMap({ ProduceIllustration.Kind(rawValue: $0.rawValue) }) {
            ProduceIllustration(kind, seed: InkRandom.hash(asset))
        }
    }
}

public struct MenuStickerLayer: View {
    let stickers: [MenuDesign.Sticker]
    public init(stickers: [MenuDesign.Sticker]) { self.stickers = stickers }
    public var body: some View {
        GeometryReader { geometry in
            ForEach(stickers) { sticker in
                MenuStickerImage(asset: sticker.asset)
                    .frame(width: geometry.size.width * sticker.size, height: geometry.size.width * sticker.size)
                    .rotationEffect(.degrees(sticker.rotation))
                    .position(x: geometry.size.width * sticker.x, y: geometry.size.height * sticker.y)
            }
        }.clipped().allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// The thin rule is laid under manual stickers, inside the existing printing margin. It
/// does not affect pagination, export size, the editable hit areas or the type scale.
private struct PrintBorder: View {
    @Environment(\.inkTheme) private var theme

    var body: some View {
        Canvas { context, size in
            let sheet = CGRect(origin: .zero, size: size)
            context.stroke(Path(sheet.insetBy(dx: 7, dy: 7)), with: .color(theme.ink.opacity(0.60)), lineWidth: 0.78)
            context.stroke(Path(sheet.insetBy(dx: 10, dy: 10)), with: .color(theme.ink.opacity(0.27)), lineWidth: 0.48)
            for x in [10.0, size.width - 10] {
                for y in [10.0, size.height - 10] {
                    var mark = Path()
                    mark.move(to: CGPoint(x: x, y: y - 2.8))
                    mark.addLine(to: CGPoint(x: x + 2.3, y: y))
                    mark.addLine(to: CGPoint(x: x, y: y + 2.8))
                    mark.addLine(to: CGPoint(x: x - 2.3, y: y))
                    mark.closeSubpath()
                    context.fill(mark, with: .color(theme.accent.opacity(0.8)))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
