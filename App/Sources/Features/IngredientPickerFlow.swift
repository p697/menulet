import Catalog
import Engine
import Ink
import PhotosUI
import OSLog
import Scan
import Screens
import SwiftUI

/// A brand read by a scan, waiting for the picker's 放进酒柜 to be filed under its ingredient.
struct ReadBottle: Hashable {
    let ingredient: IngredientID
    let brand: String
}

/// The ingredient picker with its side doors: label scanning, bringing a cabinet over from another app, and custom
/// ingredients. The caller presents it in a `NavigationStack` and decides what happens on confirm. What the side doors
/// find is only circled here, with any brands read in `bottles`; nothing is stored before the caller's confirm, and
/// nothing they find takes anything away.
struct IngredientPickerFlow: View {
    let model: IngredientPickerScreen.Model
    @Binding var selection: Set<IngredientID>
    @Binding var bottles: [ReadBottle]
    let cancel: () -> Void
    let done: () -> Void

    @Environment(AppModel.self) private var app
    @State private var capturing = false
    @State private var choosingPhoto = false
    @State private var photoItem: PhotosPickerItem?
    @State private var review: ScanReview?
    @State private var retaking = false
    @State private var listImport: ListImport?
    @State private var customDraft: CustomIngredientDraft?
    @State private var letter: Feedback.Letter?

