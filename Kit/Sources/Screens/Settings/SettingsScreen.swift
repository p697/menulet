import Catalog
import Engine
import Ink
import SwiftUI
#if os(iOS)
import AppIntents
#endif

/// Everyday preferences first, followed by data, support and the back page of the menu.
public struct SettingsScreen: View {
    public struct Model: Sendable {
        public var sync: Sync
        /// e.g. "1.0 (12)".
        public var version: String
        public var recipeCount: Int
        /// The unit picked for amounts; automatic follows the region.
        public var volume: VolumeUnit
        /// Alcohol-free drinks are on the main menu, not only in their collection and in search.
        public var includesNonAlcoholic: Bool
        /// How far "导出我的数据" has got (0…1); nil when no export is running.
        public var exportProgress: Double?
        public var importing: Bool
        public var hasPlus: Bool

        public init(sync: Sync, version: String, recipeCount: Int, volume: VolumeUnit = .automatic, includesNonAlcoholic: Bool = false,
                    exportProgress: Double? = nil, importing: Bool = false, hasPlus: Bool = false) {
            self.sync = sync
            self.version = version
            self.recipeCount = recipeCount
            self.volume = volume
            self.includesNonAlcoholic = includesNonAlcoholic
            self.exportProgress = exportProgress
            self.importing = importing
            self.hasPlus = hasPlus
        }
    }

    /// Where the user's records live. The screen words every state itself, so the status and the promise under it
    /// can never disagree.
    public enum Sync: Sendable {
        /// Still asking iCloud.
        case checking
        case on
        /// No iCloud account on this device.
        case signedOut
        /// Restricted, temporarily unavailable or undetermined.
        case unavailable
        /// The store opened without iCloud this time: records stay on this device and in its backups, which carry them to
        /// a new phone; an export is a copy to keep.
        case localOnly
        /// The saved records could not be opened: this session runs in memory and keeps nothing once the app quits.
        case unsaved

        var status: String {
            switch self {
            case .checking: L10n.tr("正在检查…")
            case .on: L10n.tr("已开启")
            case .signedOut: L10n.tr("未登录")
            case .unavailable, .unsaved: L10n.tr("暂时不可用")
            case .localOnly: L10n.tr("未同步")
            }
        }

        var note: String? {
            switch self {
            case .checking: nil
            case .on: L10n.tr("已开启 iCloud 同步，记录也保存在这台设备上。换手机前，可再导出一份备份。")
            case .signedOut: L10n.tr("记录只保存在这台设备上。可登录 iCloud 开启同步，也可以导出一份备份。")
            case .unavailable: L10n.tr("暂时连不上 iCloud，记录先存在这台设备上。")
            case .localOnly: L10n.tr("这次没能连上 iCloud，数据只存在这台设备和它的备份里。可以在下面导出一份留作存档。")
            case .unsaved: L10n.tr("没能打开已保存的数据，这次的改动关掉 App 后不会保留。需要的话，先在下面导出一份。")
            }
        }

        /// Nothing else keeps this session's data: the note is said in full ink, right above the way to export it.
        var noteIsUrgent: Bool { self == .localOnly || self == .unsaved }

        /// What erasing takes with it, in the app's confirmation dialog too.
        public var resetWarning: String {
            switch self {
            case .signedOut, .unsaved: L10n.tr("会删除这台设备上的酒柜、收藏、自己写的配方、手帐和购物清单，无法恢复。")
            // While iCloud may sync, now or once it is reached again, the erase reaches every device.
            case .checking, .on, .unavailable, .localOnly: L10n.tr("会删除酒柜、收藏、自己写的配方、手帐和购物清单，你的 iCloud 和其他设备上的也会一起删除，无法恢复。")
            }
        }
    }

