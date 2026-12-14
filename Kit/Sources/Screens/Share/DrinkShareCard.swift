import Catalog
import Engine
import Foundation
import Ink
import SwiftUI

/// A drink to post, laid out like a page from a home bar journal: the date, the drink drawn large beside its recipe,
/// the user's stars and note, and the 小酒单 signature. A journal photo is taped in as a polaroid.
/// A drink made outside the catalog has no recipe to print, so its name, photo or drawing, stars and note
/// get the whole page instead.
///
/// Fixed at `ShareCard.size`. Export with `renderShareImage(_:theme:)`. When the content runs long, the card
/// steps down to a sparer layout (smaller drawing, shorter list, shorter note) rather than crowd the signature.
public struct DrinkShareCard: View {
    private let name: String
    private let english: String?
    private let tagline: String?
    /// "搅拌", "古典杯", "约 19%"; empty for a free-form entry.
    private let spec: [String]
    private let strength: Strength?
    private let lines: [ShareIngredient]
    private let drawing: DrinkSpec
    private let portrait: String?
    private let wash: String
    private let rating: Int
    private let note: String?
    private let date: Date
    private let photo: CGImage?
    @Environment(\.inkTheme) private var theme

    /// A catalog drink as written, e.g. shared from its recipe page.
    public init(recipe: Recipe, catalog: Catalog, date: Date = .now) {
        self.init(recipe: recipe, title: recipe.name, catalog: catalog, date: date, rating: 0, note: "", photo: nil)
    }

    /// A journal entry, with the user's stars and note. Entries made outside the catalog share too, without a recipe.
    /// `photo` is the entry's photo decoded with `SharePhoto.decode`, off the main thread, once.
    public init(log: LogEntry, catalog: Catalog, photo: CGImage? = nil) {
        let recorded = log.recordedRecipe(in: catalog)
        let ingredients = log.snapshot?.ingredients ?? []
        // Resolve only the ingredients printed on this card. A historical recipe
        // may include house ingredients no longer present in today's cabinet.
        let source: Catalog
        if let recorded, !ingredients.isEmpty {
            let ids = recorded.items.map(\.ingredient) + ingredients.compactMap(\.parent)
            let related = Set(ids.flatMap { catalog.lineage(of: $0) })
            let fallback = related.subtracting(ingredients.map(\.id)).compactMap { catalog[$0] }
            source = Catalog(ingredients: ingredients + fallback, products: [], recipes: [recorded])
        } else {
            source = catalog
        }
        self.init(recipe: recorded, title: log.title, catalog: source, date: log.date,
                  rating: log.rating, note: log.note, photo: photo)
    }

    private init(recipe: Recipe?, title: String, catalog: Catalog, date: Date, rating: Int, note: String, photo: CGImage?) {
        portrait = recipe.flatMap(FolioPlate.original)
        if let recipe {
            let strength = StrengthEstimator(catalog: catalog).estimate(recipe)
            name = recipe.name
            english = recipe.nameEn
            tagline = recipe.tagline
            spec = [recipe.method.name, recipe.glass.name, strength.label]
            self.strength = strength
            lines = recipe.items.map { ShareIngredient($0, catalog: catalog) }
            drawing = DrinkSpec(recipe)
            wash = recipe.look.colors.last ?? Self.house.wash
        } else {
            name = title
            english = nil
            tagline = nil
            spec = []
            strength = nil
            lines = []
            drawing = DrinkSpec(glass: Self.house.glass, look: Self.house.look, ice: .bigCube, garnish: [], seed: InkRandom.hash(title))
            wash = Self.house.wash
        }
        self.date = date
        self.rating = rating
        let note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        self.note = note.isEmpty ? nil : note
        self.photo = photo
    }

    /// Stands in for a drink the catalog cannot draw: something amber over a big cube.
    private static let house = (glass: Glassware.rocks, look: DrinkLook(colors: ["#D9A35B"], opacity: 0.8, fill: 0.6), wash: "#E8D5A8")

