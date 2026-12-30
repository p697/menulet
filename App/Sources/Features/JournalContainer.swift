import Catalog
import CloudKit
import Engine
import Ink
import Screens
import SwiftUI
import UniformTypeIdentifiers

struct JournalContainer: View {
    @Environment(AppModel.self) private var model
    @Environment(Router.self) private var router
    @Environment(\.inkTheme) private var theme
    @Environment(\.openRecipe) private var openRecipe
    @State private var writing = false
    @State private var createdID: String?

    var body: some View {
        PersonalFolio(catalog: model.catalog, favorites: model.favoriteRecipes, creations: model.creations,
                      revisions: model.recipeRevisions, entries: model.logs, open: { openRecipe($0.id) },
                      browse: { router.selectTab(.menu) }, write: { writing = true },
                      log: { router.log(recipeID: nil) }, read: { router.openDetail(.logEntry($0)) },
                      settings: router.showSettings)
            .toolbarVisibility(.hidden, for: .navigationBar)
            .fullScreenCover(isPresented: $writing, onDismiss: {
                if let createdID { openRecipe(createdID) }
                createdID = nil
            }) {
                RecipeEditorContainer(original: nil, saved: { createdID = $0.id })
            }
    }
}

struct LogEntryContainer: View {
    let entryID: UUID
    @Environment(AppModel.self) private var model
    @Environment(Router.self) private var router
    @Environment(\.openRecipe) private var openRecipe
    @Environment(\.dismiss) private var dismiss
    @Environment(\.closeEmbeddedDetail) private var closeEmbeddedDetail
    @State private var sharing: ShareItem?
    @State private var fullPhoto: Data?

    var body: some View {
        if let entry = model.logs.first(where: { $0.id == entryID }) {
            let recipe = entry.snapshot?.recipe ?? entry.recipeID.flatMap(model.catalog.recipe)
            LogEntryScreen(
                model: .init(entry: entry, recipe: recipe, photo: fullPhoto, catalog: model.catalog),
                actions: .init(
                    share: { sharing = .log(model.fullEntry(entry)) },
                    edit: { router.log(recipeID: entry.recipeID, editing: entry.id) },
                    delete: {
                        model.deleteLog(entry.id)
                        if let closeEmbeddedDetail { closeEmbeddedDetail() } else { dismiss() }
                    },
                    openRecipe: {
                        if let snapshot = entry.snapshot { router.follow(recipeID: snapshot.recipe.id, servings: snapshot.servings, snapshot: snapshot) }
                        else if let recipe { openRecipe(recipe.id) }
                    }
                )
            )
            .toolbarBackground(.hidden, for: .navigationBar)
            .navigationBarTitleDisplayMode(.inline)
            .sheet(item: $sharing) { item in ShareSheet(item: item) }
            .task(id: entry) { fullPhoto = model.fullPhoto(for: entry.id) }
        }
    }
}

struct SettingsPresentation: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            SettingsContainer()
                .toolbarVisibility(.hidden, for: .navigationBar)
                .safeAreaInset(edge: .top, spacing: 0) {
                    HStack {
                        InkCloseButton { dismiss() }.accessibilityIdentifier("settings.close")
                        Spacer()
                    }.padding(.horizontal, 10).background(PaperBackground())
                }
        }
        .presentationBackground { PaperBackground() }
    }
}

struct SettingsContainer: View {
    @Environment(AppModel.self) private var model
    @Environment(PlusStore.self) private var plus
    @Environment(\.openURL) private var openURL
    @AppStorage(VolumeUnit.preferenceKey, store: L10n.defaults) private var volume = VolumeUnit.automatic
    @State private var sync: SettingsScreen.Sync = .checking
    @State private var letter: Feedback.Letter?
    @State private var showingPrivacy = false
    @AppStorage(DailyReminder.hourKey, store: L10n.defaults) private var reminder: Int?
    @State private var reminderRefused = false
    @State private var showingLanguage = false
    @State private var showingPlus = false
    @State private var exporting: Task<Void, Never>?
    @State private var exportProgress: Double?
    @State private var exported: ExportedArchive?
    /// The zip handed to the share sheet, removed once the sheet goes.
    @State private var handedOver: URL?
    @State private var exportFailed = false
    @State private var choosingBackup = false
    @State private var importing: Task<Void, Never>?
    @State private var preparedBackup: DataImport.Prepared?
    @State private var restoring = false
    @State private var restoreError: String?
    @State private var restoreMessage: String?
    @State private var pendingRestoreNotice: (message: String, failed: Bool)?
    /// SwiftUI clears the sheet binding before onDismiss, so its folder has a separate owner.
    @State private var backupFolder: URL?

