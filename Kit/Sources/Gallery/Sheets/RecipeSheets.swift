import Catalog
import Engine
import Ink
import Screens
import SwiftUI

enum RecipeSheets {
    @MainActor static var all: [GallerySheet] {
        ["negroni", "mojito", "margarita", "old_fashioned"].map { id in
            GallerySheet("recipe-\(id)") { Phone(height: 2300) { RecipePreview(id: id) } }
        } + pageSheets + ounceSheets + followSheets
    }

    /// The recipe page in Chinese and English: each thing its status can say (one missing named, several missing, a
    /// category to confirm, a stand-in, the seal), an alcohol-free drink, a drink with versions, the first screen of a
    /// 6.3-inch phone, a short phone's smaller drawing and the first-favourite hint.
    @MainActor static var pageSheets: [GallerySheet] {
        let pages: [(name: String, height: CGFloat?, preview: () -> RecipePreview)] = [
            ("negroni", 2300, { RecipePreview(id: "negroni") }),
            ("mojito", 2300, { RecipePreview(id: "mojito") }),
            ("manhattan", 2300, { RecipePreview(id: "manhattan") }),
            ("confirm", 1100, { RecipePreview(id: "manhattan", pantry: Pantry(owned: Sample.pantry.owned.union(["whiskey", "sweet_vermouth", "angostura_bitters"]))) }),
            ("substitute", 1100, { RecipePreview(id: "mojito", pantry: FollowSamples.standIns) }),
            ("shirley_temple", 2300, { RecipePreview(id: "shirley_temple") }),
            ("zombie", 1100, { RecipePreview(id: "zombie") }),
            ("first-screen", nil, { RecipePreview(id: "negroni") }),
            ("favorite-hint", nil, { RecipePreview(id: "negroni", showsFavoriteHint: true) }),
        ]
        let chinese = pages.filter { !["negroni", "mojito"].contains($0.name) }.map { page in
            GallerySheet("recipe-" + page.name) { Phone(height: page.height ?? 874) { page.preview() } }
        }
        let english = pages.map { page in
            GallerySheet("recipe-\(page.name)-en", language: "en") { Phone(height: page.height ?? 874) { page.preview() } }
        }
        return chinese + english + [GallerySheet("recipe-small-en", language: "en") { SmallPhone { RecipePreview(id: "negroni") } }]
    }

    /// Amounts in ounces: bar measures, a top-up, dashes with their footnote, and the hand-written figures of 跟着调.
    @MainActor static var ounceSheets: [GallerySheet] {
        [
            GallerySheet("recipe-mojito-oz", volume: .ounces) { Phone(height: 1500) { RecipePreview(id: "mojito") } },
            GallerySheet("recipe-old_fashioned-oz", volume: .ounces) { Phone(height: 1500) { RecipePreview(id: "old_fashioned") } },
            // Thirds of an ounce, which 霞鹜文楷 has no glyph for.
            GallerySheet("recipe-margarita-oz", volume: .ounces) { Phone(height: 1500) { RecipePreview(id: "margarita") } },
            GallerySheet("follow-prep-oz", volume: .ounces) { Phone(height: 1150) { FollowPreview(id: "mojito", servings: 2, page: .prep) } },
            GallerySheet("follow-step-oz", volume: .ounces) { Phone { FollowPreview(id: "daiquiri", page: .step(1)) } },
        ]
    }

