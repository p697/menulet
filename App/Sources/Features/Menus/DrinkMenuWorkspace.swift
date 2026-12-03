import Catalog
import Engine
import ImageIO
import Ink
import Photos
import Screens
import SwiftUI

struct DrinkMenuWorkspace: View {
    @Binding var menu: DrinkMenu
    @Binding var designing: Bool
    @Binding var exporting: Bool
    let isSaved: Bool
    let actions: MenuStudio.Actions
    @Environment(AppModel.self) private var model
    @Environment(\.inkTheme) private var interfaceTheme
    @State private var exportedCount = 0
    @State private var saved = false
    @State private var sharing = false
    @State private var error: String?
    @State private var files: [URL] = []
    @State private var exportTask: Task<Void, Never>?

    private var pageCount: Int { menu.artworkPages(in: model.catalog).count }
    var body: some View {
        MenuStudio(menu: $menu, catalog: model.catalog, designing: $designing, actions: actions)
            .disabled(exporting)
            .overlay(alignment: .top) {
                if exporting {
                    HStack {
                        ProgressView()
                        Text(L10n.tr("正在生成 {0} / {1} 张", exportedCount, pageCount)).font(InkFont.caption(14))
                    }.padding(12).background(.regularMaterial, in: Capsule())
                        .accessibilityIdentifier("menu.export-progress")
                }
            }
            .background(PaperBackground())
            .navigationTitle(designing ? L10n.tr("酒单设计") : "")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if designing {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(L10n.tr("完成设计")) { designing = false }
                            .accessibilityIdentifier("menu.design-done")
                    }
                } else {
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu {
                            Button { startExport(save: true) } label: {
                                Label(saved ? L10n.tr("已保存") : L10n.tr("存到相册"), systemImage: "arrow.down.to.line")
                            }.disabled(saved).accessibilityIdentifier("menu.save-image")
                            Button { startExport(save: false) } label: {
                                Label(L10n.tr("分享"), systemImage: "square.and.arrow.up")
                            }.accessibilityIdentifier("menu.share-image")
                        } label: { Label(L10n.tr("分享"), systemImage: "square.and.arrow.up") }
                            .disabled(exporting || !menu.isValid || menu.drinks.isEmpty || !isSaved)
                            .accessibilityIdentifier("menu.export-actions")
                    }
                }
            }
            .onChange(of: menu) { _, _ in saved = false }
            .sheet(isPresented: $sharing, onDismiss: removeFiles) { ActivitySheet(items: files) { sharing = false } }
            .onDisappear { exportTask?.cancel(); if !sharing { removeFiles() } }
            .alert(L10n.tr("暂时没能完成"), isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button(L10n.tr("好"), role: .cancel) {}
            } message: { Text(error ?? "") }
    }

    private func renderPage(_ page: Int, menu: DrinkMenu, scale: CGFloat) -> CGImage? {
        renderShareImage(DrinkMenuArtPage(menu: menu, catalog: model.catalog, page: page), theme: menu.artworkTheme(following: interfaceTheme),
                         scale: scale, maximumPixels: 32_000_000, minimumScale: 2)
    }

    private func startExport(save: Bool) {
        guard !exporting, isSaved, menu.isValid, !menu.drinks.isEmpty else { return }
        let document = menu
        let pageCount = document.artworkPages(in: model.catalog).count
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
                    for index in 0..<pageCount {
                        try Task.checkCancellation()
                        let url = directory.appendingPathComponent(String(format: "Menulet-%03d.png", index + 1))
                        try autoreleasepool {
                            guard let image = renderPage(index, menu: document, scale: 3) else { throw MenuExportError.tooLong }
                            guard let destination = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) else {
                                throw CocoaError(.fileWriteUnknown)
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
                    } else { files = result; sharing = true }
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
    }
}