    public struct Actions {
        public var openPrivacy: () -> Void
        /// Erases everything. The app asks for confirmation first, its message `Sync.resetWarning`.
        public var resetData: () -> Void
        /// Write to us (the app starts the letter).
        public var contact: () -> Void
        public var openLanguage: () -> Void
        public var setVolume: (VolumeUnit) -> Void
        public var setIncludesNonAlcoholic: (Bool) -> Void
        /// Packs everything the user made into a zip and hands it over; the app reports progress in `exportProgress`.
        public var exportData: () -> Void
        public var importData: () -> Void
        public var openPlus: () -> Void
        /// A direct App Store review link; nil until the app has a real store ID.
        public var rate: (() -> Void)?

        public init(openPrivacy: @escaping () -> Void, resetData: @escaping () -> Void, contact: @escaping () -> Void,
                    openLanguage: @escaping () -> Void = {}, setVolume: @escaping (VolumeUnit) -> Void = { _ in },
                    setIncludesNonAlcoholic: @escaping (Bool) -> Void = { _ in }, exportData: @escaping () -> Void = {},
                    rate: (() -> Void)? = nil, importData: @escaping () -> Void = {}, openPlus: @escaping () -> Void = {}) {
            self.openPrivacy = openPrivacy
            self.resetData = resetData
            self.contact = contact
            self.openLanguage = openLanguage
            self.setVolume = setVolume
            self.setIncludesNonAlcoholic = setIncludesNonAlcoholic
            self.exportData = exportData
            self.importData = importData
            self.rate = rate
            self.openPlus = openPlus
        }
    }

    let model: Model
    let actions: Actions
    @AppStorage(ArtStyle.preferenceKey, store: L10n.defaults) private var artStyle = ArtStyle.riso
    @AppStorage(AppAppearance.preferenceKey, store: L10n.defaults) private var appearance = AppAppearance.system
    @State private var confirmingReset = false
    @Environment(\.inkTheme) private var theme
    @Environment(\.isStaticRender) private var isStatic

    public init(model: Model, actions: Actions) {
        self.model = model
        self.actions = actions
    }

    public var body: some View {
        InkScroll {
            VStack(alignment: .leading, spacing: 0) {
                PageHeader(L10n.tr("设置"), english: "Settings")
                displaySettings.padding(.top, 24)
                recipeSettings.padding(.top, 26)
                settingsCard {
                    SettingsLink(model.hasPlus ? L10n.tr("Menulet Plus · 已买断") : L10n.tr("解锁 Menulet Plus"),
                                 symbol: model.hasPlus ? "checkmark.seal" : "sparkles", action: actions.openPlus)
                        .accessibilityIdentifier("settings.plus")
                }
                .padding(.top, 26)
                data.padding(.top, 30)
                support.padding(.top, 30)
                aboutDisclosure.padding(.top, 30)
                responsibility.padding(.top, 30)
                // Destructive last and set apart; all data actions retain their existing guards.
                reset.padding(.top, 30)
                    .disabled(isTransferring)
                colophon.padding(.top, 40)
                Color.clear.frame(height: 40)
            }
            .padding(.horizontal, 22)
        }
        .background(PaperBackground())
    }

    private var languageName: String {
        let selection = L10n.defaults.string(forKey: L10n.preferenceKey) ?? "system"
        return selection == "system" ? L10n.tr("跟随系统") : L10n.languages.first(where: { $0.id == selection })?.name ?? selection
    }

    /// Automatic says what it comes to here: "自动（oz）".
    private var volumeName: String {
        guard model.volume == .automatic else { return model.volume.name }
        return L10n.tr("自动（{0}）", model.volume.showsOunces(in: .current) ? "oz" : "ml")
    }

    private var isTransferring: Bool { model.exportProgress != nil || model.importing }

    private var displaySettings: some View {
        VStack(alignment: .leading, spacing: 12) {
            MenuSectionHeader(L10n.tr("显示与语言"), english: "Display & language")
            settingsCard {
                artStyleChoices
                settingDivider
                Menu {
                    Picker(L10n.tr("外观"), selection: $appearance) {
                        ForEach(AppAppearance.allCases, id: \.self) { Text($0.name).tag($0) }
                    }
                } label: {
                    SettingsChoiceRow(title: L10n.tr("外观"), value: appearance.name, symbol: "circle.lefthalf.filled")
                }
                .accessibilityIdentifier("settings.appearance")
                settingDivider
                Button(action: actions.openLanguage) {
                    SettingsChoiceRow(title: L10n.tr("语言"), value: languageName, symbol: "globe")
                }
                .accessibilityIdentifier("settings.language")
            }
            // Language and appearance recreate the app root; don't interrupt a transfer.
            .disabled(isTransferring)
        }
    }

