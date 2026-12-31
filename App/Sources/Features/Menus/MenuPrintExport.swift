import Catalog
import Engine
import ImageIO
import Ink
import LinkPresentation
import Photos
import Screens
import SwiftUI
import UIKit

/// A menu, a planned evening and a month share one exporter. It renders the exact document shown when the host
/// tapped share, even while browsing an unsaved style.
struct MenuPrintExport: ViewModifier {
    let menu: DrinkMenu?
    @Binding var exporting: Bool
    @Environment(AppModel.self) private var model
    @Environment(\.inkTheme) private var interfaceTheme
    @State private var exportedCount = 0
    @State private var saved = false
    @State private var sharing = false
    /// Waiting on Plus.
    @State private var wanted: Way?
    @Environment(PlusStore.self) private var plus
    @Binding var showingExports: Bool
    @State private var error: String?
    @State private var files: [URL] = []
    @State private var cover: MenuShareCover?
    @State private var exportTask: Task<Void, Never>?

    /// An evening that is over has its friends' names on it. They are shared too, unless only the menu is wanted.
    private enum Way { case save, share, plain }

    private var pageCount: Int { menu?.artworkPages(in: model.catalog).count ?? 0 }
    func body(content: Content) -> some View {
        content
            .disabled(exporting)
            .overlay(alignment: .top) {
                if exporting {
                    HStack {
                        ProgressView()
                        Text(L10n.tr("正在生成 {0} / {1} 张", exportedCount, pageCount)).font(InkFont.caption(14))
                    }.padding(12).background(interfaceTheme.paper, in: Capsule())
                        .accessibilityIdentifier("menu.export-progress")
                }
            }
            .paperMenu(isPresented: $showingExports) {
                Button { startExport(.save) } label: {
                    Label(saved ? L10n.tr("已保存") : L10n.tr("存到相册"), systemImage: "arrow.down.to.line")
                }.disabled(saved).accessibilityIdentifier("menu.save-image")
                Button { startExport(.share) } label: {
                    Label(L10n.tr("分享"), systemImage: "square.and.arrow.up")
                }.accessibilityIdentifier("menu.share-image")
                if menu?.orders?.isEmpty == false {
                    Button { startExport(.plain) } label: {
                        Label(L10n.tr("只分享酒单"), systemImage: "doc")
                    }.accessibilityIdentifier("menu.share-plain")
                }
            }
            .onChange(of: menu) { saved = false }
            .sheet(isPresented: $sharing, onDismiss: removeFiles) { ActivitySheet(items: shareItems) { sharing = false } }
            .plusSheet($wanted, menu: menu) { startExport($0) }
            .onDisappear { exportTask?.cancel(); if !sharing { removeFiles() } }
            .alert(L10n.tr("暂时没能完成"), isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button(L10n.tr("好"), role: .cancel) {}
            } message: { Text(error ?? "") }
    }

    private var shareItems: [Any] {
        var items: [Any] = files
        if let cover, files.first == cover.file { items[0] = cover }
        return items
    }

    private func renderPage(_ page: Int, menu: DrinkMenu, proofs: [DrinkSpec: Image], scale: CGFloat) -> CGImage? {
        renderShareImage(DrinkMenuArtPage(menu: menu, catalog: model.catalog, page: page)
            .environment(\.preparedDrinks, proofs), theme: menu.selectedPaper.theme,
                         scale: scale, maximumPixels: 32_000_000, minimumScale: 2)
    }

