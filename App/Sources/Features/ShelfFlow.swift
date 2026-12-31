import Catalog
import Engine
import Ink
import OSLog
import PhotosUI
import Scan
import Screens
import SwiftUI

/// One photo of the shelf at home, being read. What it recognizes goes straight onto the shelf, where a wrong one is a tap
/// away from leaving again; only what it could not settle is asked about.
@MainActor
@Observable
final class ShelfScan: Identifiable {
    let id = UUID()
    private(set) var stage = ShelfPhoto.Stage.reading(L10n.tr("正在准备照片"))
    private(set) var picture: Image?
    private(set) var fresh: [IngredientID] = []
    private(set) var known: [IngredientID] = []
    /// Bottles still to be asked about, first in line first.
    private(set) var unsettled: [Unsettled] = []

    struct Unsettled: Identifiable, Hashable {
        let id: String
        let label: String
        let guess: IngredientID?
    }

    @ObservationIgnored private var image: CGImage?
    @ObservationIgnored private let decoding = ScanTask<(CGImage, UIImage?)>()
    @ObservationIgnored private let cloud = ScanTask<CloudRecognition>()
    @ObservationIgnored private(set) var mapping: Task<Void, Never>?
    @ObservationIgnored private let model: AppModel
    private static let logger = Logger(subsystem: "com.ziweiliu.xiaojiudan", category: "BottleScan")

    init(_ model: AppModel) { self.model = model }

    /// Decodes off the main thread, then reads.
    func read(_ decode: @escaping @Sendable () -> CGImage?) {
        ScanDiagnostics.record("photo_decode_started id=\(id)")
        decoding.start(timeout: .seconds(15), operation: {
            try await Task.detached(priority: .userInitiated) {
                guard let image = decode() else { throw URLError(.cannotDecodeContentData) }
                return (image, UIImage(cgImage: image).preparingThumbnail(of: CGSize(width: 900, height: 900 * CGFloat(image.height) / CGFloat(max(image.width, 1)))))
            }.value
        }) { [self] result in
            switch result {
            case .success(let (image, thumbnail)):
                self.image = image
                picture = thumbnail.map { Image(uiImage: $0) }
                recognize()
            case .failure:
                stage = .failed(L10n.tr("这张图片无法读取，请换一张。"), canRetry: false)
            }
        }
    }

    /// The deadline covers device validation, uploading and the model response.
    func recognize() {
        guard let image else { return }
        cloud.cancel()
        mapping?.cancel()
        stage = .reading(L10n.tr("正在准备照片"))
        ScanDiagnostics.record("scan_started id=\(id)")
        cloud.start(timeout: .seconds(60), operation: { [self] in
            try await CloudBottleScanner.recognize(image) { step in
                await MainActor.run {
                    let words = switch step {
                    case .preparing: L10n.tr("正在准备照片")
                    case .verifying: L10n.tr("正在连接识别服务")
                    case .recognizing: L10n.tr("正在读酒标")
                    }
                    self.stage = .reading(words)
                }
            }
        }) { [self] result in
            switch result {
            case .success(let reading): match(reading)
            case .failure(let error):
                ScanDiagnostics.record("scan_failed id=\(id) type=\(String(describing: type(of: error)))")
                Self.logger.error("scan_failed mode=cloud error=\(String(describing: type(of: error)), privacy: .public)")
                let message = error is ScanTask<CloudRecognition>.Failure ? L10n.tr("识别超时，请检查网络后重试。") : CloudVisionError.message(for: error)
                stage = .failed(message, canRetry: (error as? CloudVisionError) != .deviceUnsupported)
            }
        }
    }

    /// A photo put away while its bottles are still being matched adds nothing.
    func match(_ reading: CloudRecognition) {
        mapping = Task {
            let matches = await reading.matchedBottles(in: model.catalog)
            guard !Task.isCancelled else { return }
            settle(matches)
        }
    }

    /// Sure readings go on the shelf together, in one write; the rest wait to be asked about.
    func settle(_ matches: [(observation: BottleObservation, ingredient: Ingredient?)]) {
        let owned = model.pantry.owned
        var brands: [IngredientID: String] = [:]
        var more: [(IngredientID, String)] = []
        for (index, match) in matches.enumerated() {
            let read = [match.observation.brand, match.observation.product].filter { !$0.isEmpty }.joined(separator: " ")
            let label = match.observation.displayName.flatMap { $0.isEmpty ? nil : $0 } ?? read
            guard let ingredient = match.ingredient, !match.observation.needsReview else {
                unsettled.append(Unsettled(id: "\(id)-\(index)", label: label, guess: match.ingredient?.id))
                continue
            }
            let bottle = ingredient.id, brand = label == ingredient.name ? "" : label
            if owned.contains(bottle) {
                if !known.contains(bottle) { known.append(bottle) }
            } else if fresh.contains(bottle) {
                if !brand.isEmpty { more.append((bottle, brand)) }
            } else {
                fresh.append(bottle)
                if !brand.isEmpty { brands[bottle] = brand }
            }
        }
        if !fresh.isEmpty { model.add(fresh, brands: brands) }
        for (bottle, brand) in more { model.addBottle(bottle, brand: brand) }
        stage = .found
        ScanDiagnostics.record("scan_completed id=\(id) count=\(matches.count)")
    }