    private var isFreeForm: Bool { lines.isEmpty }
    private var hasPersonal: Bool { rating > 0 || note != nil }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ShareDateline(date: date)
            // The signature keeps its place at the foot; the page above takes the roomiest layout that fits.
            ViewThatFits(in: .vertical) {
                page(.roomy)
                page(.compact)
                page(.tight)
                page(.least)
            }
            .frame(maxHeight: .infinity, alignment: .top)
            ShareSignature()
        }
        .shareCard(seed: InkRandom.hash(name), label: accessibilityText)
    }

    // MARK: Layouts

    /// How much room a layout gives each piece. The recipe list gives way before the user's note does.
    private struct Fit {
        /// Drawing and photo sizes are multiplied by this.
        let scale: CGFloat
        let ingredients: Int
        /// The last resort, for a long recipe beside a long note: the note keeps as many lines as the page has room for.
        /// Every other layout prints it in full or is passed over.
        let excerpt: Bool

        static let roomy = Fit(scale: 1, ingredients: .max, excerpt: false)
        static let compact = Fit(scale: 0.84, ingredients: 6, excerpt: false)
        static let tight = Fit(scale: 0.72, ingredients: 4, excerpt: false)
        static let least = Fit(scale: 0.6, ingredients: 3, excerpt: true)
    }

    @ViewBuilder private func page(_ fit: Fit) -> some View {
        if isFreeForm { freePage(fit) } else { recipePage(fit) }
    }

    /// The drink beside its recipe, then the words under it. Spare room goes partly above the words and the rest
    /// below them, so the page settles towards its foot instead of leaving one empty block.
    private func recipePage(_ fit: Fit) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 10) {
                recipeColumn(fit)
                recipeArtwork(fit)
            }
            .padding(.top, 14)
            // The menu's own line, as on the recipe page: plain, never in quotation marks, and only when the user
            // wrote nothing, so the card speaks in one voice.
            if let tagline, note == nil {
                Spacer(minLength: 18).frame(maxHeight: 40)
                Text(tagline)
                    .font(InkFont.body(14.5))
                    .foregroundStyle(theme.inkSoft)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                if rating > 0 { RatingStars(rating: rating, size: 15).padding(.top, 14) }
            } else if hasPersonal {
                Spacer(minLength: 18).frame(maxHeight: 40)
                personal(fit)
            }
            Spacer(minLength: 12)
        }
    }

    /// No recipe to print, so the photo or drawing is the centrepiece and the name runs the full width under it.
    private func freePage(_ fit: Fit) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer(minLength: 14)
            freeArtwork(fit).frame(maxWidth: .infinity)
            Text(name)
                .font(InkFont.title(32))
                .foregroundStyle(theme.ink)
                .lineLimit(3)
                .minimumScaleFactor(0.6)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 16)
            if hasPersonal { personal(fit).padding(.top, 14) }
            Spacer(minLength: 12)
        }
    }

    // MARK: Pieces

    private func recipeColumn(_ fit: Fit) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            // A long name keeps to one line at a slightly smaller size, then breaks into two even lines.
            ViewThatFits(in: .horizontal) {
                nameText(name, size: 32).fixedSize()
                nameText(name, size: 27).fixedSize()
                nameText(ShareName.balanced(name), size: 32).lineLimit(2).minimumScaleFactor(0.7)
            }
            if let english {
                OriginalName(name, original: english)
                    .font(InkFont.english(18))
                    .foregroundStyle(theme.inkSoft)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            }
            // One line when it fits, otherwise the strength drops to a line of its own.
            ViewThatFits(in: .horizontal) {
                Text(spec.joined(separator: " · ")).fixedSize()
                VStack(alignment: .leading, spacing: 2) {
                    Text(spec.dropLast().joined(separator: " · "))
                    Text(spec.last ?? "")
                }
            }
            .font(InkFont.caption(12.5))
            .foregroundStyle(theme.inkSoft)
            .padding(.top, 6)
            HandRule(seed: InkRandom.hash(name), color: theme.ink.opacity(0.6))
                .padding(.top, 10)
                .padding(.bottom, 4)
            ShareRecipeList(lines: lines, limit: fit.ingredients)
        }
        // Natural height: text only shrinks when it is too wide, never because the drawing beside it is taller.
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private func nameText(_ text: String, size: CGFloat) -> some View {
        Text(text).font(InkFont.title(size)).foregroundStyle(theme.ink)
    }

    @ViewBuilder private func recipeArtwork(_ fit: Fit) -> some View {
        if let photo {
            // Small enough to leave the recipe column room for its names at full size.
            Polaroid(image: photo, side: 124 * fit.scale, caption: ShareDate.time(date), drawing: drawing, portrait: portrait)
                .padding(.top, 14)
                // Clear of the sketched border once the print is tilted.
                .padding(.trailing, 4)
        } else {
            drawn(width: 156 * fit.scale)
        }
    }

    @ViewBuilder private func freeArtwork(_ fit: Fit) -> some View {
        if let photo {
            Polaroid(image: photo, side: 156 * fit.scale, caption: ShareDate.time(date), drawing: nil, portrait: nil)
                .padding(.top, 10)
        } else {
            drawn(width: 112 * fit.scale)
        }
    }

    /// The drink in ink over a wash of its colour, in the illustration's 5:7 frame.
    private func drawn(width: CGFloat) -> some View {
        ZStack {
            if let portrait, theme.artStyle == .riso {
                FolioPlate(portrait).frame(width: width * 1.12, height: width * 1.4)
            } else {
                ColorWash(hex: wash, seed: drawing.seed)
                    .frame(width: width * 0.96, height: width * 0.96)
                    .offset(x: width * 0.03, y: width * 0.15)
                DrinkIllustration(drawing)
            }
        }
        .frame(width: width, height: width * 1.4)
    }

    /// The user's stars and note. An excerpted note is laid out first, so it takes every line the page can spare.
    private func personal(_ fit: Fit) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if rating > 0 { RatingStars(rating: rating, size: 15) }
            if let note { ShareQuote(text: note, excerpt: fit.excerpt) }
        }
        .layoutPriority(fit.excerpt ? 1 : 0)
    }

    private var accessibilityText: String {
        var parts = [L10n.tr("{0}分享卡片", name), ShareDate.spoken(date)]
        if let strength { parts.append(strength.spokenLabel) }
        if rating > 0 { parts.append(L10n.tr("{0} 星", rating)) }
        if let quote = note ?? tagline { parts.append(quote) }
        return parts.joined(separator: "，")
    }
}