    private var artStyleChoices: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L10n.tr("画风"))
                .font(InkFont.item(17)).foregroundStyle(theme.ink)
                .accessibilityAddTraits(.isHeader)
            HStack(alignment: .top, spacing: 12) {
                ForEach(ArtStyle.allCases, id: \.self) { style in
                    artStyleChoice(style)
                }
            }
        }
        .padding(.vertical, 14)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("settings.art-style")
    }

    private func artStyleChoice(_ style: ArtStyle) -> some View {
        let selected = artStyle == style
        // Override only the medium: both cards share the same recipe, settled pose and current light/dark palette.
        var previewTheme = theme
        previewTheme.artStyle = style
        return Button {
            guard !selected else { return }
            artStyle = style
        } label: {
            VStack(spacing: 10) {
                if let recipe = Catalog.shared.recipe("tequila_sunrise") {
                    GeometryReader { geometry in
                        // Match a signature-menu cell at standard phone widths; fit narrower layouts without clipping.
                        SignatureDrinkArtwork(recipe: recipe, width: min(118, geometry.size.width))
                            .environment(\.inkTheme, previewTheme)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    .frame(height: 166)
                }
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(style.name)
                        .font(InkFont.item(16))
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 2)
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 17))
                        .foregroundStyle(selected ? theme.accent : theme.inkFaint)
                }
                .foregroundStyle(theme.ink)
            }
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(selected ? theme.accent.opacity(0.055) : theme.paper.opacity(0.4),
                        in: RoundedRectangle(cornerRadius: 12))
            .overlay {
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(selected ? theme.accent : theme.inkFaint.opacity(0.5), lineWidth: selected ? 1.5 : 0.7)
            }
            .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(style.name)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("settings.art-style." + style.rawValue)
    }

    private var recipeSettings: some View {
        VStack(alignment: .leading, spacing: 12) {
            MenuSectionHeader(L10n.tr("配方"), english: "Recipes")
            settingsCard {
                Menu {
                    ForEach(VolumeUnit.allCases) { unit in
                        Button { actions.setVolume(unit) } label: {
                            if unit == model.volume { Label(unit.name, systemImage: "checkmark") } else { Text(unit.name) }
                        }
                    }
                } label: {
                    SettingsChoiceRow(title: L10n.tr("用量单位"), value: volumeName, symbol: "scalemass")
                }
                .accessibilityIdentifier("settings.volume")
                settingDivider
                Toggle(isOn: Binding(get: { model.includesNonAlcoholic }, set: { actions.setIncludesNonAlcoholic($0) })) {
                    Text(L10n.tr("配方里显示无酒精"))
                        .font(InkFont.item(17)).foregroundStyle(theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .toggleStyle(.switch)
                .tint(theme.accent)
                .frame(minHeight: 56)
                .sensoryFeedback(.selection, trigger: model.includesNonAlcoholic)
                .accessibilityIdentifier("settings.nonAlcoholic")
            }
            .disabled(isTransferring)
        }
    }

    private var settingDivider: some View {
        Rectangle().fill(theme.inkFaint.opacity(0.35)).frame(height: 0.5).accessibilityHidden(true)
    }

    private func settingsCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 0, content: content)
            .buttonStyle(.plain)
            .padding(.horizontal, 16)
            .padding(.vertical, 4)
            .background(theme.ink.opacity(0.025), in: RoundedRectangle(cornerRadius: 16))
            .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(theme.inkFaint.opacity(0.32), lineWidth: 0.7) }
    }

    private var aboutDisclosure: some View {
        settingsCard {
            DisclosureGroup {
                about.padding(.top, 14)
                credits.padding(.top, 24).padding(.bottom, 16)
            } label: {
                Text(L10n.tr("关于 Menulet"))
                    .font(InkFont.item(17)).foregroundStyle(theme.ink)
                    .frame(minHeight: 52)
            }
            .tint(theme.inkSoft)
            .accessibilityIdentifier("settings.about")
        }
    }

    // MARK: Sections

    private var about: some View {
        VStack(alignment: .leading, spacing: 0) {
            BrandSignature()
            Text(verbatim: Brand.english)
                .font(InkFont.english(16))
                .foregroundStyle(theme.inkSoft)
                .padding(.top, 6)
            Text(verbatim: L10n.tr("从你家已有的酒出发：今晚能调什么、下一瓶该买什么，再把每一杯记下来。"))
                .font(InkFont.body(16))
                .foregroundStyle(theme.ink)
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 16)
            Text(verbatim: L10n.tr("收录 {0} 款酒，离线也能查看配方。", model.recipeCount))
            .font(InkFont.body(15))
            .foregroundStyle(theme.inkSoft)
            .accessibilityElement(children: .combine)
            .padding(.top, 6)
            Text(verbatim: L10n.tr("免费下载，可选一次性买断。没有广告。"))
                .font(InkFont.body(15))
                .foregroundStyle(theme.ink)
                .padding(.top, 6)
        }
    }

    private var responsibility: some View {
        VStack(alignment: .leading, spacing: 0) {
            MenuSectionHeader(L10n.tr("理性饮酒"), english: "Drink responsibly")
            VStack(alignment: .leading, spacing: 0) {
                note(Market.drinkingAge.map { L10n.count("未满 {0} 岁请不要使用小酒单 · 酒后请不要开车", $0) }
                    ?? L10n.tr("未到法定饮酒年龄请不要使用小酒单 · 酒后请不要开车"), strong: true)
                note(L10n.tr("酒精度是估算值，仅供参考。慢慢喝，适可而止。"), strong: false)
            }
            .padding(.top, 6)
        }
    }

    private var data: some View {
        VStack(alignment: .leading, spacing: 0) {
            MenuSectionHeader(L10n.tr("数据与同步"), english: "Data & iCloud")
            settingsCard {
                VStack(alignment: .leading, spacing: 4) {
                    SettingsValueRow(title: L10n.tr("iCloud 同步"), value: model.sync.status)
                    if let note = model.sync.note {
                        Text(note)
                            .font(InkFont.caption(13.5))
                            .foregroundStyle(model.sync.noteIsUrgent ? theme.ink : theme.inkSoft)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityElement(children: .combine)
                .padding(.vertical, 10)
                export
                    .disabled(model.importing)
                SettingsLink(model.importing ? L10n.tr("正在读取备份…") : L10n.tr("恢复我的数据"), symbol: "square.and.arrow.down", action: actions.importData)
                    .disabled(model.exportProgress != nil || model.importing || model.sync == .unsaved)
                    .accessibilityIdentifier("settings.restore")
                    .padding(.top, 8)
                Text(verbatim: L10n.tr("选择小酒单导出的 zip 或 data.json，先核对内容，再合并恢复。"))
                    .font(InkFont.caption(13.5)).foregroundStyle(theme.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 12)
            }
            .padding(.top, 12)
        }
    }

    /// The way to take everything along: a line to tap, then how far it has got while the zip is made.
    private var export: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let progress = model.exportProgress {
                HStack(spacing: 10) {
                    Text(verbatim: L10n.tr("正在导出… {0}%", Int((progress * 100).rounded())))
                        .font(InkFont.item(17))
                        .monospacedDigit()
                    Spacer()
                    // ImageRenderer cannot draw a spinner; a still one stands in on design sheets.
                    if isStatic { Image(systemName: "progress.indicator").font(.system(size: 15)) } else { ProgressView().controlSize(.small) }
                }
                .foregroundStyle(theme.inkSoft)
                .frame(minHeight: 44)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("settings.exporting")
            } else {
                SettingsLink(L10n.tr("导出我的数据"), symbol: "square.and.arrow.up", action: actions.exportData)
                    .accessibilityIdentifier("settings.export")
            }
            BalancedText(L10n.tr("酒柜、购物清单、收藏、自己写的配方和手帐（含照片），打包成一个 zip 文件。"), keeping: ["zip"]) {
                $0.font(InkFont.caption(13.5)).foregroundStyle(theme.inkSoft)
            }
            .accessibilityHidden(model.exportProgress != nil)
        }
    }

    private var credits: some View {
        VStack(alignment: .leading, spacing: 0) {
            MenuSectionHeader(L10n.tr("字体与致谢"), english: "Type & thanks")
            VStack(alignment: .leading, spacing: 0) {
                FontCredit(name: L10n.isChinese ? L10n.tr("霞鹜文楷") : "LXGW WenKai", english: L10n.isChinese ? "LXGW WenKai" : nil, font: .custom(InkFont.kaiMedium, size: 17))
                FontCredit(name: L10n.isChinese ? L10n.tr("霞鹜漫黑") : "LXGW Marker Gothic", english: L10n.isChinese ? "LXGW Marker Gothic" : nil, font: .custom("LXGWMarkerGothic-Regular", size: 17))
                FontCredit(name: "Caveat", english: nil, font: .custom(InkFont.hand, size: 22))
                FontCredit(name: "Instrument Serif", english: nil, font: .custom(InkFont.serifItalic, size: 19))
                FontCredit(name: "Instrument Sans", english: nil, font: .custom(InkFont.sans, size: 17))
            }
            .padding(.top, 4)
            Text(verbatim: L10n.tr("以上字体均以 SIL 开源字体许可证 1.1 发布，谢谢作者们。"))
                .font(InkFont.caption(13.5))
                .foregroundStyle(theme.inkSoft)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
        }
    }

    private var support: some View {
        VStack(alignment: .leading, spacing: 0) {
            MenuSectionHeader(L10n.tr("隐私与反馈"), english: "Support")
            settingsCard {
                SettingsLink(L10n.tr("隐私说明"), symbol: "arrow.up.right", opensLink: true, action: actions.openPrivacy)
                SettingsLink(L10n.tr("写信给我们"), symbol: "envelope", action: actions.contact)
                    .accessibilityIdentifier("settings.contact")
                if let rate = actions.rate {
                    SettingsLink(L10n.tr("给 Menulet 评分"), symbol: "star", opensLink: true, action: rate)
                        .accessibilityIdentifier("settings.rate")
                }
            }
            .padding(.top, 12)
            #if os(iOS)
            ShortcutsLink()
                .shortcutsLinkStyle(.automaticOutline)
                .accessibilityIdentifier("settings.shortcuts")
                .padding(.top, 12)
            #endif
        }
    }

    private var reset: some View {
        VStack(alignment: .leading, spacing: 2) {
            HandRule(seed: 47, color: theme.inkFaint).padding(.bottom, 8)
            SettingsLink(L10n.tr("清空所有数据"), symbol: "trash", role: .destructive, hint: model.sync.resetWarning, action: { confirmingReset = true })
                .confirmationDialog(L10n.tr("清空小酒单的所有数据？"), isPresented: $confirmingReset, titleVisibility: .visible) {
                    Button(L10n.tr("清空"), role: .destructive, action: actions.resetData)
                } message: { Text(model.sync.resetWarning) }
            Text(model.sync.resetWarning)
                .font(InkFont.caption(13))
                .foregroundStyle(theme.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
                // Spoken as the button's hint instead.
                .accessibilityHidden(true)
        }
    }

    /// The back page's last lines, as a printed menu ends: a wish, then the edition.
    private var colophon: some View {
        VStack(spacing: 4) {
            Text(verbatim: L10n.tr("在家，也好好喝一杯。"))
            Text("\(Brand.name) \(model.version)").accessibilityLabel(L10n.tr("版本 {0}", model.version))
        }
        .font(InkFont.caption(13.5))
        .foregroundStyle(theme.inkSoft)
        .frame(maxWidth: .infinity)
    }

    private func note(_ text: String, strong: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("—").font(InkFont.body(15)).foregroundStyle(theme.inkSoft).accessibilityHidden(true)
            Text(text)
                .font(strong ? InkFont.item(17) : InkFont.body(15))
                .foregroundStyle(strong ? theme.ink : theme.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 6)
    }
}

