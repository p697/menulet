import Catalog
import Engine
import Ink
import SwiftUI

/// One page of the journal: the photo or drawing, the date, the stars and what the user wrote.
///
public struct LogEntryScreen: View {
    public struct Model: Sendable {
        public var entry: LogEntry
        /// Nil for drinks outside the catalog.
        public var recipe: Recipe?
        /// The full-size photo, read only for this page. Lists can keep a small copy in `entry.photo`; nil falls back to it.
        public var photo: Data?
        public var comparison: RecipeTweak?
        public var catalog: Catalog

        public init(entry: LogEntry, recipe: Recipe? = nil, photo: Data? = nil, catalog: Catalog = .shared) {
            self.entry = entry
            self.recipe = recipe
            self.photo = photo
            self.catalog = catalog
            comparison = RecipeTweak(entry: entry, catalog: catalog)
        }
    }

    public struct Actions {
        public var share: () -> Void
        public var edit: () -> Void
        /// Called after the user confirms.
        public var delete: () -> Void
        public var openRecipe: () -> Void
        /// The drink's own page, when `openRecipe` goes by the measures that were kept.
        public var openPage: (() -> Void)?

        public init(share: @escaping () -> Void, edit: @escaping () -> Void, delete: @escaping () -> Void, openRecipe: @escaping () -> Void,
                    openPage: (() -> Void)? = nil) {
            self.share = share
            self.edit = edit
            self.delete = delete
            self.openRecipe = openRecipe
            self.openPage = openPage
        }
    }

    let model: Model
    let actions: Actions
    @State private var confirmingDelete = false
    @State private var viewingPhoto = false
    @Environment(\.inkTheme) private var theme

    public init(model: Model, actions: Actions) {
        self.model = model
        self.actions = actions
    }

    private var entry: LogEntry { model.entry }
    private var photo: Data? { model.photo ?? entry.photo }
    private var spec: DrinkSpec { .journal(model.recipe) }

