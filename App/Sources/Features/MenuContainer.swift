import Catalog
import Engine
import Ink
import Screens
import SwiftUI

/// 配方, the home tab.
struct MenuContainer: View {
    @Environment(AppModel.self) private var model
    @Environment(Router.self) private var router
    @Environment(\.openRecipe) private var openRecipe

    var body: some View {
        MenuScreen(model: model.menuPage, search: search, zeroCollection: {
            router.push(.collection(MenuCollection.alcoholFree.id), in: .menu)
        }) { openRecipe($0.id) }
        .toolbarVisibility(.hidden, for: .navigationBar)
    }

    private func search() { router.push(.find, in: .menu) }
}

/// Search opens from the phone masthead and has a dedicated place in the tablet sidebar.
struct SearchContainer: View {
    @AppStorage(LocalUserData.recentSearchesKey, store: L10n.defaults) private var recentSearches = "[]"
    @Environment(AppModel.self) private var model
    @Environment(\.openRecipe) private var openRecipe
    @Binding var query: String
    @FocusState private var searchFocused: Bool
    @State private var letter: Feedback.Letter?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkTheme) private var theme
    @Environment(Router.self) private var router

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                HStack(spacing: 8) {
                    Image("StudioFind").resizable().frame(width: 20, height: 20)
                    TextField(L10n.tr("酒名、材料或口味"), text: $query)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                        .focused($searchFocused).submitLabel(.search)
                        .accessibilityIdentifier("ink.search")
                    if !query.isEmpty {
                        Button { query = "" } label: { Image(systemName: "xmark.circle.fill") }
                            .accessibilityLabel(L10n.tr("清空"))
                    }
                }
                .padding(.horizontal, 10).frame(minHeight: 44)
                .background(theme.ink.opacity(0.05), in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(theme.ink.opacity(0.2), lineWidth: 0.8))
                Button(L10n.tr("取消")) {
                    query = ""
                    if router.tab == .search { router.selectTab(.menu) } else { dismiss() }
                }.frame(minHeight: 44)
            }.padding(.horizontal, 18).padding(.vertical, 8).font(InkFont.body(16))
            SearchScreen(model: model.menuPage, query: $query, recentSearches: $recentSearches,
                         isEditing: searchFocused, reportMissing: { letter = Feedback.missing($0) },
                         endEditing: { searchFocused = false }) { recipe in openRecipe(recipe.id) }
        }
        .background(PaperBackground()).foregroundStyle(theme.ink)
        .toolbarVisibility(.hidden, for: .navigationBar)
            .onDisappear { searchFocused = false }
            .feedback($letter)
    }
}

struct MenuCollectionContainer: View {
    let collectionID: MenuCollection.ID
    @Environment(AppModel.self) private var model
    @Environment(PlusStore.self) private var plus
    @Environment(\.openRecipe) private var openRecipe

    var body: some View {
        if collectionID == MenuCollection.alcoholFree.id, !PlusAccess.allows(.alcoholFreeCollection, purchased: plus.hasPlus) {
            if plus.checkedEntitlements { PlusPaywall(reason: .alcoholFree) }
            else { ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity).background(PaperBackground()) }
        } else if collectionID == MenuCollection.party.id { collection.partyPlanner() }
        else { collection }
    }

    @ViewBuilder private var collection: some View {
        if let page = MenuCollectionScreen.Model(id: collectionID, menu: model.menuPage, favorites: model.favorites) {
            MenuCollectionScreen(model: page, actions: .init(open: { recipe in openRecipe(model.preferredRecipe(for: recipe.id)?.id ?? recipe.id) }))
                .toolbarBackground(.hidden, for: .navigationBar)
                .navigationBarTitleDisplayMode(.inline)
        } else {
            ContentUnavailableView(L10n.tr("这组酒暂时空了"), systemImage: "wineglass")
        }
    }
}
