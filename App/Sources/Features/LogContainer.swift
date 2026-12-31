import Catalog
import Engine
import Ink
import PhotosUI
import Screens
import StoreKit
import SwiftUI

/// "记一杯": one sheet that takes the photo and names the drink (recent picks, the full menu, or the user's own name),
/// then notes it. Photos are optional; quantities can be checked before saving.
struct LogContainer: View {
    let target: Router.LogTarget
    @Environment(AppModel.self) private var model
    @Environment(Router.self) private var router
    @Environment(\.dismiss) private var dismiss
    @Environment(\.requestReview) private var requestReview
    @State private var recipeID: String?
    @State private var name = ""
    @State private var draft = LogDraft()
    /// The sheet is drawn once the draft is filled in, so it remembers what it opened with.
    @State private var loaded = false
    @State private var browsing = false
    @State private var editingMeasures = false
    @State private var capturing = false
    @State private var choosingPhoto = false
    @State private var saveFailed = false
    @State private var photoItem: PhotosPickerItem?
    /// The photo being prepared. A newer one cancels it, so the last photo chosen is the one that stays.
    @State private var photoTask: Task<Void, Never>?
    private var loadingPhoto: Bool { photoTask != nil }

    private var recipe: Recipe? { draft.snapshot?.recipe ?? recipeID.flatMap(model.catalog.recipe) }

    private var isChoosingDrink: Bool { target.recipeID == nil && target.editing == nil }

    /// Recently logged drinks first, then tonight's makeable ones, without repeats.
    private var recent: [Recipe] {
        guard isChoosingDrink else { return [] }
        var seen = Set<String>()
        let logged = model.logs.compactMap { $0.recipeID.flatMap(model.catalog.recipe) }
        let ready = model.menu.ready.map(\.recipe)
        return (logged + ready).filter { seen.insert($0.id).inserted }.prefix(6).map { $0 }
    }

    /// What 尝一口 changed from the drink as it was opened.
    private var tweaks: [String] {
        guard let base = target.beforeTasting, let made = draft.snapshot else { return [] }
        return LogSheet.tweaks(from: base, to: made, catalog: model.catalog)
    }

