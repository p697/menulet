import Catalog
import Engine
import ImageIO
import Ink
import LinkPresentation
import Photos
import Screens
import SwiftUI
import UIKit

struct DrinkMenuWorkspace: View {
    @Binding var menu: DrinkMenu
    @Binding var designing: Bool
    @Binding var exporting: Bool
    @Binding var ordering: Bool
    let isSaved: Bool
    let actions: MenuStudio.Actions
    @Environment(AppModel.self) private var model
    @Environment(Router.self) private var router
    @State private var selectedRound: RecipeSnapshot?
    @Environment(\.inkTheme) private var interfaceTheme
    @State private var showingExports = false

    /// The round lives in the app model so the shelf can show it and coming back to this poster keeps it.
    private var order: Binding<HouseOrder> {
        Binding(get: { [model, id = menu.id] in model.guestOrders[id] ?? HouseOrder() },
                set: { [model, id = menu.id] in model.guestOrders[id] = $0.total > 0 ? $0 : nil })
    }
    var body: some View { BarEdgeReader { studio(edge: $0) } }

    private func studio(edge: HorizontalEdge?) -> some View {
        MenuStudio(menu: $menu, catalog: model.catalog, designing: $designing, actions: actions)
            .background(PaperBackground())
            .navigationTitle(designing ? L10n.tr("酒单设计") : "")
            .navigationBarTitleDisplayMode(.inline)
            .fixedNavigationBar()
            .inkToolbar {
                if designing {
                    // Beside a vertical bar the system places the name itself, clear of the fold.
                    if edge == nil { ToolbarItem(placement: .principal) { BarName(L10n.tr("酒单设计")) } }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(L10n.tr("完成设计")) { designing = false }
                            .font(InkFont.item(17)).foregroundStyle(interfaceTheme.ink)
                            .accessibilityIdentifier("menu.design-done")
                    }
                } else {
                    if !menu.drinks.isEmpty {
                        // A title in the middle would sit on the fold; beside the vertical bar it reads as an icon.
                        ToolbarItem(placement: edge == nil ? .principal : .topBarTrailing) {
                            Button { ordering = true } label: {
                                Group {
                                    if edge != nil {
                                        Image(systemName: "menucard")
                                    } else {
                                        ViewThatFits(in: .horizontal) {
                                            HStack(spacing: 6) {
                                                Image(systemName: "menucard")
                                                Text(order.wrappedValue.total > 0 ? L10n.count("{0} 杯", order.wrappedValue.total) : L10n.tr("给朋友点酒"))
                                            }.fixedSize()
                                            Image(systemName: "menucard")
                                        }
                                        .font(InkFont.item(16))
                                        .frame(minWidth: 44, minHeight: 44)
                                        .contentShape(.rect)
                                    }
                                }
                                .foregroundStyle(interfaceTheme.accent)
                            }
                            .accessibilityLabel(L10n.tr("给朋友点酒"))
                            .accessibilityValue(order.wrappedValue.total > 0 ? L10n.count("{0} 杯", order.wrappedValue.total) : "")
                            .accessibilityIdentifier("menu.guests")
                            .disabled(exporting || !isSaved)
                        }
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { showingExports = true } label: { Label(L10n.tr("分享"), systemImage: "square.and.arrow.up") }
                            .disabled(exporting || !menu.isValid || menu.drinks.isEmpty || !isSaved)
                            .accessibilityIdentifier("menu.export-actions")
                    }
                }
            }
            .modifier(MenuPrintExport(menu: isSaved ? menu : nil, exporting: $exporting, showingExports: $showingExports))
            .onChange(of: menu) { _, changed in
                if order.wrappedValue.total > 0 { order.wrappedValue.reconcile(with: changed) }
            }
            .fullScreenCover(isPresented: $ordering, onDismiss: {
                guard let snapshot = selectedRound else { return }
                selectedRound = nil
                router.follow(recipeID: snapshot.recipe.id, servings: snapshot.servings, snapshot: snapshot)
            }) {
                let paper = menu.selectedPaper.theme
                GuestMenuScreen(menu: menu, catalog: model.catalog, order: order, close: { ordering = false }) { snapshot in
                    selectedRound = snapshot
                    ordering = false
                }
                .environment(\.inkTheme, paper)
                .preferredColorScheme(paper.isNight ? .dark : .light)
                .tint(paper.ink)
                .localizedInterface()
            }
    }
}

/// The browsing sheet and the editor share one exporter. Rendering uses the exact
/// document shown when the host tapped share, even while browsing an unsaved style.
struct MenuPrintExport: ViewModifier {
    let menu: DrinkMenu?
    @Binding var exporting: Bool
    @Environment(AppModel.self) private var model
    @Environment(\.inkTheme) private var interfaceTheme
    @State private var exportedCount = 0
    @State private var saved = false
    @State private var sharing = false
    @Binding var showingExports: Bool
    @State private var error: String?
    @State private var files: [URL] = []
    @State private var cover: MenuShareCover?
    @State private var exportTask: Task<Void, Never>?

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
                Button { startExport(save: true) } label: {
                    Label(saved ? L10n.tr("已保存") : L10n.tr("存到相册"), systemImage: "arrow.down.to.line")
                }.disabled(saved).accessibilityIdentifier("menu.save-image")
                Button { startExport(save: false) } label: {
                    Label(L10n.tr("分享"), systemImage: "square.and.arrow.up")
                }.accessibilityIdentifier("menu.share-image")
            }
            .onChange(of: menu) { saved = false }
            .sheet(isPresented: $sharing, onDismiss: removeFiles) { ActivitySheet(items: shareItems) { sharing = false } }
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

    private func startExport(save: Bool) {
        guard !exporting, let menu, menu.isValid, !menu.drinks.isEmpty else { return }
        let document = menu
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

private extension View {
    /// The poster is fitted to the space between the bar and the tools. A bar that shrinks under a scroll, as it does on
    /// iPhone Duo's outer screen, would refit it mid-drag and pull it ahead of the finger.
    @ViewBuilder func fixedNavigationBar() -> some View {
        if #available(iOS 27.0, *) { toolbarMinimizationBehavior(.never, for: .navigationBar) } else { self }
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