/// A tappable settings line in ink: words on the left, a small symbol on the right. A destructive line is written
/// quieter, in soft ink, and says what it is through its role; the red belongs to the system confirmation that follows.
struct SettingsLink: View {
    let title: String
    let symbol: String
    let role: ButtonRole?
    let hint: String?
    /// Opens a web page rather than doing something in the app.
    let opensLink: Bool
    let action: () -> Void
    @Environment(\.inkTheme) private var theme

    init(_ title: String, symbol: String, role: ButtonRole? = nil, hint: String? = nil, opensLink: Bool = false,
         action: @escaping () -> Void) {
        self.title = title
        self.symbol = symbol
        self.role = role
        self.hint = hint
        self.opensLink = opensLink
        self.action = action
    }

    var body: some View {
        Button(role: role, action: action) {
            HStack {
                Text(title).font(InkFont.item(17))
                Spacer()
                Image(systemName: symbol).font(.system(size: 15, weight: .regular))
            }
            .foregroundStyle(role == .destructive ? theme.inkSoft : theme.ink)
            .frame(minHeight: 52)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityHint(hint ?? "")
        .accessibilityAddTraits(opensLink ? .isLink : [])
    }
}

/// A label and its value joined by a dotted leader, like a line on the menu.
/// When large text leaves no room for the leader, the value drops to its own line.
struct SettingsValueRow: View {
    let title: String
    let value: String
    @Environment(\.inkTheme) private var theme

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                titleText
                LeaderDots()
                    .alignmentGuide(.firstTextBaseline) { d in d[.bottom] - 2 }
                    .frame(minWidth: 12)
                valueText
            }
            VStack(alignment: .leading, spacing: 2) {
                titleText
                valueText
            }
        }
    }

    private var titleText: some View { Text(title).font(InkFont.item(17)).foregroundStyle(theme.ink) }
    private var valueText: some View { Text(value).font(InkFont.body(16)).foregroundStyle(theme.ink) }
}

