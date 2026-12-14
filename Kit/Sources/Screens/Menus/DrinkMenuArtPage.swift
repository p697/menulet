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
    @Environment(\.inkTheme) private var interfaceTheme

    public init(menu: DrinkMenu, catalog: Catalog, page: Int, hidesStickers: Bool = false, selectDrink: ((UUID) -> Void)? = nil) {
        self.menu = menu; self.catalog = catalog; self.page = page; self.hidesStickers = hidesStickers; self.selectDrink = selectDrink
    }

    public var body: some View {
        let pages = menu.artworkPages(in: catalog)
        let drinks = pages.indices.contains(page) ? pages[page] : []
        let entries = drinks.map { MenuEntry($0, in: menu, catalog: catalog) }
        let paper = menu.selectedPaper
        let theme = menu.artworkTheme(following: interfaceTheme)
        let minHeight = MenuComposition.minimumHeight(style: menu.selectedPosterStyle, count: entries.count,
                                                      title: menu.designOptions.showsTitle, spacing: menu.designOptions.spacing)
        VStack(spacing: 0) {
            if menu.designOptions.showsTitle { MenuPageTitle(menu: menu) } else { Color.clear.frame(height: 64) }
            Group {
                switch menu.selectedPosterStyle {
                case .signature: SignatureSpread(entries: entries)
                case .signatureList: SignatureRows(entries: entries, layout: menu.designOptions.layout, page: page)
                case .handwritten: HandwrittenColumns(entries: entries)
                case .gilded: GildedGrid(entries: entries)
                case .cellar:
                    CellarStillLife(entries: entries,
                                    props: MenuStickerMatcher.ranked(for: drinks, catalog: catalog)
                                        .compactMap { ProduceIllustration.Kind(rawValue: $0.rawValue) },
                                    bottle: Self.base(of: drinks, in: catalog))
                case .list:
                    var portion = menu
                    let _ = portion.drinks = drinks
                    DrinkMenuPoster(menu: portion, catalog: catalog, showsHeaderAndFooter: false)
                }
            }
            .padding(.vertical, 4)
            MenuPageFooter(menu: menu, page: page, count: pages.count)
        }
        .frame(width: Self.size.width)
        .frame(minHeight: minHeight, alignment: .top)
        .foregroundStyle(paper.theme.ink)
        .background { MenuPaper(paper: paper).environment(\.inkTheme, theme) }
        .overlay {
            if menu.selectedPosterStyle == .gilded { GildedFrame(gold: paper.gold) }
            if [.signature, .signatureList].contains(menu.selectedPosterStyle) {
                PrintBorder()
            }
        }
        .overlay {
            if !hidesStickers {
                MenuStickerLayer(stickers: menu.artworkStickers(in: catalog).filter { $0.page == page })
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .environment(\.inkTheme, theme)
        .environment(\.colorScheme, paper.theme.isNight ? .dark : .light)
        .environment(\.menuTypography, MenuTypography(scale: menu.designOptions.textScale, spacing: menu.designOptions.spacing, strength: menu.designOptions.showsStrength, measures: menu.showsMeasures, select: selectDrink))
        .dynamicTypeSize(.large)
        .environment(\.isStaticRender, true)
    }

    /// The spirit most of `drinks` are built on, the first of them on a tie.
    private static func base(of drinks: [DrinkMenu.Drink], in catalog: Catalog) -> Ingredient? {
        let bases = drinks.compactMap { drink in
            drink.snapshot.recipe.base.flatMap { drink.snapshot.catalog(merging: catalog)[$0] }
        }
        return bases.max { a, b in bases.count { $0.id == a.id } < bases.count { $0.id == b.id } }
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
        wash = ColorWash.signature(of: recipe.look.colors)
        illustrationOnRight = copy?.illustrationOnRight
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
    @Environment(\.inkTheme) private var theme

    var body: some View {
        let template = menu.selectedPosterStyle
        VStack(spacing: 7) {
            switch template {
            case .handwritten:
                Text(verbatim: InkFont.isLatin ? menu.displayTitle : "「\(menu.displayTitle)」")
                    .font(InkFont.isLatin ? .custom(InkFont.hand, fixedSize: 40) : InkFont.menuTitle(30))
            case .cellar:
                Text(menu.displayTitle).font(InkFont.isLatin ? .custom(InkFont.hand, fixedSize: 46) : InkFont.menuTitle(31))
            case .gilded:
                serifCaps(size: 27)
            default:
                serifCaps(size: 29)
            }
            if !menu.subtitle.isEmpty {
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
        .padding(.top, 64)
        .padding(.bottom, 12)
        .overlay(alignment: .top) {
            if CoastArt.available, [.signature, .signatureList].contains(template), menu.designOptions.stickers == nil {
                FolioPlate(menu.frontispiece)
                    .frame(width: 78, height: 48)
                    .padding(.top, 14)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
    }

    /// Latin titles in spaced serif capitals, like a printed menu's head; other scripts in their title face.
    @ViewBuilder private func serifCaps(size: CGFloat) -> some View {
        if InkFont.isLatin {
            Text(menu.displayTitle.uppercased()).font(.custom(InkFont.serif, fixedSize: size)).tracking(size * 0.04)
        } else {
            Text(menu.displayTitle).font(InkFont.menuTitle(size * 0.88)).tracking(size * 0.06)
        }
    }

    private var subtitle: some View {
        Text(menu.subtitle)
            .font(InkFont.isLatin ? InkFont.english(menu.selectedPosterStyle == .gilded ? 15 : 19) : InkFont.menuBody(14))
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

/// The user's caption, the date when no title carries it, and the signature with the page count.
struct MenuPageFooter: View {
    let menu: DrinkMenu
    let page: Int
    let count: Int
    @Environment(\.inkTheme) private var theme

    var body: some View {
        VStack(spacing: 10) {
            if !menu.designOptions.caption.isEmpty {
                Text(menu.designOptions.caption).font(InkFont.menuBody(14)).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !menu.designOptions.showsTitle, let date = menu.date {
                Text(verbatim: L10n.date(date, template: "yMMMd")).font(InkFont.menuBody(12))
            }
            BrandWordmark(size: 18)
                .frame(maxWidth: .infinity)
                .overlay(alignment: .trailing) {
                    if count > 1 { Text(verbatim: "\(page + 1) / \(count)").font(.custom(InkFont.hand, fixedSize: 17)) }
                }
                .environment(\.layoutDirection, .leftToRight)
        }
        .foregroundStyle(theme.inkSoft)
        .padding(.horizontal, menu.selectedPosterStyle == .gilded ? 40 : 30)
        .padding(.top, 18)
        .padding(.bottom, 48)
    }
}

/// The drink in its 5:7 frame, over a wash of its own colour flecked like paint shaken off a brush.
struct MenuGlass: View {
    let entry: MenuEntry
    let width: CGFloat
    var wash = true
    @Environment(\.menuTypography) private var typography

    var body: some View {
        SignatureDrinkArtwork(recipe: entry.recipe, width: width, wash: wash)
            .contentShape(.rect)
            .onTapGesture { typography.select?(entry.id) }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(entry.name)
            .accessibilityAddTraits(typography.select == nil ? [] : .isButton)
            .accessibilityAction { typography.select?(entry.id) }
    }
}

/// A decoration drawn by hand: the same fruit and table pieces the recipe cards use.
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