    /// 跟着调: negroni (1 cup) as the main set, mojito (2 cups, built in the glass) and daiquiri (2 cups, shaken) to
    /// check scaling, margarita for the shaker setup, then the edge cases: stand-ins, a missing main spirit, a long step,
    /// a "don't stir" step, a line no step names, many steps, nothing at all, and the long steps on a 375 pt phone.
    @MainActor static var followSheets: [GallerySheet] {
        [
            GallerySheet("follow-prep") { Phone { FollowPreview(id: "negroni", page: .prep) } },
            GallerySheet("follow-step") { Phone { FollowPreview(id: "negroni", page: .step(1)) } },
            GallerySheet("follow-step-stir") { Phone { FollowPreview(id: "negroni", page: .step(2)) } },
            GallerySheet("follow-done") { Phone { FollowPreview(id: "negroni", page: .done) } },
            GallerySheet("follow-prep-mojito") { Phone(height: 1150) { FollowPreview(id: "mojito", servings: 2, page: .prep) } },
            GallerySheet("follow-step-mojito") { Phone { FollowPreview(id: "mojito", servings: 2, page: .step(0)) } },
            GallerySheet("follow-step-muddle") { Phone { FollowPreview(id: "mojito", servings: 2, page: .step(1)) } },
            GallerySheet("follow-step-last") { Phone { FollowPreview(id: "negroni", page: .step(3)) } },
            GallerySheet("follow-done-mojito") { Phone { FollowPreview(id: "mojito", servings: 2, page: .done) } },
            GallerySheet("follow-prep-margarita") { Phone(height: 1080) { FollowPreview(id: "margarita", page: .prep) } },
            GallerySheet("follow-tools") { BarToolSheet() },
            GallerySheet("follow-prep-substitute") { Phone(height: 1250) { FollowPreview(id: "mojito", pantry: FollowSamples.standIns, page: .prep) } },
            GallerySheet("follow-step-substitute") { Phone { FollowPreview(id: "mojito", pantry: FollowSamples.standIns, page: .step(0)) } },
            GallerySheet("follow-prep-garnish") { Phone(height: 1150) { FollowPreview(id: "old_fashioned", page: .prep) } },
            GallerySheet("follow-step-long") { Phone { FollowPreview(id: "old_fashioned", page: .step(0)) } },
            GallerySheet("follow-step-stir-built") { Phone { FollowPreview(id: "old_fashioned", page: .step(2)) } },
            GallerySheet("follow-step-sunrise") { Phone { FollowPreview(id: "tequila_sunrise", page: .step(1)) } },
            GallerySheet("follow-step-ice") { Phone { FollowPreview(id: "gin_tonic", page: .step(0)) } },
            GallerySheet("follow-step-shake") { Phone { FollowPreview(id: "daiquiri", page: .step(1)) } },
            GallerySheet("follow-step-many") { Phone { FollowPreview(recipe: FollowSamples.manySteps, page: .step(9)) } },
            GallerySheet("follow-prep-bare") { Phone { FollowPreview(recipe: FollowSamples.bare, page: .prep) } },
            GallerySheet("follow-step-shake-split") { Phone { FollowPreview(id: "daiquiri", servings: 2, page: .step(2)) } },
            GallerySheet("follow-step-unnamed") { Phone { FollowPreview(id: "gin_tonic", page: .step(3)) } },
            GallerySheet("follow-step-small-long") { SmallPhone { FollowPreview(id: "old_fashioned", page: .step(0)) } },
            GallerySheet("follow-step-small-sunrise") { SmallPhone { FollowPreview(id: "tequila_sunrise", page: .step(1)) } },
        ]
    }
}

struct RecipePreview: View {
    let recipe: Recipe
    let pantry: Pantry
    let showsFavoriteHint: Bool

    init(id: String, pantry: Pantry = Sample.pantry, showsFavoriteHint: Bool = false) { self.init(Sample.catalog.recipe(id)!, pantry: pantry, showsFavoriteHint: showsFavoriteHint) }
    init(_ recipe: Recipe, pantry: Pantry = Sample.pantry, showsFavoriteHint: Bool = false) { (self.recipe, self.pantry, self.showsFavoriteHint) = (recipe, pantry, showsFavoriteHint) }

    var body: some View {
        let match = Matcher(catalog: Sample.catalog).match(recipe, pantry: pantry)
        RecipeDetailScreen(
            model: .init(recipe: recipe, strength: StrengthEstimator(catalog: Sample.catalog).estimate(recipe), lines: match.lines,
                         catalog: Sample.catalog, isFavorite: showsFavoriteHint,
                         versions: Sample.catalog.versions(of: recipe.cocktailID),
                         showsFavoriteHint: showsFavoriteHint),
            actions: .init(followAlong: { _ in }, log: {}, reportProblem: {})
        )
    }
}

struct FollowPreview: View {
    let recipe: Recipe
    var servings = 1
    var pantry = Sample.pantry
    let page: FollowAlongScreen.Page
    var clock: FollowAlongScreen.StepClock?
    var verdict: TasteFix.Verdict?

    init(recipe: Recipe, servings: Int = 1, pantry: Pantry = Sample.pantry, page: FollowAlongScreen.Page,
         clock: FollowAlongScreen.StepClock? = nil, verdict: TasteFix.Verdict? = nil) {
        self.recipe = recipe
        self.servings = servings
        self.pantry = pantry
        self.page = page
        self.clock = clock
        self.verdict = verdict
    }

    init(id: String, servings: Int = 1, pantry: Pantry = Sample.pantry, page: FollowAlongScreen.Page,
         clock: FollowAlongScreen.StepClock? = nil, verdict: TasteFix.Verdict? = nil) {
        self.init(recipe: Sample.catalog.recipe(id)!, servings: servings, pantry: pantry, page: page, clock: clock, verdict: verdict)
    }