    var body: some View {
        IngredientPickerScreen(
            model: model,
            selection: $selection,
            preview: { ids in app.readyCount(owning: ids) },
            actions: pickerActions
        )
        .feedback($letter)
        .fullScreenCover(isPresented: $capturing) {
            CameraPicker(onImage: { image in
                capturing = false
                read { image.uprightCGImage }
            }, onCancel: { capturing = false })
            .ignoresSafeArea()
        }
        .photosPicker(isPresented: $choosingPhoto, selection: $photoItem, matching: .images)
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            Task { @MainActor in
                if let data = try? await item.loadTransferable(type: Data.self) { read { UIImage(data: data)?.uprightCGImage } }
                photoItem = nil
            }
        }
        .sheet(item: scanPresentation, onDismiss: didDismissScan) { current in
            ScanReviewSheet(review: current, confirm: keep, retake: retake, readAgain: { recognize(in: current) })
        }
        .sheet(item: $listImport) { current in
            ImportSheet(review: current, confirm: keep, readScreenshots: { read($0, into: current) },
                        readText: { read(PastedList.lines(in: $0), into: current) })
        }
        .sheet(item: Binding(get: { customDraft.map { CustomDraftBox(draft: $0) } }, set: { customDraft = $0?.draft })) { _ in
            CustomIngredientSheet(draft: Binding(get: { customDraft ?? .init() }, set: { customDraft = $0 }),
                                  useExisting: { id in
                                      selection.insert(id)
                                      customDraft = nil
                                  }) { draft in
                if let draft {
                    let id = app.addCustomIngredient(name: draft.trimmedName, kind: draft.kind, parent: draft.parent, abv: draft.alcoholByVolume)
                    selection.insert(id)
                    InkFeedback.saved()
                }
                customDraft = nil
            }
        }
    }

    private var pickerActions: IngredientPickerScreen.Actions {
        let cameraAction: (() -> Void)?
        if CameraPicker.isAvailable {
            cameraAction = { takePhoto() }
        } else {
            cameraAction = nil
        }
        return .init(
            done: done,
            takePhoto: cameraAction,
            choosePhoto: choosePhoto,
            custom: { name in customDraft = CustomIngredientDraft(suggesting: name, catalog: app.catalog) },
            cancel: cancel,
            reportMissing: { letter = Feedback.missing($0) },
            importBar: { listImport = ListImport() },
            importList: { text in
                let current = ListImport()
                listImport = current
                read(PastedList.lines(in: text), into: current)
            }
        )
    }

    private func retake() {
        // Present the camera after this review has finished dismissing.
        retaking = true
        scanPresentation.wrappedValue = nil
    }

    private func didDismissScan() {
        guard retaking else { return }
        retaking = false
        takePhoto()
    }

    /// SwiftUI may briefly disappear/reappear the nested sheet as PhotosPicker dismisses.
    /// Only an actual dismissal or replacement owns cancellation, not a view lifecycle callback.
    private var scanPresentation: Binding<ScanReview?> {
        Binding(get: { review }, set: { next in
            if review?.id != next?.id { review?.stop() }
            review = next
        })
    }

    /// Retaking uses the camera when available and otherwise lets the user choose another photo.
    private func takePhoto() {
        if CameraPicker.isAvailable { capturing = true } else { choosePhoto() }
    }

    private func choosePhoto() {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-ui-testing"),
           let raw = ProcessInfo.processInfo.environment["MENULET_UI_SCAN_PHOTO"], let data = Data(base64Encoded: raw) {
            read { UIImage(data: data)?.uprightCGImage }
            return
        }
        #endif
        choosingPhoto = true
    }

    /// Opens the review at once, reading the photo meanwhile; decoding happens off the main thread.
    private func read(_ decode: @escaping @Sendable () -> CGImage?) {
        let current = ScanReview()
        ScanDiagnostics.record("photo_decode_started id=\(current.id)")
        scanPresentation.wrappedValue = current
        current.decoding.start(timeout: .seconds(15), operation: {
            try await Task.detached(priority: .userInitiated) {
                guard let image = decode() else { throw URLError(.cannotDecodeContentData) }
                return (image, UIImage(cgImage: image).preparingThumbnail(of: CGSize(width: 720, height: 720)))
            }.value
        }) { result in
            switch result {
            case .success(let (image, thumbnail)):
                ScanDiagnostics.record("photo_decode_completed id=\(current.id)")
                current.image = image
                current.photo = thumbnail.map { Image(uiImage: $0) }
                recognize(in: current)
            case .failure:
                current.errorMessage = L10n.tr("这张图片无法读取，请换一张。")
                current.isScanning = false
            }
        }
    }

    /// The deadline covers device validation, uploading and the model response.
    private func recognize(in review: ScanReview) {
        guard let image = review.image else { return }
        review.stop()
        review.isScanning = true
        review.candidates = []
        review.note = nil
        review.errorMessage = nil
        review.canRetry = true
        let catalog = app.catalog
        ScanDiagnostics.record("scan_started id=\(review.id)")
        ScanReview.logger.info("scan_started mode=cloud")
        review.cloud.start(timeout: .seconds(60), operation: {
            try await CloudBottleScanner.recognize(image) { stage in
                await MainActor.run {
                    switch stage {
                    case .preparing: review.scanningTitle = L10n.tr("正在准备照片")
                    case .verifying: review.scanningTitle = L10n.tr("正在连接识别服务")
                    case .recognizing: review.scanningTitle = L10n.tr("正在读酒标")
                    }
                }
            }
        }) { result in
            switch result {
            case .success(let reading):
                review.match(reading, catalog: catalog, alreadyOwned: holds)
            case .failure(let error):
                ScanDiagnostics.record("scan_failed id=\(review.id) type=\(String(describing: type(of: error)))")
                ScanReview.logger.error("scan_failed mode=cloud error=\(String(describing: type(of: error)), privacy: .public)")
                review.errorMessage = error is ScanTask<CloudRecognition>.Failure
                    ? L10n.tr("识别超时，请检查网络后重试。")
                    : CloudVisionError.message(for: error)
                review.canRetry = (error as? CloudVisionError) != .deviceUnsupported
                review.isScanning = false
            }
        }
    }

    /// A bottle read by the matcher, for review. `isList` keys it by bottle, since a list may hold two gins, and marks
    /// what was only read as far as its kind.
    private func candidate(for match: LabelMatch, isList: Bool = false) -> ScanCandidate? {
        guard let ingredient = app.catalog[match.ingredient] else { return nil }
        // A brand that is only the ingredient's name (Campari) says nothing more.
        let brand = match.product.map(\.brand).flatMap { $0 == ingredient.name ? nil : $0 }
        return ScanCandidate(id: isList ? match.ingredient.rawValue + "|" + (match.product?.id ?? "") : nil, ingredient: ingredient,
                             brand: brand, evidence: match.evidence, alreadyOwned: holds(match.ingredient, brand: brand),
                             needsReview: isList && !match.isConfident)
    }

    /// Reads screenshots of another app's cabinet on the phone, two at a time, the first shown meanwhile.
    private func read(_ items: [PhotosPickerItem], into review: ListImport) {
        review.stop()
        review.stage = .reading
        review.photo = nil
        review.task = Task { @MainActor in
            let pages = await withTaskGroup(of: (Int, [String]).self) { group in
                var pages = [[String]](repeating: [], count: items.count)
                var next = 0
                // Each holds a full-size screenshot while it is read.
                func readNext() {
                    let index = next, showing = index == 0 ? review : nil
                    group.addTask { (index, await Self.lines(in: items[index], showing: showing)) }
                    next += 1
                }
                while next < min(2, items.count) { readNext() }
                while let (index, lines) = await group.next() {
                    pages[index] = lines
                    if next < items.count { readNext() }
                }
                return pages
            }
            guard !Task.isCancelled else { return }
            await match(pages.flatMap { $0 }, into: review)
        }
    }

    /// Reads list lines, such as pasted text.
    private func read(_ lines: [String], into review: ListImport) {
        review.stop()
        review.stage = .reading
        review.task = Task { @MainActor in await match(lines, into: review) }
    }

    private func match(_ lines: [String], into review: ListImport) async {
        let catalog = app.catalog
        let reading = await Task.detached(priority: .userInitiated) { LabelMatcher(catalog: catalog).matchList(lines) }.value
        guard !Task.isCancelled else { return }
        review.candidates = reading.matches.compactMap { candidate(for: $0, isList: true) }
        review.unread = reading.unread
        review.stage = .done
    }

    /// The text lines on one screenshot, top to bottom; `showing` gets a small copy of it for the viewfinder first.
    nonisolated private static func lines(in item: PhotosPickerItem, showing review: ListImport?) async -> [String] {
        guard let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) else { return [] }
        if let review {
            let thumbnail = image.preparingThumbnail(of: CGSize(width: 420, height: 420))
            await MainActor.run { review.photo = thumbnail.map { Image(uiImage: $0) } }
        }
        guard let upright = image.uprightCGImage else { return [] }
        return (try? await LabelScanner().recognizeText(in: upright).map(\.text)) ?? []
    }

    /// Whether the picker already holds this bottle: its ingredient circled, and no brand or one already filed under it.
    private func holds(_ id: IngredientID, brand: String?) -> Bool {
        guard selection.contains(id) else { return false }
        guard let brand, !brand.isEmpty else { return true }
        let filed = app.bottles(for: id).map(\.brand) + bottles.filter { $0.ingredient == id }.map(\.brand)
        return filed.contains { $0.localizedCaseInsensitiveCompare(brand) == .orderedSame }
    }

    /// Circles what the review kept and notes the brands read for them.
    private func keep(_ chosen: [ScanCandidate]) {
        for candidate in chosen {
            guard let id = candidate.ingredient?.id else { continue }
            selection.insert(id)
            if let brand = candidate.brand, !holds(id, brand: brand) { bottles.append(ReadBottle(ingredient: id, brand: brand)) }
        }
        if !chosen.isEmpty { InkFeedback.saved() }
    }
}