    var body: some View {
        SettingsScreen(
            model: .init(sync: sync, version: AppInfo.version, recipeCount: model.catalog.drinks.count, volume: volume,
                         includesNonAlcoholic: model.includesNonAlcoholic, exportProgress: exportProgress, importing: importing != nil, hasPlus: plus.hasPlus,
                         reminder: reminder),
            actions: .init(
                openPrivacy: { showingPrivacy = true },
                resetData: { model.deleteEverything() },
                contact: { letter = Feedback.general() },
                openLanguage: { showingLanguage = true },
                setVolume: { volume = $0 },
                setIncludesNonAlcoholic: { model.includesNonAlcoholic = $0 },
                exportData: export,
                rate: AppInfo.reviewURL.map { url in { openURL(url) } },
                importData: { choosingBackup = true },
                openPlus: { showingPlus = true },
                setReminder: remind
            )
        )
        .toolbarBackground(.hidden, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .task { sync = await Self.checkICloud() }
        .alert(L10n.tr("通知没有打开"), isPresented: $reminderRefused) {
            Button(L10n.tr("去打开")) { if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) } }
            Button(L10n.tr("好的"), role: .cancel) {}
        }
        .sheet(isPresented: $showingLanguage) { LanguageSettings() }
        .sheet(isPresented: $showingPrivacy) { PrivacyNote() }
        .sheet(isPresented: $showingPlus) { PlusPaywallSheet() }
        .fileImporter(isPresented: $choosingBackup, allowedContentTypes: [.zip, .json]) { result in
            switch result {
            case .success(let url): readBackup(url)
            case .failure(let error):
                if (error as NSError).code != NSUserCancelledError { restoreError = error.localizedDescription }
            }
        }
        .sheet(item: $preparedBackup, onDismiss: discardBackup) { backup in
            NavigationStack {
                DataRestoreScreen(date: backup.archive.exportedAt, rows: restoreRows(backup.counts), missingPhotos: backup.missingPhotos > 0,
                                  keepsDefaultDeletions: backup.counts.defaultMenuDeletions > 0,
                                  restoring: restoring, restore: { restore(backup) })
                    .sheetCloseButton { guard !restoring else { return }; preparedBackup = nil }
                    .toolbarBackground(.hidden, for: .navigationBar)
            }
            .interactiveDismissDisabled(restoring)
            .localizedInterface()
            .presentationBackground { PaperBackground() }
        }
        .sheet(item: $exported, onDismiss: {
            if let handedOver { DataExport.discard(handedOver) }
            handedOver = nil
        }) { archive in
            ActivitySheet(items: [archive.url]) { exported = nil }
                .presentationDetents([.medium, .large])
                .ignoresSafeArea()
        }
        .alert(L10n.tr("没能导出"), isPresented: $exportFailed) {
            Button(L10n.tr("好的"), role: .cancel) {}
        } message: {
            Text(verbatim: L10n.tr("请确认手机还有剩余空间，再试一次。"))
        }
        .alert(L10n.tr("没能恢复"), isPresented: Binding(get: { restoreError != nil }, set: { if !$0 { restoreError = nil } })) {
            Button(L10n.tr("好的"), role: .cancel) {}
        } message: { Text(verbatim: restoreError ?? "") }
        .alert(L10n.tr("恢复完成"), isPresented: Binding(get: { restoreMessage != nil }, set: { if !$0 { restoreMessage = nil } })) {
            Button(L10n.tr("好的"), role: .cancel) {}
        } message: { Text(verbatim: restoreMessage ?? "") }
        // Leaving the page stops an export halfway rather than leaving it running unseen.
        .onDisappear { exporting?.cancel(); importing?.cancel() }
        .feedback($letter)
    }

    private func remind(at hour: Int?) {
        guard let hour else { reminder = nil; model.remind(); return }
        Task {
            guard await DailyReminder.allow() else { reminder = nil; reminderRefused = true; return }
            reminder = hour
            model.remind()
        }
    }

    private func discardBackup() {
        if let backupFolder { try? FileManager.default.removeItem(at: backupFolder) }
        backupFolder = nil
        // Present the result only once the preview has finished dismissing.
        if let notice = pendingRestoreNotice {
            if notice.failed { restoreError = notice.message } else { restoreMessage = notice.message }
            pendingRestoreNotice = nil
        }
    }

    private func readBackup(_ url: URL) {
        guard importing == nil, exporting == nil else { return }
        importing = Task {
            do {
                let backup = try await DataImport.prepare(url)
                backupFolder = backup.folder
                preparedBackup = backup
            } catch is CancellationError { }
            catch { restoreError = (error as? DataImport.Failure)?.errorDescription ?? L10n.tr("无法读取这份备份，请确认文件已下载到这台设备，再试一次。") }
            importing = nil
        }
    }

    private func restore(_ backup: DataImport.Prepared) {
        guard !restoring else { return }
        restoring = true
        Task { @MainActor in
            // Let the pressed state and progress indicator render before the single store transaction.
            await Task.yield()
            do {
                let result = try model.restoreArchive(backup)
                pendingRestoreNotice = (result.total == 0 ? L10n.tr("这份备份的内容已经在这里，无需重复恢复。") : L10n.tr("备份已合并，现有内容已保留。"), false)
                preparedBackup = nil
            } catch {
                pendingRestoreNotice = ((error as? DataImport.Failure)?.errorDescription ?? L10n.tr("没能保存恢复内容，现有数据未被更改。请确认手机还有剩余空间，再试一次。"), true)
                preparedBackup = nil
            }
            restoring = false
        }
    }

    private func restoreRows(_ counts: DataImport.Counts) -> [DataRestoreScreen.Row] {
        [.init(id: "cabinet", title: L10n.tr("酒架材料"), count: counts.cabinet),
         .init(id: "ingredients", title: L10n.tr("自建材料"), count: counts.ingredients),
         .init(id: "shopping", title: L10n.tr("购物清单"), count: counts.shopping),
         .init(id: "favorites", title: L10n.tr("收藏"), count: counts.favorites),
         .init(id: "recipes", title: L10n.tr("个人配方"), count: counts.recipes),
         .init(id: "preferences", title: L10n.tr("默认版本"), count: counts.preferences),
         .init(id: "journal", title: L10n.tr("酒记"), count: counts.journal),
         .init(id: "menus", title: L10n.tr("酒单"), count: counts.menus),
         .init(id: "photos", title: L10n.tr("照片"), count: counts.photos)]
        + (counts.defaultMenuDeletions > 0 ? [.init(id: "default-menu-deletions", title: L10n.tr("已删除的默认酒单"), count: counts.defaultMenuDeletions)] : [])
    }

    /// Builds the zip in the background, showing how far it has got, then hands it to the share sheet.
    private func export() {
        guard exporting == nil else { return }
        exportProgress = 0
        exporting = Task {
            do {
                let url = try await model.exportArchive { value in
                    Task { @MainActor in if exportProgress != nil { exportProgress = value } }
                }
                handedOver = url
                exported = ExportedArchive(url: url)
            } catch is CancellationError {
                // The page let go; the export has already taken its folder with it.
            } catch {
                exportFailed = true
            }
            exportProgress = nil
            exporting = nil
        }
    }

    static func checkICloud(store: Store.Mode = Store.mode) async -> SettingsScreen.Sync {
        switch store {
        case .localOnly: return .localOnly
        case .unsaved: return .unsaved
        case .synced: break
        }
        do {
            switch try await CKContainer(identifier: "iCloud.com.ziweiliu.xiaojiudan").accountStatus() {
            case .available: return .on
            case .noAccount: return .signedOut
            default: return .unavailable
            }
        } catch {
            return .unavailable
        }
    }
}

