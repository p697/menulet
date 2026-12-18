import Catalog
import Engine
import Photos
import Ink
import Screens
import SwiftUI

/// Something the user can turn into a picture and post.
enum ShareItem: Identifiable {
    case drink(Recipe)
    case log(LogEntry)

    var id: String {
        switch self {
        case .drink(let recipe): "drink-\(recipe.id)"
        case .log(let entry): "log-\(entry.id)"
        }
    }

    /// Personal recipes and journal entries stay private; only bundled recipes have a public page.
    var recipeURL: URL? {
        guard case .drink(let recipe) = self,
              Catalog.shared.recipe(recipe.id) != nil else { return nil }
        return AppLink.publicRecipe(recipe.id)
    }
}

/// Preview of the card on paper or chalkboard, with save and share. A drink goes out as its recipe card or as the
/// classic card; a journal entry, with its stars, note and photo, as the classic card.
struct ShareSheet: View {
    let item: ShareItem
    @Environment(AppModel.self) private var model
    @Environment(\.inkTheme) private var appTheme
    @Environment(\.dismiss) private var dismiss
    @State private var chalkboard = false
    @State private var recipeCard = true
    @State private var photo: CGImage?
    @State private var photoReady = false
    @State private var proofs: [DrinkSpec: Image] = [:]
    @State private var rendered: UIImage?
    @State private var saved = false
    @State private var saveFailed = false
    @State private var showingActivity = false

    private var theme: InkTheme {
        chalkboard ? InkTheme.night : .day
    }

    var body: some View {
        NavigationStack {
            content
                .background(PaperBackground().environment(\.inkTheme, appTheme))
                .sheetCloseButton { dismiss() }
                .toolbarBackground(.hidden, for: .navigationBar)
        }
        .localizedInterface()
        .presentationBackground { PaperBackground().environment(\.inkTheme, appTheme) }
        .task {
            // Decode the journal photo once, off the main thread, before the first render.
            if case .log(let entry) = item, let data = entry.photo {
                photo = await Task.detached(priority: .userInitiated) { SharePhoto.decode(data) }.value
            }
            let source: Recipe? = switch item {
            case .drink(let recipe): recipe
            case .log(let entry): entry.recordedRecipe(in: model.catalog)
            }
            if let source { proofs = await AtelierGlass.proofs(for: [source]) }
            photoReady = true
            render()
        }
        .alert(L10n.tr("没能存到相册"), isPresented: $saveFailed) {
            Button(L10n.tr("好"), role: .cancel) {}
        } message: {
            Text(L10n.tr("请在「设置 › 小酒单 › 照片」里允许小酒单添加照片。"))
        }
        .onChange(of: chalkboard) {
            saved = false
            render()
        }
        .onChange(of: recipeCard) {
            saved = false
            render()
        }
        .sheet(isPresented: $showingActivity) {
            if let rendered {
                ActivitySheet(items: [rendered] + (item.recipeURL.map { [$0] } ?? [])) {
                    showingActivity = false
                }
            }
        }
    }

    private var content: some View {
        VStack(spacing: 20) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 18) { styles; papers }
                VStack(spacing: 2) { styles; papers }
            }

            GeometryReader { proxy in
                let scale = min(proxy.size.width / ShareCard.size.width, proxy.size.height / ShareCard.size.height)
                // The preview is the image itself, so what is saved or shared is exactly what is seen.
                Group {
                    if let rendered { Image(uiImage: rendered).resizable() } else { PaperBackground() }
                }
                    .frame(width: ShareCard.size.width, height: ShareCard.size.height)
                    .environment(\.inkTheme, theme)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                    .shadow(color: .black.opacity(0.14), radius: 18, y: 8)
                    .scaleEffect(scale)
                    .frame(width: proxy.size.width, height: proxy.size.height)
            }
            .padding(.horizontal, 24)
            .accessibilityElement()
            .accessibilityLabel(L10n.tr("分享卡片预览"))

            HStack(spacing: 12) {
                Button {
                    guard let rendered, !saved else { return }
                    Task { await save(rendered) }
                } label: {
                    Label(saved ? L10n.tr("已保存") : L10n.tr("存到相册"), systemImage: saved ? "checkmark" : "arrow.down.to.line")
                        .labelStyle(InkLabelStyle())
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.inkSecondary)
                // Once saved it stays at full strength: the tick says it's done, not that it's unavailable.
                .disabled(rendered == nil)
                if rendered != nil {
                    Button { showingActivity = true } label: {
                        Label(L10n.tr("分享"), systemImage: "square.and.arrow.up").labelStyle(InkLabelStyle()).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.ink)
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 12)
        }
    }

    @ViewBuilder private var styles: some View {
        if case .drink = item {
            HStack(spacing: 0) {
                CircleChoice(L10n.tr("配方卡"), selected: recipeCard) { recipeCard = true }
                CircleChoice(L10n.tr("经典卡"), selected: !recipeCard) { recipeCard = false }
            }
        }
    }

    private var papers: some View {
        HStack(spacing: 0) {
            CircleChoice(L10n.tr("纸张"), selected: !chalkboard) { chalkboard = false }
            CircleChoice(L10n.tr("黑板"), selected: chalkboard) { chalkboard = true }
        }
    }

    @ViewBuilder private var card: some View {
        switch item {
        case .drink(let recipe) where recipeCard: RecipeShareCard(recipe: recipe, catalog: model.catalog)
        case .drink(let recipe): DrinkShareCard(recipe: recipe, catalog: model.catalog)
        case .log(let entry): DrinkShareCard(log: entry, catalog: model.catalog, photo: photo)
        }
    }

    private func save(_ image: UIImage) async {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            saveFailed = true
            return
        }
        do {
            try await PHPhotoLibrary.shared().performChanges { @Sendable in PHAssetChangeRequest.creationRequestForAsset(from: image) }
            saved = true
            InkFeedback.saved()
        } catch {
            saveFailed = true
        }
    }

    private func render() {
        guard photoReady else { return }
        rendered = renderShareImage(card.environment(\.preparedDrinks, proofs).frame(width: ShareCard.size.width, height: ShareCard.size.height), theme: theme)
            .map { UIImage(cgImage: $0) }
    }
}
