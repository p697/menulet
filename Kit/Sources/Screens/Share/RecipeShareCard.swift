import Catalog
import Engine
import Foundation
import Ink
import SwiftUI

/// A drink as a recipe card to post: its name across the top in the drink's own colour between the tool it is made with
/// and its strength, the drink large in the middle with everything that goes into it set round it, and underneath how
/// to make it. Fixed at `ShareCard.size`, like the journal card. The steps print only when every one of them fits;
/// otherwise the board takes their room.
public struct RecipeShareCard: View {
    private let recipe: Recipe
    private let board: RecipeBoard
    private let lines: [ShareIngredient]
    private let strength: Strength
    @Environment(\.inkTheme) private var theme

    public init(recipe: Recipe, catalog: Catalog) {
        self.recipe = recipe
        board = RecipeBoard(recipe, catalog: catalog)
        lines = recipe.items.map { ShareIngredient($0, catalog: catalog) }
        strength = StrengthEstimator(catalog: catalog).estimate(recipe)
    }

    public var body: some View {
        VStack(spacing: 0) {
            ViewThatFits(in: .vertical) {
                page(tagline: true, steps: true)
                page(tagline: false, steps: true)
                page(tagline: false, steps: false)
            }
            .frame(maxHeight: .infinity, alignment: .top)
            footer
        }
        .padding(EdgeInsets(top: 20, leading: 14, bottom: 14, trailing: 14))
        .frame(width: ShareCard.size.width, height: ShareCard.size.height, alignment: .top)
        .background(PaperBackground())
        .clipped()
        .dynamicTypeSize(.large)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private func page(tagline: Bool, steps: Bool) -> some View {
        VStack(spacing: 0) {
            header(tagline: tagline)
            board.frame(minHeight: steps ? board.comfortableHeight : 0, maxHeight: .infinity).padding(.top, 8)
            if steps, !recipe.steps.isEmpty { method.padding(.top, 8) }
        }
    }

    // MARK: Pieces

    private func header(tagline: Bool) -> some View {
        VStack(spacing: 6) {
            HStack(alignment: .center, spacing: 2) {
                corner(recipe.method.name) {
                    BarToolIllustration(.working(recipe), seed: 5).frame(width: 36, height: 50)
                }
                title.frame(maxWidth: .infinity)
                corner(strength.isKnown ? L10n.tr("酒精度") : strength.label) {
                    Text(verbatim: strength.compactLabel).font(.custom(InkFont.hand, fixedSize: 27)).foregroundStyle(titleColor)
                        .frame(height: 50, alignment: .bottom)
                }
            }
            // The corners reach into the card's margin, so the name keeps its width.
            .padding(.horizontal, -8)
            if tagline, !recipe.tagline.isEmpty {
                Text(verbatim: recipe.tagline)
                    .font(InkFont.caption(12.5))
                    .foregroundStyle(theme.inkSoft)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 12)
            }
        }
    }

    /// One of the heading's corners: a drawing or a figure over the words saying what it is. Both are as wide, so the
    /// name stays centred. A long method name ("Shakerato senza ghiaccio") takes another line or two; a word too long
    /// for the corner ("Перемешивание") is set smaller rather than broken.
    private func corner(_ caption: String, @ViewBuilder content: () -> some View) -> some View {
        let width: CGFloat = 72, size: CGFloat = 11
        let longest = caption.split(separator: " ").map { InkFont.extent(of: String($0), face: InkFont.bodyFace, size: size).width }.max() ?? 0
        return VStack(spacing: 2) {
            content()
            Text(caption)
                .font(InkFont.caption(longest > width - 2 ? size * (width - 2) / longest : size))
                .foregroundStyle(theme.inkSoft)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(width: width)
    }

    /// The name as a hand-lettered heading in the drink's colour; in Chinese and other scripts Caveat cannot write,
    /// the original name is lettered and the translated one set under it. A long name keeps to one line at a smaller
    /// size before it breaks in two.
    private var title: some View {
        VStack(spacing: 0) {
            if let lettered {
                ViewThatFits(in: .horizontal) {
                    letters(lettered, size: 40).fixedSize()
                    letters(lettered, size: 33).fixedSize()
                    letters(ShareName.balanced(lettered), size: 36).lineLimit(2).minimumScaleFactor(0.7)
                }
                .foregroundStyle(titleColor)
                if lettered != recipe.name {
                    Text(verbatim: recipe.name).font(InkFont.title(19)).foregroundStyle(theme.ink)
                }
            } else {
                Text(verbatim: recipe.name).font(InkFont.display(28)).foregroundStyle(titleColor).lineLimit(2).minimumScaleFactor(0.7)
            }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
    }

    /// Caveat's line is much taller than its letters; trimmed, the name sits close to what is under it.
    private func letters(_ text: String, size: CGFloat) -> some View {
        Text(verbatim: text).font(.custom(InkFont.hand, fixedSize: size)).padding(.vertical, -size * 0.12)
    }

    /// Caveat writes Latin letters only: the name itself in a Latin-script language, else the original beside it.
    private var lettered: String? {
        if InkFont.isLatin { return recipe.name }
        return L10n.showsEnglishEcho(recipe.nameEn, title: recipe.name) && !recipe.nameEn.isEmpty ? recipe.nameEn : nil
    }

    /// Every step, numbered in the drink's colour.
    private var method: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(Array(recipe.steps.enumerated()), id: \.offset) { index, step in
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(verbatim: "\(index + 1)").font(.custom(InkFont.hand, fixedSize: 16)).foregroundStyle(titleColor)
                    Text(verbatim: step)
                        .font(InkFont.caption(11.5))
                        .foregroundStyle(theme.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
    }

    private var footer: some View {
        HStack(alignment: .firstTextBaseline) {
            BrandWordmark(size: 17)
            Spacer(minLength: 8)
            Text(verbatim: "menulet.app")
                .font(.custom(InkFont.sans, size: 10.5, relativeTo: .caption))
                .foregroundStyle(theme.inkSoft)
        }
        .environment(\.layoutDirection, .leftToRight)
        .padding(.horizontal, 12)
        .padding(.top, 6)
    }

    /// The drink's own colour, deep enough to read as a heading on paper and bright enough on the board.
    private var titleColor: Color {
        var color = RGB(hex: PortraitLight.signature(of: recipe.look.colors)).vivid
        let toward = theme.isNight ? RGB(r: 1, g: 1, b: 1) : RGB(hex: "#2A1C14")
        for _ in 0..<6 where theme.isNight ? color.luminance < 0.55 : color.luminance > 0.42 {
            color = color.mix(toward, 0.18)
        }
        return color.color
    }

    private var accessibilityText: String {
        ([L10n.tr("{0}分享卡片", recipe.name), recipe.method.name, strength.spokenLabel]
            + lines.map { "\($0.name) \($0.amount)" } + recipe.steps)
            .joined(separator: L10n.clauseSeparator)
    }
}