    private func startExport(_ way: Way) {
        guard !exporting, let menu, menu.isValid, !menu.drinks.isEmpty else { return }
        guard PlusAccess.canHandOut(menu, purchased: plus.hasPlus) else { wanted = way; return }
        var plain = menu
        plain.orders = nil
        let document = way == .plain ? plain : menu
        let save = way == .save
        let pages = document.artworkPages(in: model.catalog)
        let pageCount = pages.count
        exporting = true; exportedCount = 0; removeFiles()
        exportTask = Task { @MainActor in
            defer { exporting = false }
            do {
                if save {
                    let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
                    guard status == .authorized || status == .limited else {
                        error = L10n.tr("请在「设置 › 小酒单 › 照片」里允许小酒单添加照片。"); return
                    }
                }
                let directory = FileManager.default.temporaryDirectory.appendingPathComponent("Menulet-" + UUID().uuidString)
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                do {
                    var result: [URL] = []
                    var preview: MenuShareCover?
                    for index in 0..<pageCount {
                        try Task.checkCancellation()
                        let url = directory.appendingPathComponent(String(format: "Menulet-%03d.png", index + 1))
                        let proofs = await AtelierGlass.proofs(for: pages[index].map { $0.snapshot.recipe })
                        await DrinkMenuArtPage.prepare(document, catalog: model.catalog, page: index)
                        try Task.checkCancellation()
                        try autoreleasepool {
                            guard let image = renderPage(index, menu: document, proofs: proofs, scale: 3) else { throw MenuExportError.tooLong }
                            guard let destination = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) else {
                                throw CocoaError(.fileWriteUnknown)
                            }
                            if !save, index == 0 {
                                let paper = document.selectedPaper.theme.paper
                                preview = MenuShareCover(file: url, title: document.displayTitle, page: image, paper: paper)
                            }
                            CGImageDestinationAddImage(destination, image, nil)
                            guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
                        }
                        result.append(url); exportedCount = index + 1
                        await Task.yield()
                    }
                    try Task.checkCancellation()
                    if save {
                        let urls = result
                        let date = Date()
                        try await PHPhotoLibrary.shared().performChanges { @Sendable in
                            for (index, url) in urls.enumerated() {
                                PHAssetChangeRequest.creationRequestForAssetFromImage(atFileURL: url)?
                                    .creationDate = date.addingTimeInterval(Double(index) / 100)
                            }
                        }
                        saved = true; InkFeedback.saved()
                        try? FileManager.default.removeItem(at: directory)
                    } else {
                        files = result
                        cover = preview
                        sharing = true
                    }
                } catch {
                    try? FileManager.default.removeItem(at: directory); throw error
                }
            } catch is CancellationError { removeFiles() }
            catch MenuExportError.tooLong { self.error = L10n.tr("图片太长，请分成更多张，以保留清晰的文字。") }
            catch { self.error = L10n.tr("没能生成酒单图片，请重试。") }
        }
    }
    private enum MenuExportError: Error { case tooLong }
    private func removeFiles() {
        if let file = files.first { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        files = []
        cover = nil
    }
}

/// The share sheet gets the whole first page instead of a crop of the middle.
/// The receiving activity still gets every original PNG URL in page order.
private final class MenuShareCover: NSObject, UIActivityItemSource {
    let file: URL
    private let metadata = LPLinkMetadata()

    @MainActor init(file: URL, title: String, page: CGImage, paper: Color) {
        self.file = file
        super.init()

        // Make one small icon while the first page is already in memory.
        let edge: CGFloat = 192
        let frame = CGRect(x: 0, y: 0, width: edge, height: edge)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let icon = UIGraphicsImageRenderer(bounds: frame, format: format).image { context in
            UIColor(paper).setFill()
            context.fill(frame)
            let scale = (edge - 8) / CGFloat(max(page.width, page.height))
            let width = CGFloat(page.width) * scale, height = CGFloat(page.height) * scale
            context.cgContext.interpolationQuality = .high
            UIImage(cgImage: page).draw(in: frame.insetBy(dx: (edge - width) / 2, dy: (edge - height) / 2))
        }
        metadata.title = title
        metadata.iconProvider = NSItemProvider(object: icon)
        metadata.imageProvider = metadata.iconProvider
    }

    func activityViewControllerPlaceholderItem(_ controller: UIActivityViewController) -> Any { file }
    func activityViewController(_ controller: UIActivityViewController, itemForActivityType type: UIActivity.ActivityType?) -> Any? { file }
    func activityViewControllerLinkMetadata(_ controller: UIActivityViewController) -> LPLinkMetadata? { metadata }
}