    /// Nil skips the bottle.
    func answer(_ ingredient: Ingredient?) {
        guard !unsettled.isEmpty else { return }
        let asked = unsettled.removeFirst()
        guard let ingredient else { return }
        if model.pantry.owned.contains(ingredient.id) {
            if !fresh.contains(ingredient.id), !known.contains(ingredient.id) { known.append(ingredient.id) }
        } else {
            model.add([ingredient.id], brands: asked.label.isEmpty || asked.label == ingredient.name ? [:] : [ingredient.id: asked.label])
            fresh.append(ingredient.id)
        }
    }

    /// What this picture put on the shelf comes off without a question.
    func undo(_ id: IngredientID) -> Bool {
        guard fresh.contains(id), model.pantry.owned.contains(id) else { return false }
        model.remove([id])
        return true
    }

    func stop() {
        decoding.cancel()
        cloud.cancel()
        mapping?.cancel()
        mapping = nil
    }

    var shown: ShelfPhoto {
        let catalog = model.catalog
        return ShelfPhoto(id: id, stage: stage, picture: picture, fresh: fresh.compactMap { catalog[$0] }, known: known.compactMap { catalog[$0] },
                          question: unsettled.first.map { .init(id: $0.id, label: $0.label, guess: $0.guess.flatMap { catalog[$0] }) })
    }
}

/// The shelf's side doors: the camera, the photo library, a list from another app, and things no pan is mixed for.
struct ShelfFlow: ViewModifier {
    @Binding var scan: ShelfScan?
    @Binding var door: Door?
    @Binding var removing: CabinetEntry?
    @Environment(AppModel.self) private var app
    @State private var capturing = false
    @State private var choosing = false
    @State private var item: PhotosPickerItem?
    @State private var listImport: ListImport?
    @State private var draft: CustomIngredientDraft?
    @State private var looking: IngredientChoice?

    enum Door: Equatable { case camera, library, list, custom(String), identify(String) }

    func body(content: Content) -> some View {
        content
            .confirmBottleRemoval($removing)
            .onChange(of: door) { _, opened in
                guard let opened else { return }
                door = nil
                open(opened)
            }
            .fullScreenCover(isPresented: $capturing) {
                CameraPicker(onImage: { image in
                    capturing = false
                    begin { image.uprightCGImage }
                }, onCancel: { capturing = false })
                .ignoresSafeArea()
            }
            .photosPicker(isPresented: $choosing, selection: $item, matching: .images)
            .onChange(of: item) { _, chosen in
                guard let chosen else { return }
                Task { @MainActor in
                    if let data = try? await chosen.loadTransferable(type: Data.self) { begin { UIImage(data: data)?.uprightCGImage } }
                    item = nil
                }
            }
            .sheet(item: $listImport) { current in ListImportSheet(review: current) }
            .sheet(item: Binding(get: { draft.map { CustomDraftBox(draft: $0) } }, set: { draft = $0?.draft })) { _ in custom }
            .sheet(item: $looking) { choice in
                RecipeIngredientPicker(initialQuery: choice.query) { ingredient in
                    choice.done(ingredient)
                    looking = nil
                }
            }
    }

    private func open(_ door: Door) {
        switch door {
        case .camera: capturing = true
        case .library:
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("-ui-testing"),
               let raw = ProcessInfo.processInfo.environment["MENULET_UI_SCAN_PHOTO"], let data = Data(base64Encoded: raw) {
                begin { UIImage(data: data)?.uprightCGImage }
                return
            }
            #endif
            choosing = true
        case .list: listImport = ListImport()
        case .custom(let name): draft = CustomIngredientDraft(suggesting: name, catalog: app.catalog)
        case .identify(let label): looking = IngredientChoice(query: label) { scan?.answer($0) }
        }
    }

    private func begin(_ decode: @escaping @Sendable () -> CGImage?) {
        scan?.stop()
        let next = ShelfScan(app)
        scan = next
        next.read(decode)
    }

