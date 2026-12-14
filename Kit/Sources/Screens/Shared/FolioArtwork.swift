import Catalog
import Ink
import SwiftUI

/// The book can also be rendered by the Gallery and widget targets. Only the host app opens the bar.
public struct OpenHomeBarAction: Sendable {
    private let handler: (@MainActor @Sendable (Recipe?) -> Void)?

    public init(_ handler: @escaping @MainActor @Sendable (Recipe?) -> Void) { self.handler = handler }
    fileprivate init() { handler = nil }

    var isAvailable: Bool { handler != nil }
    @MainActor public func callAsFunction(_ recipe: Recipe? = nil) { handler?(recipe) }
}

extension EnvironmentValues {
    @Entry public var openHomeBar = OpenHomeBarAction()
    @Entry public var practicedCocktails: Set<String> = []
}

/// Only the app owns the live bar. Ask it for one still when a personal recipe
/// is opened. Gallery, list rows and the widget never spin up a Metal renderer.
typealias FolioImageRenderer = @MainActor @Sendable (Recipe) async -> Image?

extension EnvironmentValues {
    @Entry var folioImageRenderer: FolioImageRenderer? = nil
}

#if os(iOS)
public extension View {
    func folioRecipeImage(_ render: @escaping @MainActor @Sendable (Recipe) async -> UIImage?) -> some View {
        environment(\.folioImageRenderer) { recipe in
            guard let image = await render(recipe) else { return nil }
            return Image(uiImage: image)
        }
    }
}
#endif

/// An edition of hand-finished portraits. Personal recipes keep their own glass, garnish and
/// liquid. The alternative watercolor medium still uses the procedural watercolor renderer.
struct FolioDrink: View {
    let recipe: Recipe
    var wash = true
    @Environment(\.inkTheme) private var theme

    static func hasPlate(for recipe: Recipe, theme: InkTheme) -> Bool {
        theme.artStyle == .riso && isInEdition(recipe)
    }

    nonisolated static func isInEdition(_ recipe: Recipe) -> Bool {
        FolioPlate.original(for: recipe) != nil
    }

    var body: some View {
        if Self.hasPlate(for: recipe, theme: theme) {
            FolioPlate(recipe.id)
        } else {
            ZStack {
                if wash, theme.artStyle == .riso {
                    ColorWash(hex: ColorWash.signature(of: recipe.look.colors), seed: InkRandom.hash(recipe.id), flecked: true)
                        .aspectRatio(1, contentMode: .fit)
                }
                DrinkIllustration(recipe)
                    .transformEnvironment(\.inkTheme) { $0.watercolorBloom = wash }
            }
            .accessibilityHidden(true)
        }
    }
}

/// Two fine rules common to the masthead, the order slip and the tasting note.
struct FolioRule: View {
    @Environment(\.inkTheme) private var theme

    var body: some View {
        VStack(spacing: 2) {
            Rectangle().frame(height: 0.5)
            Rectangle().frame(height: 0.5)
        }
        .foregroundStyle(theme.ink.opacity(0.38))
        .accessibilityHidden(true)
    }
}

/// Reveal the finished drawing from the center of the glass. Only the edge of the ink
/// changes, leaving the drink and camera still. No timer survives the reveal.
struct PrintReveal: ViewModifier, Animatable {
    var progress: Double

    init(visible: Bool) { progress = visible ? 1 : 0 }
    nonisolated var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        content.mask {
            if progress >= 1 {
                Rectangle()
            } else {
                Canvas { [progress] context, size in
                    let origin = CGPoint(x: size.width * 0.48, y: size.height * 0.59)
                    let reach = (0.06 + 0.95 * progress) * max(size.width, size.height)
                    var ink = Path()
                    // Bounded polar contour, slightly different where red and yellow inks meet.
                    for i in 0...64 {
                        let angle = .pi * Double(i) / 32
                        let r = reach * (1 + 0.072 * cos(5 * angle) + 0.04 * sin(13 * angle + progress * 3))
                        let point = CGPoint(x: origin.x + r * cos(angle), y: origin.y + r * sin(angle))
                        if i == 0 { ink.move(to: point) } else { ink.addLine(to: point) }
                    }
                    ink.closeSubpath()
                    context.addFilter(.blur(radius: 10))
                    context.fill(ink, with: .color(.white))
                }
            }
        }
    }
}

/// One representative bottle on the search shelf and its matching section rule.
struct FamilyBottle: View {
    let family: DrinkFamily
    @Environment(\.inkTheme) private var theme

    private var ingredient: String {
        switch family {
        case .agave: "tequila"
        case .aperitif: "campari"
        case .liqueur: "coffee_liqueur"
        case .other: "angostura_bitters"
        default: family.rawValue
        }
    }

    var body: some View {
        if theme.artStyle == .riso, let motif = CoastArt.motif(ingredient) {
            FolioPlate(motif)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .accessibilityHidden(true)
        } else {
            BottleIllustration(vessel: family.doodle.vessel, color: family.doodle.color, seed: InkRandom.hash(family.rawValue))
        }
    }
}

/// A small tasting flight. Use the actual drinks from the collection, with the
/// first glass a little larger. Width is bounded even on iPad or a full-screen sheet.
struct DrinkPortraits: View {
    private let recipes: [Recipe]
    @Environment(\.inkTheme) private var theme

    init(_ recipes: [Recipe]) { self.recipes = Array(recipes.prefix(3)) }

    var body: some View {
        if theme.artStyle == .riso && recipes.contains(where: FolioDrink.isInEdition) {
            GeometryReader { box in
                let width = min(box.size.height, box.size.width / [1, 1, 1.56, 2.06][recipes.count])
                let pair = recipes.count == 2
                ZStack {
                    ForEach(recipes.indices, id: \.self) { index in
                        let scale: CGFloat = index == 0 ? 1 : 0.82
                        let shift: CGFloat = pair ? (index == 0 ? -0.29 : 0.38) : [0, -0.62, 0.62][index]
                        FolioDrink(recipe: recipes[index], wash: false)
                            .frame(width: width * scale, height: width * scale)
                            .position(x: box.size.width / 2 + shift * width, y: box.size.height / 2 - (1 - scale) * width * 0.35)
                            .zIndex(index == 0 ? 1 : 0)
                    }
                }
            }
            .accessibilityHidden(true)
        } else {
            MenuDrinkStack(recipes)
        }
    }
}