/// One photo being read and reviewed. It keeps the photo, so it can be read again the other way.
@MainActor
@Observable
final class ScanReview: Identifiable {
    let id = UUID()
    var isScanning = true
    var candidates: [ScanCandidate] = []
    /// A successful model response can still explain unreadable or absent bottles.
    var note: String?
    var errorMessage: String?
    var scanningTitle = L10n.tr("正在准备照片")
    var canRetry = true
    /// For the viewfinder.
    var photo: Image?
    @ObservationIgnored var image: CGImage?
    static let logger = Logger(subsystem: "com.ziweiliu.xiaojiudan", category: "BottleScan")
    @ObservationIgnored let decoding = ScanTask<(CGImage, UIImage?)>()
    @ObservationIgnored let cloud = ScanTask<CloudRecognition>()
    @ObservationIgnored private(set) var mapping: Task<Void, Never>?

    /// The network deadline has ended. Only check the current cabinet once matching returns to the UI thread.
    func match(_ reading: CloudRecognition, catalog: Catalog, alreadyOwned: @escaping (IngredientID, String?) -> Bool) {
        ScanDiagnostics.record("mapping_started id=\(id)")
        mapping = Task {
            guard !Task.isCancelled else { return }
            let matches = await reading.matchedBottles(in: catalog)
            guard !Task.isCancelled else { return }
            let explanation = reading.note.trimmingCharacters(in: .whitespacesAndNewlines)
            note = explanation.isEmpty ? nil : explanation
            candidates = matches.enumerated().map { index, match in
                ScanCandidate(observation: match.observation, index: index, ingredient: match.ingredient, alreadyOwned: alreadyOwned)
            }
            isScanning = false
            mapping = nil
            ScanDiagnostics.record("scan_completed id=\(id) count=\(reading.bottles.count)")
            Self.logger.info("scan_completed mode=cloud count=\(reading.bottles.count)")
        }
    }