    public var body: some View {
        InkScroll {
            VStack(alignment: .leading, spacing: 0) {
                hero.padding(.top, 4)
                titleBlock.padding(.top, photo == nil ? 10 : model.recipe == nil ? 22 : 30)
                if !entry.note.isEmpty {
                    Text(entry.note)
                        .foregroundStyle(theme.ink)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .ruledPaper()
                        .padding(.top, 24)
                }
                if !entry.tags.isEmpty { tags.padding(.top, 20) }
                if let snapshot = entry.snapshot {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(L10n.tr("当时的配方 · {0} · {1} 杯", snapshot.recipe.versionName, snapshot.servings)).font(InkFont.item(18))
                        if let comparison = model.comparison { RecipeChanges(tweak: comparison, catalog: model.catalog) }
                        DisclosureGroup(L10n.tr("材料 · 每杯用量")) {
                            ForEach(Array(snapshot.recipe.items.enumerated()), id: \.offset) { _, item in
                                let name = snapshot.ingredients.first { $0.id == item.ingredient }?.name ?? model.catalog[item.ingredient]?.name ?? item.ingredient.rawValue
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(verbatim: name)
                                    Text(amounts: Serving.text(for: item.amount), size: 16)
                                    if let brand = snapshot.brands[item.ingredient.rawValue], !brand.isEmpty { Text(verbatim: brand).font(InkFont.caption(13)).foregroundStyle(theme.inkSoft) }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .accessibilityElement(children: .combine)
                                .padding(.vertical, 4)
                            }
                        }
                    }.font(InkFont.body(16)).disclosureGroupStyle(InkDisclosureStyle()).padding(.top, 26)
                } else if entry.recipeID != nil {
                    Text(verbatim: L10n.tr("这条旧记录没有保存当时用量，下面打开的是当前配方。")).font(InkFont.caption(14)).foregroundStyle(theme.inkSoft).padding(.top, 24)
                }
                if model.recipe != nil { again.padding(.top, 34) }
                if let open = actions.openPage {
                    Button(L10n.tr("看配方"), action: open).buttonStyle(.inkQuiet).frame(maxWidth: .infinity).padding(.top, 8)
                        .accessibilityIdentifier("entry.recipe")
                }
                deleteButton.padding(.top, model.recipe == nil ? 34 : 18)
                Color.clear.frame(height: 40)
            }
            .padding(.horizontal, 24)
        }
        .background(PaperBackground())
        .inkToolbar {
            // Separate items with the shared glass hidden, so they read as ink on paper like the rest of the app.
            ToolbarItem(placement: .primaryAction) {
                Button(L10n.tr("分享这一杯"), systemImage: "square.and.arrow.up", action: actions.share)
            }
            ToolbarItem(placement: .primaryAction) {
                Button(L10n.tr("编辑"), systemImage: "pencil", action: actions.edit)
            }
        }
        .tint(theme.ink)
        .photoViewer(isPresented: $viewingPhoto, photo: photo, id: entry.id.uuidString, title: entry.title)
    }

    // MARK: Sections

    @ViewBuilder private var hero: some View {
        if let photo {
            // The photo mounted on the page. A catalog drink gets its sticker pressed onto the corner;
            // a drink the user named has no drawing worth adding, the photo says it all.
            let landscape = JournalPhotos.isLandscape(photo, id: entry.id.uuidString)
            Button { viewingPhoto = true } label: {
                // 4:3 either way, as wide as the page allows. The sticker overhangs a landscape print only a little,
                // because that print can reach the page margin.
                Color.clear
                    .aspectRatio(landscape ? 4 / 3 : 3 / 4, contentMode: .fit)
                    .frame(maxWidth: landscape ? 328 : 246)
                    .overlay { JournalPhoto(data: photo, id: entry.id.uuidString, side: 330) }
                    .clipped()
                    .overlay { PhotoCorners(color: theme.ink.opacity(0.88), size: 22) }
                    .rotationEffect(.degrees(-1.5))
                    .overlay(alignment: .bottomTrailing) {
                        if model.recipe != nil {
                            DrinkSticker(spec: spec, portrait: model.recipe.flatMap(FolioPlate.original), tilt: 8, backed: true)
                                .frame(width: 92, height: 92)
                                .offset(x: landscape ? 4 : 38, y: 30)
                        }
                    }
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .frame(maxWidth: .infinity)
            .padding(.top, 8)
            .accessibilityLabel(L10n.tr("{0}的照片", entry.title))
            .accessibilityHint(L10n.tr("轻点查看大图"))
        } else if let recipe = model.recipe {
            FolioDrink(recipe: recipe)
                .frame(height: 230)
                .frame(maxWidth: .infinity)
        } else {
            ZStack {
                                PortraitLight(hex: spec.washHex)
                    .frame(width: 200, height: 200)
                    .offset(x: 16, y: 6)
                DrinkIllustration(spec)
                    .frame(height: 230)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: JournalDate.dayLine(entry.date) + " · " + JournalDate.time(entry.date))
                .font(InkFont.caption(14))
                .foregroundStyle(theme.inkSoft)
            Text(entry.title)
                .font(InkFont.title(32))
                .foregroundStyle(theme.ink)
                .lineLimit(2)
                .minimumScaleFactor(0.75)
                .padding(.bottom, 2)
            if model.recipe?.nameEn != nil || entry.rating > 0 {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    if let english = model.recipe?.nameEn {
                        Text(english).font(InkFont.english(20)).foregroundStyle(theme.inkSoft)
                        Spacer(minLength: 0)
                    }
                    if entry.rating > 0 {
                        JournalStars(rating: entry.rating, size: 16)
                            .alignmentGuide(.firstTextBaseline) { d in d[.bottom] - 2 }
                    }
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// The words the user circled when logging, written out as one quiet line: a record, not a control.
    /// Each word stays whole when the line wraps.
    private var tags: some View {
        WordFlow(lineSpacing: 4) {
            ForEach(Array(entry.tags.enumerated()), id: \.offset) { index, tag in
                Text(index < entry.tags.count - 1 ? tag + " · " : tag)
            }
        }
        .font(InkFont.item(16))
        .foregroundStyle(theme.inkSoft)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.tr("标签：") + entry.tags.joined(separator: L10n.listSeparator))
    }

    private var again: some View {
        Button(action: actions.openRecipe) {
            HStack(spacing: 6) {
                Text(entry.snapshot == nil ? L10n.tr("查看当前配方") : L10n.tr("照上次再调"))
                Image(systemName: "arrow.forward").font(.system(size: 14, weight: .regular))
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.inkSecondary)
        .accessibilityLabel(entry.snapshot == nil ? L10n.tr("查看当前配方") : L10n.tr("照上次再调"))
    }

    private var deleteButton: some View {
        Button { confirmingDelete = true } label: {
            Text(L10n.tr("删掉这条记录"))
                .font(InkFont.caption(14))
                .foregroundStyle(theme.inkSoft)
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .confirmationDialog(L10n.tr("删掉这条记录？"), isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button(L10n.tr("删掉"), role: .destructive, action: actions.delete)
            Button(L10n.tr("留着"), role: .cancel) {}
        } message: {
            Text(L10n.tr("删掉后就找不回来了。"))
        }
    }
}

// MARK: - Photo viewer

/// The photo on its own, as large as the screen allows. Pinch or double-tap to look closer, drag down or tap the cross to put it back.
private struct PhotoViewer: View {
    let photo: Data
    let id: String
    let title: String
    @State private var zoom: CGFloat = 1
    @State private var pan: CGSize = .zero
    @GestureState private var pinch: CGFloat = 1
    @GestureState private var drag: CGSize = .zero
    @State private var moved = Date.distantPast
    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let maxZoom: CGFloat = 4

    var body: some View {
        GeometryReader { proxy in
            let scale = min(max(zoom * pinch, 1), Self.maxZoom)
            // At full size a drag pulls the photo down to put it away; zoomed in, it moves the photo around.
            let pull = zoom > 1 ? 0 : max(drag.height, 0)
            let offset = zoom > 1 ? clamped(pan + drag, scale: scale, in: proxy.size) : CGSize(width: 0, height: pull)
            JournalPhoto(data: photo, id: id, side: max(proxy.size.width, proxy.size.height), contentMode: .fit)
                .frame(width: proxy.size.width, height: proxy.size.height)
                .scaleEffect(scale * (1 - min(pull / 2000, 0.1)))
                .offset(offset)
                .opacity(1 - min(pull / 600, 0.4))
                .contentShape(.rect)
                .gesture(magnify.simultaneously(with: dragGesture(in: proxy.size)))
                .onTapGesture(count: 2) {
                    withAnimation(Animation.ink(.snappy, reduceMotion: reduceMotion)) {
                        zoom = zoom > 1 ? 1 : 2
                        pan = .zero
                    }
                }
        }
        .background(PaperBackground())
        .overlay(alignment: .topTrailing) {
            PaperCloseButton { dismiss() }
                .padding(.trailing, 16)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L10n.tr("{0}的照片", title))
        .accessibilityAction(.escape) { dismiss() }
    }

    private var magnify: some Gesture {
        MagnifyGesture()
            .updating($pinch) { value, state, _ in state = value.magnification }
            .onEnded { value in
                withAnimation(Animation.ink(.snappy, reduceMotion: reduceMotion)) {
                    zoom = min(max(zoom * value.magnification, 1), Self.maxZoom)
                    if zoom == 1 { pan = .zero }
                }
            }
    }

    private func dragGesture(in size: CGSize) -> some Gesture {
        DragGesture()
            .updating($drag) { value, state, _ in state = value.translation }
            .onChanged { moved = $0.time }
            .onEnded { value in
                if zoom > 1 {
                    pan = clamped(pan + value.translation, scale: zoom, in: size)
                } else if value.translation.height > 120 || value.predictedEndTranslation.height > 260 && !FingerRest.isRest(value.time.timeIntervalSince(moved)) {
                    dismiss()
                }
            }
    }

    /// Keeps the zoomed photo covering the screen instead of sliding off it.
    private func clamped(_ offset: CGSize, scale: CGFloat, in size: CGSize) -> CGSize {
        let limitX = size.width * (scale - 1) / 2, limitY = size.height * (scale - 1) / 2
        return CGSize(width: min(max(offset.width, -limitX), limitX), height: min(max(offset.height, -limitY), limitY))
    }
}

private func + (a: CGSize, b: CGSize) -> CGSize { CGSize(width: a.width + b.width, height: a.height + b.height) }

private extension View {
    @ViewBuilder
    func photoViewer(isPresented: Binding<Bool>, photo: Data?, id: String, title: String) -> some View {
        #if os(iOS)
        fullScreenCover(isPresented: isPresented) {
            if let photo { PhotoViewer(photo: photo, id: id, title: title) }
        }
        #else
        sheet(isPresented: isPresented) {
            if let photo { PhotoViewer(photo: photo, id: id, title: title).frame(minWidth: 480, minHeight: 640) }
        }
        #endif
    }
}