/// A finished export waiting for the share sheet.
struct ExportedArchive: Identifiable {
    let url: URL
    var id: URL { url }
}

/// Privacy copy must cover cloud bottle recognition and local data.
struct PrivacyNote: View {
    @Environment(\.inkTheme) private var theme
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            InkScroll {
                VStack(alignment: .leading, spacing: 16) {
                    PageHeader(L10n.tr("隐私说明"), english: "Privacy")
                    ForEach(Self.paragraphs, id: \.self) { paragraph in
                        Text(verbatim: paragraph).font(InkFont.body(16)).foregroundStyle(theme.ink.opacity(0.88)).lineSpacing(5)
                    }
                    Link("menulet.app/privacy", destination: URL(string: "https://menulet.app/privacy")!)
                        .font(InkFont.body(16))
                    Link(L10n.tr("用户条款"), destination: URL(string: "https://menulet.app/terms")!)
                        .font(InkFont.body(16))
                    DisclosureGroup(L10n.tr("配方数据与许可")) {
                        Link(L10n.tr("Bar Assistant 数据来源"), destination: URL(string: "https://github.com/bar-assistant/data")!)
                        if let url = Bundle.main.url(forResource: "BarAssistant-LICENSE", withExtension: "txt"),
                           let license = try? String(contentsOf: url, encoding: .utf8) {
                            Text(license).font(.system(size: 12)).textSelection(.enabled)
                        }
                    }
                    .font(InkFont.body(16)).disclosureGroupStyle(InkDisclosureStyle())
                }
                .padding(.horizontal, 22)
                .padding(.bottom, 40)
            }
            .background(PaperBackground())
            .sheetCloseButton { dismiss() }
            .toolbarBackground(.hidden, for: .navigationBar)
        }
        .localizedInterface()
        .presentationBackground { PaperBackground() }
    }

    static var paragraphs: [String] { [
        L10n.tr("小酒单无需注册。我们使用 PostHog 统计基本功能的使用情况，详情见隐私政策。"),
        L10n.tr("你的酒架、购物清单、收藏和酒记只保存在这台设备上；如果你登录了 iCloud，它们会通过你自己的 iCloud 账户在你的设备之间同步，我们无法读取。"),
        L10n.tr("识别照片会压缩并移除元数据，经加密连接交由第三方云端 AI 服务处理。小酒单服务器不保存照片和识别结果；技术记录与服务商保留规则见完整隐私政策。"),
        L10n.tr("酒记里的照片只保存在你的设备和你的 iCloud 中。删除记录或在设置里清空数据，相应内容会一并删除。"),
        Market.drinkingAge.map { L10n.count("未满 {0} 岁请不要使用小酒单 · 酒后请不要开车", $0) }
            ?? L10n.tr("未到法定饮酒年龄请不要使用小酒单 · 酒后请不要开车"),
    ] }
}