    private var custom: some View {
        CustomIngredientSheet(draft: Binding(get: { draft ?? .init() }, set: { draft = $0 }), useExisting: { id in
            app.add([id], purchased: false)
            draft = nil
        }) { finished in
            if let finished {
                let id = app.addCustomIngredient(name: finished.trimmedName, kind: finished.kind, parent: finished.parent, abv: finished.alcoholByVolume)
                app.add([id], purchased: false)
                InkFeedback.saved()
            }
            draft = nil
        }
    }
}

extension ShelfActions {
    /// The shelf as the colour card's pages use it.
    @MainActor
    init(_ model: AppModel, scan: Binding<ShelfScan?>, door: Binding<ShelfFlow.Door?>, removing: Binding<CabinetEntry?>) {
        self.init()
        toggle = { ingredient in
            if scan.wrappedValue?.undo(ingredient.id) == true { return }
            model.togglePan(ingredient) { removing.wrappedValue = $0 }
        }
        stock = { model.add($0, purchased: false) }
        unstock = { ids in model.remove(ids.filter { id in model.cabinet.first { $0.id == id }?.isPlain == true }) }
        takePhoto = CameraPicker.isAvailable ? { door.wrappedValue = .camera } : nil
        choosePhoto = { door.wrappedValue = .library }
        bringList = { door.wrappedValue = .list }
        custom = { door.wrappedValue = .custom($0) }
        retryPhoto = { scan.wrappedValue?.recognize() }
        closePhoto = {
            scan.wrappedValue?.stop()
            scan.wrappedValue = nil
        }
        answer = { scan.wrappedValue?.answer($0) }
        identify = { door.wrappedValue = .identify(scan.wrappedValue?.unsettled.first?.label ?? "") }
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

private struct ListImportSheet: View {
    let review: ListImport
    @Environment(AppModel.self) private var app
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
                    paste: { read(PastedList.lines(in: UIPasteboard.general.string ?? "")) },
                    confirm: { chosen in
                        keep(chosen)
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
            read(chosen)
            items = []
        }
        .sheet(item: $picking) { choice in
            RecipeIngredientPicker(initialQuery: choice.query) { ingredient in
                choice.done(ingredient)
                picking = nil
            }
        }
    }

    /// A new ingredient takes its first brand along; every other brand becomes a bottle of its own.
    private func keep(_ chosen: [ScanCandidate]) {
        guard !chosen.isEmpty else { return }
        let owned = app.pantry.owned
        var first: [IngredientID: String] = [:], ids: [IngredientID] = [], more: [(IngredientID, String)] = []
        for candidate in chosen {
            guard let id = candidate.ingredient?.id else { continue }
            let brand = candidate.brand ?? ""
            if owned.contains(id) || ids.contains(id) {
                if !brand.isEmpty { more.append((id, brand)) }
            } else {
                ids.append(id)
                if !brand.isEmpty { first[id] = brand }
            }
        }
        app.add(ids, brands: first)
        for (id, brand) in more { app.addBottle(id, brand: brand) }
        InkFeedback.saved()
    }

    /// Reads screenshots of another app's cabinet on the phone, two at a time, the first shown meanwhile.
    private func read(_ items: [PhotosPickerItem]) {
        let review = review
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
            await match(pages.flatMap { $0 })
        }
    }

    /// Reads list lines, such as pasted text.
    private func read(_ lines: [String]) {
        review.stop()
        review.stage = .reading
        review.task = Task { @MainActor in await match(lines) }
    }

    private func match(_ lines: [String]) async {
        let catalog = app.catalog
        let reading = await Task.detached(priority: .userInitiated) { LabelMatcher(catalog: catalog).matchList(lines) }.value
        guard !Task.isCancelled else { return }
        review.candidates = reading.matches.compactMap(candidate)
        review.unread = reading.unread
        review.stage = .done
    }

    /// Keyed by bottle, since a list may hold two gins; what was only read as far as its kind is marked for a look.
    private func candidate(for match: LabelMatch) -> ScanCandidate? {
        guard let ingredient = app.catalog[match.ingredient] else { return nil }
        // A brand that is only the ingredient's name (Campari) says nothing more.
        let brand = match.product.map(\.brand).flatMap { $0 == ingredient.name ? nil : $0 }
        return ScanCandidate(id: match.ingredient.rawValue + "|" + (match.product?.id ?? ""), ingredient: ingredient, brand: brand,
                             evidence: match.evidence, alreadyOwned: holds(match.ingredient, brand: brand), needsReview: !match.isConfident)
    }

    private func holds(_ id: IngredientID, brand: String?) -> Bool {
        guard app.pantry.owned.contains(id) else { return false }
        guard let brand, !brand.isEmpty else { return true }
        return app.bottles(for: id).contains { $0.brand.localizedCaseInsensitiveCompare(brand) == .orderedSame }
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