    func stop() {
        ScanDiagnostics.record("scan_stop id=\(id) scanning=\(isScanning)")
        decoding.cancel()
        cloud.cancel()
        mapping?.cancel()
        mapping = nil
    }
}

private struct ScanReviewSheet: View {
    let review: ScanReview
    let confirm: ([ScanCandidate]) -> Void
    let retake: () -> Void
    /// Retries the same photo after a failure.
    let readAgain: () -> Void
    @State private var picking: IngredientChoice?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScanReviewScreen(
                model: .init(candidates: review.candidates, isScanning: review.isScanning, photo: review.photo, note: review.note,
                             canRetry: review.image != nil && review.canRetry, canRetake: review.canRetry,
                             errorMessage: review.errorMessage, scanningTitle: review.scanningTitle),
                actions: .init(
                    confirm: { chosen in
                        confirm(chosen)
                        dismiss()
                    },
                    retake: retake,
                    addManually: { dismiss() },
                    cancel: { dismiss() },
                    pickIngredient: { candidate, done in picking = IngredientChoice(query: candidate.brand ?? "", done: done) },
                    retry: readAgain
                )
            )
            .toolbarBackground(.hidden, for: .navigationBar)
        }
        .localizedInterface()
        .presentationBackground { PaperBackground() }
        // Appearance is diagnostic only: the presentation binding owns cancellation.
        .onAppear { ScanDiagnostics.record("review_appeared id=\(review.id) scanning=\(review.isScanning)") }
        .onChange(of: review.isScanning) { _, value in ScanDiagnostics.record("review_state id=\(review.id) scanning=\(value)") }
        .onDisappear { ScanDiagnostics.record("review_disappeared id=\(review.id)") }
        .sheet(item: $picking) { choice in
            RecipeIngredientPicker(initialQuery: choice.query) { ingredient in
                choice.done(ingredient)
                picking = nil
            }
        }
    }
}

/// Another app's cabinet being read and reviewed.
@MainActor
@Observable
final class ListImport: Identifiable {
    let id = UUID()
    var stage = ImportReviewScreen.Stage.start
    var candidates: [ScanCandidate] = []
    var unread: [String] = []
    /// The first screenshot, for the viewfinder.
    var photo: Image?
    @ObservationIgnored var task: Task<Void, Never>?

    func stop() {
        task?.cancel()
        task = nil
    }
}

