import Catalog
import Engine
import Ink
import Screens
import SwiftUI

struct RecipeContainer: View {
    let recipeID: String
    @Environment(AppModel.self) private var model
    @Environment(Router.self) private var router
    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkTheme) private var theme
    @Environment(\.openRecipe) private var openRecipe
    @State private var selectedID: String?
    @State private var detail: IngredientRoute?
    @State private var pendingRecipe: String?
    @State private var letter: Feedback.Letter?
    @State private var editing = false
    @State private var choosingMenu = false
    @State private var showingMore = false
    @State private var batching = false
    @State private var batchFollow: (Recipe, Int)?
    @State private var sharing: ShareItem?
    @State private var favoriteTaps = 0
    @State private var showsFavoriteHint = false
    /// The first drink ever kept says where kept drinks go, once.
    @AppStorage("hasKeptAFavorite") private var hasKeptAFavorite = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private func stamp(_ recipe: Recipe) -> String? {
        guard recipe.isPersonal, let index = model.creationPage(recipe.id) else { return nil }
        let date = model.recipeRevisions[recipe.id].map { "   /   " + L10n.date($0, template: "MMMd") } ?? ""
        return "House No. " + String(format: "%02d", model.creations.count - index) + date
    }

    var body: some View {
        BarEdgeReader { edge in page(verticalBar: edge != nil) }
    }

    @ViewBuilder private func page(verticalBar: Bool) -> some View {
        if let recipe = model.catalog.recipe(selectedID ?? recipeID) {
            let isFavorite = model.isFavorite(recipe.id)
            RecipeDetailScreen(
                model: .init(recipe: recipe, strength: model.strength(of: recipe), lines: model.lines(for: recipe), catalog: model.catalog,
                             isFavorite: isFavorite, onShoppingList: model.onShoppingList,
                             versions: model.catalog.versions(of: recipe.cocktailID),
                             similar: SimilarDrinks.pick(for: recipe, among: model.menu.all + model.menu.nonAlcoholic, catalog: model.catalog),
                             showsFavoriteHint: showsFavoriteHint,
                             tweaks: RecipeTweak.history(for: recipe, entries: model.logs, catalog: model.catalog)),
                actions: .init(
                    followAlong: { servings in router.follow(recipeID: recipe.id, servings: servings, snapshot: model.snapshot(of: recipe, servings: servings)) },
                    log: { router.log(recipeID: recipe.id, snapshot: model.snapshot(of: recipe)) },
                    selectVersion: { selectedID = $0.id; model.selectVersion($0) },
                    addToShoppingList: { ingredient in
                        model.addToShoppingList(ingredient.id, reason: ShoppingReason.forRecipe(recipe).stored)
                        InkFeedback.added()
                    },
                    openIngredient: { detail = IngredientRoute(id: $0.id) },
                    openRecipe: { openRecipe($0.id) },
                    reportProblem: { letter = Feedback.problem(with: recipe) },
                    batch: { batching = true },
                    addToMenu: { choosingMenu = true }, stamp: stamp(recipe),
                    replay: { snapshot in router.follow(recipeID: snapshot.recipe.id, servings: snapshot.servings, snapshot: snapshot) }
                )
            )
            .onAppear { ProductAnalytics.capture(.recipe) }
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            .inkToolbar {
                // With the icons down the side, the page starts at the top with the drink's own name.
                if !verticalBar { ToolbarItem(placement: .principal) {
                    Text(recipe.isPersonal ? CoastOrder.tr("我的创作") : L10n.tr("配方"))
                        .font(InkFont.body(18)).foregroundStyle(theme.ink)
                } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { toggleFavorite(recipe) } label: {
                        Image(systemName: isFavorite ? "heart.fill" : "heart")
                            .foregroundStyle(isFavorite ? theme.accent : theme.ink)
                            .contentTransition(.symbolEffect(.replace))
                            .symbolEffect(.bounce, value: reduceMotion ? 0 : favoriteTaps)
                    }
                    .sensoryFeedback(.impact(weight: .light), trigger: favoriteTaps)
                    .accessibilityLabel(isFavorite ? L10n.tr("取消收藏") : L10n.tr("收藏"))
                    .accessibilityIdentifier("recipe.favorite")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { sharing = .drink(recipe) } label: {
                        Image(systemName: "square.and.arrow.up").foregroundStyle(theme.ink)
                    }
                    .accessibilityLabel(L10n.tr("分享"))
                    .accessibilityIdentifier("recipe.share")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showingMore = true } label: {
                        Image(systemName: "ellipsis").foregroundStyle(theme.ink)
                    }
                    .accessibilityLabel(L10n.tr("更多"))
                    .accessibilityIdentifier("recipe-more")
                }
            }
            .task(id: showsFavoriteHint) {
                guard showsFavoriteHint else { return }
                try? await Task.sleep(for: .seconds(2))
                withAnimation(.easeOut(duration: 0.4)) { showsFavoriteHint = false }
            }
            .paperMenu(isPresented: $showingMore) {
                Button(L10n.tr("加入酒单"), systemImage: "menucard") { choosingMenu = true }
                Button(recipe.isPersonal ? L10n.tr("编辑我的版本") : L10n.tr("存为我的版本"),
                       systemImage: recipe.isPersonal ? "pencil" : "plus.square.on.square") { editing = true }
            }
            .sheet(isPresented: $choosingMenu) { MenuDestinationPicker(recipe: recipe) }
            .sheet(isPresented: $editing) {
                RecipeEditorContainer(original: recipe, editing: recipe.isPersonal, saved: { selectedID = $0.id }, deleted: {
                    if let fallback = model.catalog.versions(of: recipe.cocktailID).first { selectedID = fallback.id }
                    else { dismiss() }
                })
            }
            .sheet(isPresented: $batching, onDismiss: {
                if let (chosen, servings) = batchFollow {
                    batchFollow = nil
                    router.follow(recipeID: chosen.id, servings: servings, snapshot: model.snapshot(of: chosen, servings: servings))
                }
            }) {
                BatchContainer(recipe: recipe) { chosen, servings in batchFollow = (chosen, servings); batching = false }
            }
            .sheet(item: $sharing) { item in ShareSheet(item: item) }
            .feedback($letter)
            // The same page the cabinet opens, full height.
            .sheet(item: $detail, onDismiss: {
                if let pendingRecipe { openRecipe(pendingRecipe) }
                pendingRecipe = nil
            }) { route in
                IngredientDetailContainer(ingredientID: route.id) { other in
                    pendingRecipe = other.id
                    detail = nil
                }
            }
        } else {
            ContentUnavailableView(L10n.tr("找不到这杯酒"), systemImage: "wineglass")
        }
    }

    private func toggleFavorite(_ recipe: Recipe) {
        let keeping = !model.isFavorite(recipe.id)
        model.toggleFavorite(recipe.id)
        favoriteTaps += 1
        guard keeping, !hasKeptAFavorite else { return }
        hasKeptAFavorite = true
        withAnimation(.easeOut(duration: 0.3)) { showsFavoriteHint = true }
        AccessibilityNotification.Announcement(L10n.tr("收进了 配方 › 我的收藏")).post()
    }
}
