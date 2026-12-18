import Catalog
import Engine
import Ink
import SwiftUI

/// "记一杯" — a known drink opens on its name and optional photo actions; an unnamed drink can start with a photo.
/// Stars are there for those who like them, last and small.
///
/// Present it in a `NavigationStack`, which carries the close button. The sheet remembers what it opened with:
/// closing asks before dropping changes, and swipe-to-dismiss is held while there are any. Present a fresh sheet for
/// each entry, once its draft is filled in, so that snapshot is taken again.
public struct LogSheet: View {
    public struct Model: Sendable {
        /// The catalog drink being logged. Nil while the user names a drink of their own.
        public var recipe: Recipe?
        /// One-tap picks, most recent first. Passing these (or `Actions.browse`) leaves the drink open to choose;
        /// with neither, the drink is fixed, as when logging from a recipe page.
        public var recent: [Recipe]
        public var suggestedTags: [String]
        /// Editing an entry that already exists.
        public var isEditing: Bool
        /// A photo is on its way into `draft.photo` (just taken, still being prepared).
        public var isLoadingPhoto: Bool
        /// Writes "今天" and "昨天" relative to this day.
        public var today: Date
        /// What 尝一口 changed, a line each ("糖浆 15 ml → 20 ml"); the sheet asks whether to keep it.
        public var tweaks: [String]

        public init(recipe: Recipe? = nil, recent: [Recipe] = [], suggestedTags: [String] = LogDraft.suggestedTags,
                    isEditing: Bool = false, isLoadingPhoto: Bool = false, today: Date = .now, tweaks: [String] = []) {
            self.recipe = recipe
            self.recent = recent
            self.suggestedTags = suggestedTags.map { JournalTag(stored: $0).stored }
            self.isEditing = isEditing
            self.isLoadingPhoto = isLoadingPhoto
            self.today = today
            self.tweaks = tweaks
        }
    }

    public struct Actions {
        public var save: () -> Void
        /// Called straight away when nothing changed, otherwise after the user agrees to drop the changes.
        public var cancel: () -> Void
        /// Opens the camera; the app writes the photo into `draft.photo`. Nil where there is no camera.
        public var takePhoto: (() -> Void)?
        /// Opens the photo library; the app writes the pick into `draft.photo`.
        public var choosePhoto: () -> Void
        public var removePhoto: () -> Void
        /// Picks a drink, or nil to go back to the user's own name.
        public var choose: (Recipe?) -> Void
        /// Opens the whole menu to pick from. Nil hides the button.
        public var browse: (() -> Void)?
        public var editMeasures: (() -> Void)?

        public init(save: @escaping () -> Void, cancel: @escaping () -> Void, takePhoto: (() -> Void)?,
                    choosePhoto: @escaping () -> Void, removePhoto: @escaping () -> Void,
                    choose: @escaping (Recipe?) -> Void = { _ in }, browse: (() -> Void)? = nil, editMeasures: (() -> Void)? = nil) {
            self.save = save
            self.cancel = cancel
            self.takePhoto = takePhoto
            self.choosePhoto = choosePhoto
            self.removePhoto = removePhoto
            self.choose = choose
            self.browse = browse
            self.editMeasures = editMeasures
        }
    }

    private enum Field { case name, note }
    private enum DateEditor { case day, time }

    /// What the sheet opened with, to tell whether leaving would lose anything.
    private struct Snapshot: Equatable {
        var recipeID: String?
        var name: String
        var draft: LogDraft
    }

    let model: Model
    let actions: Actions
    /// The drink's name when it is not from the catalog.
    @Binding var name: String
    @Binding var draft: LogDraft
    @State private var original: Snapshot
    @State private var dateEditor: DateEditor?
    @State private var confirmingCancel = false
    @FocusState private var focus: Field?
    @Environment(\.inkTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isStaticRender) private var isStatic

    public init(model: Model, name: Binding<String>, draft: Binding<LogDraft>, actions: Actions) {
        self.model = model
        _name = name
        _draft = draft
        self.actions = actions
        _original = State(initialValue: Snapshot(recipeID: model.recipe?.id, name: name.wrappedValue, draft: draft.wrappedValue))
    }