/// A font named in its own typeface, with its English name when that differs.
struct FontCredit: View {
    let name: String
    let english: String?
    let font: Font
    @Environment(\.inkTheme) private var theme

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 8) { nameText; englishText }
            VStack(alignment: .leading, spacing: 2) { nameText; englishText }
        }
        .padding(.vertical, 7)
        .accessibilityElement(children: .combine)
    }

    private var nameText: some View { Text(name).font(font).foregroundStyle(theme.ink) }

    @ViewBuilder private var englishText: some View {
        if let english, name.localizedCaseInsensitiveCompare(english) != .orderedSame { Text(english).font(InkFont.english(14)).foregroundStyle(theme.inkSoft) }
    }
}

/// Explicit labels stay visible outside native menus; long translations stack instead of truncating.
private struct SettingsChoiceRow: View {
    let title: String
    let value: String
    let symbol: String
    @Environment(\.inkTheme) private var theme

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 16)).foregroundStyle(theme.inkSoft)
                .frame(width: 22).accessibilityHidden(true)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 16) {
                    titleText.fixedSize()
                    Spacer(minLength: 12)
                    valueText.fixedSize()
                }
                VStack(alignment: .leading, spacing: 4) {
                    titleText
                    valueText
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Image(systemName: "chevron.forward")
                .font(.system(size: 11, weight: .medium)).foregroundStyle(theme.inkSoft)
                .accessibilityHidden(true)
        }
        .frame(minHeight: 56)
        .padding(.vertical, 4)
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title + L10n.clauseSeparator + value)
    }

    private var titleText: some View {
        Text(title).font(InkFont.item(17)).foregroundStyle(theme.ink)
            .fixedSize(horizontal: false, vertical: true)
    }
    private var valueText: some View {
        Text(value).font(InkFont.body(15)).foregroundStyle(theme.inkSoft)
            .fixedSize(horizontal: false, vertical: true)
    }
}