    var body: some View {
        let match = Matcher(catalog: Sample.catalog).match(recipe, pantry: pantry)
        FollowAlongScreen(
            model: .init(recipe: recipe, strength: StrengthEstimator(catalog: Sample.catalog).estimate(recipe), servings: servings,
                         lines: match.lines, catalog: Sample.catalog),
            actions: .init(close: {}, finish: { _, _ in }, shelve: { _ in }, adjust: {}),
            page: page,
            clock: clock,
            verdict: verdict
        )
        // The home indicator area a real phone keeps clear.
        .padding(.bottom, 24)
    }
}

/// iPhone SE / mini width (375 × 667 pt), the narrowest phone the steps have to fit.
struct SmallPhone<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        content
            .padding(.top, 20)
            .frame(width: 375, height: 667, alignment: .topLeading)
            .background(PaperBackground())
            .clipped()
    }
}

/// Pantries and recipes for the follow-along edge cases.
enum FollowSamples {
    /// Lemon juice for lime and sugar for syrup: one plain stand-in, one to make first.
    static var standIns: Pantry {
        var pantry = Sample.pantry
        pantry.owned.subtract(["lime_juice", "simple_syrup"])
        pantry.owned.formUnion(["lemon_juice", "sugar"])
        return pantry
    }

    /// The old fashioned's steps three times over, to see a two-digit step count.
    static var manySteps: Recipe { variant(of: "old_fashioned", steps: { Array(repeating: $0, count: 3).flatMap { $0 } }) }

    /// Nothing to measure and nothing to do.
    static var bare: Recipe { variant(of: "old_fashioned", items: [], garnish: [], steps: { _ in [] }) }

    private static func variant(of id: String, items: [RecipeItem]? = nil, garnish: [Garnish]? = nil, steps: ([String]) -> [String]) -> Recipe {
        let base = Sample.catalog.recipe(id)!
        return Recipe(id: base.id, name: base.name, nameEn: base.nameEn, tagline: base.tagline, base: base.base, items: items ?? base.items,
                      method: base.method, glass: base.glass, ice: base.ice, garnish: garnish ?? base.garnish, steps: steps(base.steps),
                      flavors: base.flavors, look: base.look, source: base.source)
    }
}

/// Every bar tool on one counter, a few empty glasses, each kind of ice, then counter scenes: tools standing in drinks
/// and tools set beside wide and narrow glasses, each pair centred.
struct BarToolSheet: View {
    @Environment(\.inkTheme) private var theme

    private let tools: [BarTool] = [.shaker, .strainer, .jigger, .barSpoon, .muddler, .blender, .mixingGlass,
                                    .glass(.rocks), .glass(.coupe), .glass(.highball), .glass(.copperMug),
                                    .ice(.cubes), .ice(.bigCube), .ice(.crushed)]

    private var working: [(DrinkSpec, BarTool)] {
        ["negroni", "mojito", "gin_tonic", "old_fashioned", "white_russian"].compactMap { Sample.catalog.recipe($0) }.enumerated().map { index, recipe in
            (DrinkSpec(glass: index == 4 ? .copperMug : recipe.glass, look: recipe.look, ice: recipe.ice, garnish: [], seed: 3), index == 1 ? .muddler : .barSpoon)
        }
    }

    private let beside: [(Glassware, BarTool)] = [(.coupe, .shaker), (.rocks, .ice(.bigCube)), (.highball, .ice(.cubes)),
                                                   (.margarita, .strainer), (.hurricane, .blender), (.rocks, .jigger)]

    var body: some View {
        VStack(alignment: .leading, spacing: 26) {
            Rows(items: tools, columns: 7, spacing: 26) { tool in
                VStack(spacing: 6) {
                    BarToolIllustration(tool, seed: 3).frame(width: 110, height: 154)
                    Text(label(tool)).font(InkFont.hand(16)).foregroundStyle(theme.inkSoft).lineLimit(1)
                }
                .frame(width: 120)
            }
            Rows(items: working, columns: 7, spacing: 26) { drink, tool in
                CounterScene(glass: drink.glass, drink: drink, tool: tool).frame(width: 120, height: 168)
            }
            Rows(items: beside, columns: 4, spacing: 26) { glass, tool in
                CounterScene(glass: glass, tool: tool, seed: 3)
                    .frame(width: 220, height: 168)
                    .overlay { Rectangle().stroke(theme.inkFaint.opacity(0.4), lineWidth: 0.5) }
            }
        }
        .padding(30)
        .background(PaperBackground())
    }

    private func label(_ tool: BarTool) -> String {
        switch tool {
        case .glass(let glass): "glass \(glass.rawValue)"
        case .ice(let ice): "ice \(ice.rawValue)"
        default: String(describing: tool)
        }
    }
}