    var body: some View {
        NavigationStack {
            if loaded {
                LogSheet(
                    model: .init(recipe: recipe, recent: recent, suggestedTags: LogDraft.suggestedTags(adjusted: !tweaks.isEmpty), isEditing: target.editing != nil, isLoadingPhoto: loadingPhoto, tweaks: tweaks),
                    name: $name,
                    draft: $draft,
                    actions: .init(
                        save: save,
                        cancel: { dismiss() },
                        takePhoto: CameraPicker.isAvailable ? { capturing = true } : nil,
                        choosePhoto: { choosingPhoto = true },
                        removePhoto: {
                            photoTask?.cancel()
                            photoTask = nil
                            draft.photo = nil
                        },
                        choose: { recipeID = $0?.id; draft.snapshot = $0.map { model.snapshot(of: $0) } },
                        // The drink stays open to choose only when logging from the journal.
                        browse: isChoosingDrink ? { browsing = true } : nil,
                        editMeasures: target.editing == nil ? { editingMeasures = true } : nil
                    )
                )
                .toolbarBackground(.hidden, for: .navigationBar)
            }
        }
        .localizedInterface()
        .presentationBackground { PaperBackground() }
        .fullScreenCover(isPresented: $capturing) {
            CameraPicker(onImage: { image in
                capturing = false
                preparePhoto { image.journalJPEG() }
            }, onCancel: { capturing = false })
            .ignoresSafeArea()
        }
        .photosPicker(isPresented: $choosingPhoto, selection: $photoItem, matching: .images)
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            photoItem = nil
            preparePhoto {
                guard let data = try? await item.loadTransferable(type: Data.self) else { return nil }
                return UIImage(data: data)?.journalJPEG()
            }
        }
        .sheet(isPresented: $editingMeasures) {
            if let snapshot = draft.snapshot {
                MeasureContainer(snapshot: snapshot, purpose: .log, pantry: model.pantry) { draft.snapshot = $0; editingMeasures = false }
            }
        }
        .sheet(isPresented: $browsing) {
            LogMenuPicker { picked in
                recipeID = picked.id
                draft.snapshot = model.snapshot(of: picked)
                browsing = false
            }
        }
        .alert(L10n.tr("这次没能保存，请重试。刚才填写的内容还在。"), isPresented: $saveFailed) {
            Button(L10n.tr("好的"), role: .cancel) {}
        }
        .onAppear(perform: load)
        .onDisappear { photoTask?.cancel() }
    }

    private func load() {
        guard !loaded else { return }
        recipeID = target.recipeID
        if let id = target.editing, let entry = model.logs.first(where: { $0.id == id }) {
            draft = LogDraft(rating: entry.rating, note: entry.note, tags: entry.storedTags, date: entry.date, photo: model.fullPhoto(for: id), snapshot: entry.snapshot)
            // A drink that has since left the catalog keeps its own name so the entry can still be saved.
            recipeID = entry.recipeID.flatMap { model.catalog.recipe($0) != nil ? $0 : nil }
            if recipeID == nil { name = entry.title }
        }
        if target.editing == nil {
            draft.snapshot = target.snapshot
            // Already answered over the glass, and not asked again.
            draft.tags = [target.verdict?.tag.stored].compactMap { $0 }
            if let entry = recipe.flatMap({ model.awaitsWords($0, at: draft.date) }) { draft.date = entry.date }
        }
        loaded = true
    }

    /// Decoding and shrinking a 48 MP photo takes a moment; it happens off the main thread while the sheet shows progress.
    private func preparePhoto(_ make: @escaping @Sendable () async -> Data?) {
        photoTask?.cancel()
        photoTask = Task { @MainActor in
            let data = await Task.detached(priority: .userInitiated, operation: make).value
            guard !Task.isCancelled else { return }
            if let data { draft.photo = data }
            photoTask = nil
        }
    }

    private func save() {
        guard !loadingPhoto else { return }
        let title = recipe?.name ?? name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        // When selected, keeping this ratio and logging it succeed together; a failure keeps this sheet's draft.
        let version: Recipe?
        if draft.keepsTweaks, !tweaks.isEmpty, let base = target.beforeTasting, let made = draft.snapshot {
            version = made.recipe.personalVersion(basedOn: base.recipe.versionName)
        } else { version = nil }
        // One tap may have written this glass down already. It is noted there, not a second time.
        let entry = target.editing ?? recipe.flatMap { model.awaitsWords($0, at: draft.date) }?.id
        let day = Day(draft.date), before = model.month(day.year, day.month)
        let result = model.saveLog(recipe, title: title, draft: draft, editing: entry, keeping: version)
        guard result.saved else { saveFailed = true; return }
        InkFeedback.saved()
        if target.editing == nil { router.keep(.init(title: title, before: before, after: model.month(day.year, day.month))) }
        dismiss()
        if target.editing == nil, ReviewPrompt.shouldAsk(rating: draft.rating, entries: model.logs.count) {
            UserDefaults.standard.set(true, forKey: ReviewPrompt.askedKey)
            let ask = requestReview
            // Once the sheet has gone, over the journal rather than over a sheet sliding away.
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(0.8))
                ask()
            }
        }
    }
}

/// The whole menu with search, for picking which drink to log.
private struct LogMenuPicker: View {
    let choose: (Recipe) -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.inkTheme) private var theme
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var letter: Feedback.Letter?

    var body: some View {
        NavigationStack {
            DrinkPickerScreen(model: model.menuPage, query: $query, reportMissing: { letter = Feedback.missing($0) }, open: choose)
                .navigationTitle(L10n.tr("选一杯"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbarBackground(.hidden, for: .navigationBar)
                .sheetCloseButton { dismiss() }
                .feedback($letter)
        }
        .localizedInterface()
        .tint(theme.ink)
        .presentationBackground { PaperBackground() }
    }
}