private struct ImportSheet: View {
    let review: ListImport
    let confirm: ([ScanCandidate]) -> Void
    let readScreenshots: ([PhotosPickerItem]) -> Void
    let readText: (String) -> Void
    @State private var choosing = false
    @State private var items: [PhotosPickerItem] = []
    @State private var picking: IngredientChoice?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ImportReviewScreen(
                model: .init(stage: review.stage, photo: review.photo, candidates: review.candidates, unread: review.unread),
                actions: .init(
                    chooseScreenshots: { choosing = true },
                    // Reading the clipboard is the system's to allow; nothing on it reads as nothing found.
                    paste: { readText(UIPasteboard.general.string ?? "") },
                    confirm: { chosen in
                        confirm(chosen)
                        dismiss()
                    },
                    pickIngredient: { line, done in picking = IngredientChoice(query: line, done: done) },
                    cancel: { dismiss() }
                )
            )
            .toolbarBackground(.hidden, for: .navigationBar)
        }
        .localizedInterface()
        .presentationBackground { PaperBackground() }
        .onDisappear { review.stop() }
        .photosPicker(isPresented: $choosing, selection: $items, maxSelectionCount: 10, selectionBehavior: .ordered, matching: .images)
        .onChange(of: items) { _, chosen in
            guard !chosen.isEmpty else { return }
            readScreenshots(chosen)
            items = []
        }
        .sheet(item: $picking) { choice in
            RecipeIngredientPicker(initialQuery: choice.query) { ingredient in
                choice.done(ingredient)
                picking = nil
            }
        }
    }
}

/// A pending "which ingredient is this?", with what to search for first.
struct IngredientChoice: Identifiable {
    let id = UUID()
    let query: String
    let done: (Ingredient) -> Void
}

private struct CustomDraftBox: Identifiable {
    let draft: CustomIngredientDraft
    var id: String { "custom" }
}

private struct CustomIngredientSheet: View {
    @Binding var draft: CustomIngredientDraft
    let useExisting: (IngredientID) -> Void
    let finish: (CustomIngredientDraft?) -> Void
    @Environment(AppModel.self) private var app

    var body: some View {
        NavigationStack {
            CustomIngredientScreen(
                model: .init(catalog: app.catalog),
                draft: $draft,
                actions: .init(
                    save: { finish(draft.isValid ? draft : nil) },
                    cancel: { finish(nil) },
                    useExisting: { id in useExisting(id) }
                )
            )
            .toolbarBackground(.hidden, for: .navigationBar)
        }
        .localizedInterface()
        .presentationBackground { PaperBackground() }
    }
}

struct AddIngredientsContainer: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var initial: Set<IngredientID> = []
    @State private var selection: Set<IngredientID> = []
    @State private var bottles: [ReadBottle] = []
    @State private var loaded = false

    var body: some View {
        // A cabinet just starting out is offered sets to circle in one tap.
        let isStarting = (loaded ? initial : app.pantry.owned).count < 5
        NavigationStack {
            IngredientPickerFlow(
                model: .init(title: L10n.tr("添加到酒柜"),
                             groups: PickerGroup.defaultGroups(catalog: app.catalog), catalog: app.catalog, confirmTitle: L10n.tr("放进酒柜"),
                             emptyConfirmTitle: initial.isEmpty ? nil : L10n.tr("清空酒柜"),
                             emptyConfirmationMessage: initial.isEmpty ? nil : L10n.tr("酒柜里的 {0} 样都会拿掉。", initial.count),
                             presets: isStarting ? PickerPreset.defaults(catalog: app.catalog) : []),
                selection: $selection,
                bottles: $bottles,
                cancel: { dismiss() },
                done: save
            )
            .toolbarBackground(.hidden, for: .navigationBar)
        }
        .localizedInterface()
        .presentationBackground { PaperBackground() }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            initial = app.pantry.owned
            selection = initial
        }
    }

    /// Stores the edit, and files the brands read: a new ingredient takes its first brand along, every other brand
    /// becomes a bottle of its own. Only what is still circled.
    private func save() {
        var first: [IngredientID: String] = [:]
        var more: [ReadBottle] = []
        for bottle in bottles where selection.contains(bottle.ingredient) {
            if initial.contains(bottle.ingredient) || first[bottle.ingredient] != nil { more.append(bottle) } else { first[bottle.ingredient] = bottle.brand }
        }
        app.applyCabinetEdit(from: initial, to: selection, brands: first)
        for bottle in more { app.addBottle(bottle.ingredient, brand: bottle.brand) }
        InkFeedback.saved()
        dismiss()
    }
}