    private var hasChanges: Bool {
        model.isLoadingPhoto || Snapshot(recipeID: model.recipe?.id, name: name, draft: draft) != original
    }
    private var hasName: Bool { !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var canSave: Bool { (model.recipe != nil || hasName) && !model.isLoadingPhoto }
    private var promptColor: Color { theme.inkSoft.opacity(0.75) }

    /// Suggested words first, then any the entry already carries from before.
    private var tags: [String] { model.suggestedTags + draft.tags.filter { !model.suggestedTags.contains($0) } }

    private var canChoose: Bool { !model.recent.isEmpty || actions.browse != nil }

    /// Recent drinks, led by the chosen one when it came from the full menu, so it can always be un-circled.
    private var choices: [Recipe] {
        guard let recipe = model.recipe, !model.recent.contains(where: { $0.id == recipe.id }) else { return model.recent }
        return [recipe] + model.recent
    }

    public var body: some View {
        InkScroll {
            VStack(alignment: .leading, spacing: 0) {
                if model.recipe != nil, draft.photo == nil {
                    nameBlock.padding(.top, 16)
                    quickPhoto.padding(.top, 12)
                    if !model.isEditing {
                        Text(verbatim: L10n.tr("照片、评价和笔记都可不填，先记下这一杯。"))
                            .font(InkFont.caption(13)).foregroundStyle(theme.inkSoft).padding(.top, 6)
                    }
                } else {
                    photo
                    nameBlock.padding(.top, 22)
                }
                dateEditorPanel
                if canChoose {
                    picks.padding(.top, 12)
                }
                if let edit = actions.editMeasures, let snapshot = draft.snapshot {
                    Button(action: edit) {
                        HStack {
                            Text(L10n.tr("{0} · {1}杯", snapshot.recipe.versionName, snapshot.servings)).font(InkFont.body(16))
                            Spacer()
                            Text(L10n.tr("核对用量")).font(InkFont.item(15)).foregroundStyle(theme.accent)
                        }.frame(minHeight: 44).contentShape(.rect)
                    }.buttonStyle(.plain).padding(.top, 20).accessibilityIdentifier("log-edit-measures")
                }
                if !model.tweaks.isEmpty {
                    tweaks.padding(.top, 14)
                }
                tagPicker.padding(.top, 24)
                note.padding(.top, 18)
                rating.padding(.top, 26)
                Color.clear.frame(height: 110)
            }
            .padding(.horizontal, 22)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(PaperBackground())
        .safeAreaInset(edge: .bottom) { saveBar }
        .sheetCloseButton(cancel, confirmation: model.isEditing ? L10n.tr("不改了？") : L10n.tr("不记了？"), isPresented: $confirmingCancel) {
            Button(L10n.tr("丢掉"), role: .destructive, action: actions.cancel)
            Button(model.isEditing ? L10n.tr("接着改") : L10n.tr("接着写"), role: .cancel) {}
        } message: {
            Text(model.isEditing ? L10n.tr("刚才改的会丢掉。") : L10n.tr("写的会丢掉。"))
        }
        .interactiveDismissDisabled(hasChanges)
        // Picking a day is usually all a late entry needs; the calendar folds away once it is chosen.
        .onChange(of: JournalDate.dayStart(draft.date)) {
            if dateEditor == .day { withAnimation(Animation.ink(.snappy, reduceMotion: reduceMotion)) { dateEditor = nil } }
        }
    }

    private func cancel() {
        focus = nil
        if hasChanges { confirmingCancel = true } else { actions.cancel() }
    }

    // MARK: Photo

    /// Stands for the photo in the draft; the cache key also carries its size, so a new photo gets a new key.
    private static let draftPhotoID = "draft"

    /// A completed recipe already names the drink. Keep its optional camera within reach without making an empty
    /// photo frame the largest thing on the page, so a quick rating or a one-tap record stays above the fold.
    private var quickPhoto: some View {
        HStack(spacing: 22) {
            if model.isLoadingPhoto { ProgressView().tint(theme.inkSoft) }
            else {
                if let takePhoto = actions.takePhoto {
                    Button(action: takePhoto) {
                        Label(L10n.tr("拍一张"), systemImage: "camera").labelStyle(InkLabelStyle())
                    }.buttonStyle(.inkQuiet)
                }
                Button(action: actions.choosePhoto) {
                    Label(L10n.tr("从相册选"), systemImage: "photo").labelStyle(InkLabelStyle())
                }.buttonStyle(.inkQuiet)
            }
        }
        .frame(minHeight: 44, alignment: .leading)
    }

    /// The page opens on the photo: the camera one tap away, or the picture itself once there is one.
    @ViewBuilder private var photo: some View {
        if let data = draft.photo {
            let landscape = JournalPhotos.isLandscape(data, id: Self.draftPhotoID)
            Color.clear
                .aspectRatio(landscape ? 4 / 3 : 4 / 5, contentMode: .fit)
                .overlay { JournalPhoto(data: data, id: Self.draftPhotoID, side: 420) }
                .clipped()
                .overlay { PhotoCorners(color: theme.ink.opacity(0.88)) }
                // A new photo on its way replaces this one.
                .overlay { if model.isLoadingPhoto { ProgressView().tint(.white) } }
                .overlay(alignment: .bottomTrailing) { photoMenu.padding(10) }
                .accessibilityElement(children: .contain)
                .accessibilityLabel(L10n.tr("这一杯的照片"))
        } else {
            VStack(spacing: 14) {
                if model.isLoadingPhoto {
                    ProgressView().tint(theme.inkSoft)
                } else {
                    if let takePhoto = actions.takePhoto {
                        Button(action: takePhoto) {
                            VStack(spacing: 10) {
                                Image(systemName: "camera")
                                    .font(.system(size: 24, weight: .regular))
                                    .foregroundStyle(theme.paper)
                                    .frame(width: 64, height: 64)
                                    .background(Circle().fill(theme.ink))
                                Text(L10n.tr("拍一张")).font(InkFont.item(17)).foregroundStyle(theme.ink)
                            }
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                    }
                    Button(actions.takePhoto == nil ? L10n.tr("选一张照片") : L10n.tr("从相册选"), action: actions.choosePhoto)
                        .buttonStyle(.inkQuiet)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 236)
            .background(theme.paperShade.opacity(0.6))
            .overlay { PhotoCorners(color: theme.inkFaint) }
        }
    }

    /// Small, on the photo's corner: take another, pick another, or take it out.
    private var photoMenu: some View {
        PaperMenu {
            if let takePhoto = actions.takePhoto {
                Button(L10n.tr("重拍一张"), systemImage: "camera", action: takePhoto)
            }
            Button(L10n.tr("从相册换一张"), systemImage: "photo.on.rectangle", action: actions.choosePhoto)
            Button(L10n.tr("不要这张"), systemImage: "trash", role: .destructive, action: actions.removePhoto)
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 17, weight: .medium))
                .frame(width: 44, height: 44)
        }
        .buttonStyle(.plain)
        .buttonBorderShape(.circle)
        .accessibilityLabel(L10n.tr("更换照片"))
    }

    // MARK: Name

    private var nameBlock: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let recipe = model.recipe {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(recipe.name)
                        .font(InkFont.title(28))
                        .foregroundStyle(theme.ink)
                        .lineLimit(2)
                        .minimumScaleFactor(0.75)
                    OriginalName(recipe.name, original: recipe.nameEn)
                        .font(InkFont.english(17))
                        .foregroundStyle(theme.inkSoft)
                        .lineLimit(1)
                }
            } else {
                nameField
            }
            dateRow
        }
    }

    private static var namePrompt: String { L10n.tr("这一杯叫什么？") }

    /// The name sits on a ruled line, like the notes below. Long names wrap to a second line in a smaller hand.
    private var nameField: some View {
        Group {
            if isStatic {
                Text(name.isEmpty ? Self.namePrompt : name)
                    .foregroundStyle(name.isEmpty ? promptColor : theme.ink)
                    .lineLimit(2)
            } else {
                TextField(L10n.tr("酒名"), text: $name, prompt: Text(Self.namePrompt).foregroundStyle(promptColor), axis: .vertical)
                    .lineLimit(1...2)
                    .textFieldStyle(.plain)
                    .foregroundStyle(theme.ink)
                    .tint(theme.accent)
                    .focused($focus, equals: .name)
                    .submitLabel(.next)
                    .onChange(of: name) { _, new in keepOnOneLine(new) }
            }
        }
        .font(InkFont.title(name.count > 12 ? 22 : 28))
        .padding(.bottom, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) { HandRule(seed: 83, color: theme.inkFaint) }
    }

    /// A name is one line of words: return moves on to the note, pasted line breaks become spaces.
    private func keepOnOneLine(_ text: String) {
        guard text.contains(where: \.isNewline) else { return }
        let pressedReturn = text.last?.isNewline == true
        name = text.split(whereSeparator: \.isNewline).joined(separator: " ")
        if pressedReturn { focus = .note }
    }

    /// "今天 ⌄ · 21:40 ⌄": the day and the time open their own pickers, so changing one never folds the other away.
    private var dateRow: some View {
        let day = JournalDate.relativeDay(draft.date, today: model.today) ?? JournalDate.dayLine(draft.date)
        let time = JournalDate.time(draft.date)
        return HStack(spacing: 0) {
            dateButton(.day, Text(day))
                .accessibilityLabel(L10n.tr("日期：{0}", day))
            Text("·").padding(.horizontal, 6).accessibilityHidden(true)
            dateButton(.time, Text(time))
                .accessibilityLabel(L10n.tr("时间：{0}", time))
        }
        .font(InkFont.caption(14))
        .foregroundStyle(theme.inkSoft)
    }

    private func dateButton(_ editor: DateEditor, _ label: Text) -> some View {
        Button {
            withAnimation(Animation.ink(.snappy, reduceMotion: reduceMotion)) { dateEditor = dateEditor == editor ? nil : editor }
        } label: {
            HStack(spacing: 5) {
                label
                // Sized by the text beside it, so it grows with Dynamic Type.
                Image(systemName: "chevron.down")
                    .fontWeight(.regular)
                    .imageScale(.small)
                    .rotationEffect(.degrees(dateEditor == editor ? 180 : 0))
            }
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHint(L10n.tr("轻点修改"))
    }

    @ViewBuilder private var dateEditorPanel: some View {
        switch dateEditor {
        case .day:
            DatePicker(L10n.tr("日期"), selection: $draft.date, in: ...Date.now, displayedComponents: .date)
                .datePickerStyle(.graphical)
                .labelsHidden()
                .tint(theme.accent)
                .padding(.top, 12)
                .transition(.ink(.opacity.combined(with: .move(edge: .top)), reduceMotion: reduceMotion))
        case .time:
            DatePicker(L10n.tr("时间"), selection: $draft.date, in: ...Date.now, displayedComponents: .hourAndMinute)
                #if os(iOS)
                .datePickerStyle(.wheel)
                #endif
                .labelsHidden()
                .frame(maxWidth: .infinity)
                .transition(.ink(.opacity.combined(with: .move(edge: .top)), reduceMotion: reduceMotion))
        case nil:
            EmptyView()
        }
    }

    // MARK: Sections

    /// Drinks as words to circle; circling one again lets it go, back to the user's own name.
    private var picks: some View {
        VStack(alignment: .leading, spacing: 2) {
            if !model.recent.isEmpty {
                Text(L10n.tr("最近调过")).font(InkFont.caption(13.5)).foregroundStyle(theme.inkSoft)
            }
            WordFlow(lineSpacing: 4) {
                ForEach(choices) { recipe in
                    let selected = model.recipe?.id == recipe.id
                    CircleChoice(recipe.name, selected: selected) { actions.choose(selected ? nil : recipe) }
                }
                if let browse = actions.browse {
                    Button(action: browse) {
                        HStack(spacing: 4) {
                            Text(model.recipe == nil ? L10n.tr("从酒单里挑") : L10n.tr("换一杯"))
                            Image(systemName: "arrow.forward").fontWeight(.regular)
                        }
                    }
                    .buttonStyle(.inkQuiet)
                }
            }
            .padding(.horizontal, -14)
            .sensoryFeedback(.selection, trigger: model.recipe?.id)
        }
    }

    /// What changed from `base` to `made`, a line each: "糖浆 15 ml → 20 ml", or "糖浆 加了 5 ml" for a new one.
    public static func tweaks(from base: RecipeSnapshot, to made: RecipeSnapshot, catalog: Catalog) -> [String] {
        TasteFix.tweaks(from: base.recipe.items, to: made.recipe.items, catalog: made.catalog(merging: catalog))
    }

    /// What tasting changed, and whether to make it like this from now on.
    private var tweaks: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(L10n.tr("尝过之后改了")).font(InkFont.caption(13.5)).foregroundStyle(theme.inkSoft)
            ForEach(model.tweaks, id: \.self) { line in
                Text(amounts: line, size: 16).font(InkFont.body(16)).foregroundStyle(theme.ink)
            }
            InkToggle(L10n.tr("下次就按这个比例？"), isOn: $draft.keepsTweaks)
                .accessibilityIdentifier("log-keep-tweaks")
        }
    }

    private var tagPicker: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(L10n.tr("怎么样")).font(InkFont.caption(13.5)).foregroundStyle(theme.inkSoft)
            WordFlow(lineSpacing: 4) {
                ForEach(tags, id: \.self) { tag in
                    CircleChoice(JournalTag(stored: tag).text, selected: draft.tags.contains(tag)) { toggle(tag) }
                }
            }
            .padding(.horizontal, -14)
            .sensoryFeedback(.selection, trigger: draft.tags)
        }
    }

    private func toggle(_ tag: String) {
        if let index = draft.tags.firstIndex(of: tag) {
            draft.tags.remove(at: index)
        } else {
            draft.tags.append(tag)
        }
    }

    private static var notePrompt: String { L10n.tr("写两句：味道、比例、和谁一起喝……") }

    private var note: some View {
        Group {
            if isStatic {
                // ImageRenderer cannot draw text fields; show what the field would.
                Text(draft.note.isEmpty ? Self.notePrompt : draft.note)
                    .foregroundStyle(draft.note.isEmpty ? promptColor : theme.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                TextField(L10n.tr("笔记"), text: $draft.note, prompt: Text(Self.notePrompt).foregroundStyle(promptColor), axis: .vertical)
                    .textFieldStyle(.plain)
                    .foregroundStyle(theme.ink)
                    .tint(theme.accent)
                    .focused($focus, equals: .note)
            }
        }
        .ruledPaper(minLines: 3)
        // The empty lines below the text are part of the page too. The tap sits behind the field,
        // so placing the cursor and selecting words inside it still work.
        .background {
            Color.clear
                .contentShape(.rect)
                .onTapGesture { focus = .note }
        }
    }

    /// For those who keep score: one quiet line at the end.
    private var rating: some View {
        HStack(spacing: 10) {
            Text(L10n.tr("打个分")).font(InkFont.caption(13.5)).foregroundStyle(theme.inkSoft)
            JournalStarPicker(rating: $draft.rating, size: 22)
            Text(Self.verdicts[min(max(draft.rating, 0), 5)])
                .font(InkFont.caption(13.5))
                .foregroundStyle(theme.inkSoft)
                .contentTransition(.opacity)
                .animation(Animation.ink(.snappy, reduceMotion: reduceMotion), value: draft.rating)
                .accessibilityHidden(true)
        }
    }

    static var verdicts: [String] { ["", L10n.tr("不太行"), L10n.tr("还行"), L10n.tr("不错"), L10n.tr("很好喝"), L10n.tr("完美的一杯")] }

    private var saveBar: some View {
        Button(action: actions.save) {
            Label(model.isEditing ? L10n.tr("保存修改") : L10n.tr("记下这一杯"), systemImage: "checkmark").labelStyle(InkLabelStyle())
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.ink)
        .disabled(!canSave)
        .accessibilityHint(canSave ? "" : model.isLoadingPhoto ? L10n.tr("照片还在处理") : L10n.tr("先写下这一杯的名字"))
        .padding(.horizontal, 22)
        .padding(.top, 14)
        .padding(.bottom, 8)
        .background {
            // Same paper as the page, fading in, so the bar has no visible edge.
            PaperBackground()
                .mask(LinearGradient(colors: [.clear, .black, .black], startPoint: .top, endPoint: .bottom))
                .ignoresSafeArea()
        }
    }
}

extension TasteFix {
    static func tweaks(from base: [RecipeItem], to made: [RecipeItem], catalog: Catalog) -> [String] {
        TasteFix.changes(from: base, to: made).map { change in
            let name = catalog[change.ingredient]?.name ?? change.ingredient.rawValue
            let now = Serving.comparison(change.to, against: change.from)
            return change.from.map { L10n.tr("{0} {1} → {2}", name, Serving.comparison($0, against: change.to), now) } ?? L10n.tr("{0} 加了 {1}", name, now)
        }
    }
}
