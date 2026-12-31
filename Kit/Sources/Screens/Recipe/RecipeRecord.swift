import Catalog
import Engine
import Ink
import SwiftUI

/// The written record for a new cup or an existing recipe.
public struct RecipeRecord: View {
    public struct Model {
        public var catalog: Catalog
        /// Why the last save did not go through.
        public var error: String?
        public var confirmingPaste: Bool

        public init(catalog: Catalog, error: String? = nil, confirmingPaste: Bool = false) {
            self.catalog = catalog
            self.error = error
            self.confirmingPaste = confirmingPaste
        }
    }

    public struct Actions {
        public var save: () -> Void
        /// Called straight away when nothing changed, otherwise after the user agrees to drop the changes.
        public var cancel: () -> Void
        /// Opens the ingredient picker; the app appends the pick to `draft.items`.
        public var addIngredient: () -> Void
        /// Deletes the user's own version, after they confirm. Nil hides the button.
        public var delete: (() -> Void)?
        /// Only offered when composing a new recipe; the app parses this explicit system paste locally.
        public var paste: ((String) -> Void)?
        public var replacePaste: () -> Void
        public var cancelPaste: () -> Void
        public var choosePastedIngredient: (RecipeText.Line) -> Void

        public init(save: @escaping () -> Void, cancel: @escaping () -> Void, addIngredient: @escaping () -> Void,
                    delete: (() -> Void)? = nil, paste: ((String) -> Void)? = nil,
                    replacePaste: @escaping () -> Void = {}, cancelPaste: @escaping () -> Void = {},
                    choosePastedIngredient: @escaping (RecipeText.Line) -> Void = { _ in }) {
            self.save = save
            self.cancel = cancel
            self.addIngredient = addIngredient
            self.delete = delete
            self.paste = paste
            self.replacePaste = replacePaste
            self.cancelPaste = cancelPaste
            self.choosePastedIngredient = choosePastedIngredient
        }
    }

    private enum Field: Hashable { case name, version, steps }

    let model: Model
    let actions: Actions
    @Binding var draft: RecipeDraft
    @State private var original: RecipeDraft
    @State private var showingPaste = false
    @State private var pastedText: String?
    @State private var showsMore = false
    @State private var measuring: EditableMeasure.ID?
    @State private var confirmingCancel = false
    @State private var confirmingDelete = false
    @State private var partSize = ""
    @FocusState private var focus: Field?
    @State private var wide = false
    @State private var fold: ClosedRange<CGFloat>?
    nonisolated private static let columnThreshold: CGFloat = 780
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.inkTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isStaticRender) private var isStatic

    public init(model: Model, draft: Binding<RecipeDraft>, actions: Actions) {
        self.model = model
        _draft = draft
        self.actions = actions
        _original = State(initialValue: draft.wrappedValue)
    }

    private var hasChanges: Bool { draft != original }
    private var promptColor: Color { theme.inkSoft.opacity(0.75) }

    public var body: some View {
        InkScroll {
            PaperColumns(enabled: !typeSize.isAccessibilitySize, breakpoint: Self.columnThreshold, fold: fold) {
                VStack(alignment: .leading, spacing: 0) {
                    stage
                    nameBlock.padding(.horizontal, 22).padding(.top, 6)
                }
                VStack(alignment: .leading, spacing: 0) {
                    ingredients.padding(.horizontal, 22).padding(.top, 26)
                    RecipeFinish(draft: $draft, catalog: model.catalog).padding(.top, 18)
                    methods.padding(.horizontal, 22).padding(.top, 26)
                    steps.padding(.horizontal, 22).padding(.top, 22)
                    more.padding(.horizontal, 22).padding(.top, 22)
                    if actions.delete != nil {
                        Button(L10n.tr("删除这个版本"), role: .destructive) { confirmingDelete = true }
                            .buttonStyle(.inkQuiet)
                            .confirmationDialog(L10n.tr("删除这个版本？已记录的配方仍会保留。"), isPresented: $confirmingDelete, titleVisibility: .visible) {
                                Button(L10n.tr("删除版本"), role: .destructive) { actions.delete?() }
                            }
                            .padding(.horizontal, 22)
                            .padding(.top, 30)
                    }
                    Color.clear.frame(height: 110)
                }
            }
            .onGeometryChange(for: Bool.self) { $0.size.width >= Self.columnThreshold } action: { wide = $0 }
            .frame(maxWidth: 1140)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .readsFold($fold, leaving: 320)
        .background(PaperBackground())
        .safeAreaInset(edge: .bottom) { saveBar }
        .sheetCloseButton(cancel, confirmation: L10n.tr("放弃这次编辑？"), isPresented: $confirmingCancel) {
            Button(L10n.tr("放弃编辑"), role: .destructive, action: actions.cancel)
        } message: { EmptyView() }
        .inkToolbar {
            if let paste = actions.paste {
                ToolbarItem(placement: .primaryAction) {
                    Button { showingPaste = true } label: {
                        Image(systemName: "list.clipboard").foregroundStyle(theme.ink)
                            .frame(width: 44, height: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L10n.tr("粘贴清单"))
                    .sheet(isPresented: $showingPaste, onDismiss: {
                        if let pastedText { paste(pastedText); self.pastedText = nil }
                    }) {
                        HStack {
                            PasteButton(payloadType: String.self) { values in
                                focus = nil
                                pastedText = values.joined(separator: "\n")
                                showingPaste = false
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("recipe.paste")
                            Spacer()
                            InkCloseButton { showingPaste = false }
                        }
                        .padding(22)
                        .presentationDetents([.height(120)])
                        .presentationBackground { PaperBackground() }
                    }
                    .tint(theme.ink)
                    .accessibilityIdentifier("recipe.more")
                    .confirmationDialog(L10n.tr("用粘贴的配方替换当前内容？"),
                                        isPresented: Binding(get: { model.confirmingPaste }, set: { if !$0 { actions.cancelPaste() } }), titleVisibility: .visible) {
                        Button(L10n.tr("替换"), role: .destructive, action: actions.replacePaste)
                        Button(L10n.tr("先不了"), role: .cancel, action: actions.cancelPaste)
                    }
                }
            }
        }
        .interactiveDismissDisabled(hasChanges)
    }

    private func cancel() {
        focus = nil
        if hasChanges { confirmingCancel = true } else { actions.cancel() }
    }

    // MARK: Drink

    private var stage: some View {
        let spec = draft.spec(catalog: model.catalog)
        return DrinkIllustration(spec)
            .frame(maxWidth: .infinity)
            .frame(height: wide && !typeSize.isAccessibilitySize ? 360 : 184)
            .accessibilityElement()
            .accessibilityLabel(([spec.glass.name, spec.ice.name] + spec.garnish.map(\.name)).joined(separator: L10n.listSeparator))
    }

    // MARK: Name

    private var nameBlock: some View {
        VStack(spacing: 2) {
            line(L10n.tr("酒名"), prompt: L10n.tr("这一杯叫什么？"), text: $draft.name, field: .name, id: "recipe-name",
                 font: InkFont.title(draft.name.count > 12 ? 22 : 28))
            // A version of a drink on the menu goes by its version name, right under the drink's.
            if draft.isVersion {
                line(L10n.tr("版本名称"), prompt: L10n.tr("版本名称"), text: $draft.versionName, field: .version, id: "recipe-version-name",
                     font: InkFont.body(16))
                    .padding(.horizontal, 60)
                    .padding(.top, 6)
            }
        }
    }

    /// One line of writing on a hand-drawn rule. Static renders show the text, since they cannot draw fields.
    private func line(_ label: String, prompt: String, text: Binding<String>, field: Field, id: String, font: Font) -> some View {
        Group {
            if isStatic {
                Text(text.wrappedValue.isEmpty ? prompt : text.wrappedValue)
                    .foregroundStyle(text.wrappedValue.isEmpty ? promptColor : theme.ink)
                    .frame(maxWidth: .infinity)
            } else {
                TextField(label, text: text, prompt: Text(prompt).foregroundStyle(promptColor))
                    .textFieldStyle(.plain)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(theme.ink)
                    .tint(theme.accent)
                    .focused($focus, equals: field)
                    .submitLabel(.done)
                    .accessibilityIdentifier(id)
            }
        }
        .font(font)
        .padding(.bottom, 4)
        .overlay(alignment: .bottom) { HandRule(seed: InkRandom.hash(label), color: theme.inkFaint) }
    }

    // MARK: Ingredients

    private var ingredients: some View {
        VStack(alignment: .leading, spacing: 2) {
            caption(L10n.tr("材料 · 每杯用量"))
            ForEach($draft.items) { $item in
                MeasureLine(item: $item, catalog: model.catalog, editing: Binding(
                    get: { measuring == item.id },
                    set: { measuring = $0 ? item.id : nil }
                )) {
                    let id = item.id
                    withAnimation(Animation.ink(.snappy, reduceMotion: reduceMotion)) { draft.items.removeAll { $0.id == id } }
                }
                .transition(.opacity)
            }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.35), value: draft.items.map(\.id))
            pastedLines
            Button {
                focus = nil
                actions.addIngredient()
            } label: {
                Label(L10n.tr("添加材料"), systemImage: "plus").labelStyle(InkLabelStyle())
                    .font(InkFont.item(16))
                    .foregroundStyle(theme.accent)
                    .frame(minHeight: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("recipe.add-ingredient")
        }
    }

    private var pastedLines: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(draft.pastedLines) { line in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Button { actions.choosePastedIngredient(line) } label: {
                        HStack(spacing: 8) {
                            HandRing(color: theme.accent).frame(width: 20, height: 20).accessibilityHidden(true)
                            Text(verbatim: line.text).font(InkFont.body(16)).foregroundStyle(theme.ink)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(minHeight: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint(L10n.tr("选一种材料"))
                    Spacer(minLength: 0)
                    Button(L10n.tr("删掉"), systemImage: "xmark") { draft.pastedLines.removeAll { $0.id == line.id } }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.plain)
                        .foregroundStyle(theme.inkSoft)
                        .frame(minWidth: 44, minHeight: 44)
                }
            }
            if draft.pastedLines.contains(where: { $0.parts != nil }) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(verbatim: partQuestion)
                        .font(InkFont.body(16)).foregroundStyle(theme.ink)
                    HStack {
                        TextField(VolumeUnit.showsOunces ? "oz" : "ml", text: $partSize)
                        #if os(iOS)
                            .keyboardType(.decimalPad)
                        #endif
                            .font(InkFont.hand(26))
                            .textFieldStyle(.plain)
                            .frame(maxWidth: 100)
                            .accessibilityLabel(partQuestion)
                        InkConfirmButton {
                            if let ml = validPartSize { draft.resolveParts(millilitres: ml) }
                        }
                        .frame(minWidth: 44, minHeight: 44)
                        .buttonStyle(.inkQuiet)
                        .disabled(validPartSize == nil)
                        .accessibilityIdentifier("recipe.part.done")
                    }
                }
                .padding(.vertical, 8)
            }
        }
    }

    private var partQuestion: String { VolumeUnit.showsOunces ? L10n.tr("一份等于多少 oz？") : L10n.tr("一份等于多少 ml？") }

    /// What one part comes to in millilitres, typed in the unit the other amounts on the page are written in.
    private var validPartSize: Double? {
        guard let typed = L10n.decimal(partSize) else { return nil }
        let ml = RecipeDraft.partSize(typed, ounces: VolumeUnit.showsOunces)
        guard ml.isFinite, ml > 0,
              draft.pastedLines.allSatisfy({ $0.parts == nil || $0.resolvedAmount(partMillilitres: ml) != nil }) else { return nil }
        return ml
    }

    // MARK: Method and steps

    private var methods: some View {
        VStack(alignment: .leading, spacing: 6) {
            caption(L10n.tr("调法"))
            WordFlow(lineSpacing: 0) {
                ForEach(Method.allCases, id: \.self) { method in
                    CircleChoice(method.name, selected: draft.method == method) { draft.method = method }
                }
            }
            .padding(.horizontal, -14)
            .sensoryFeedback(.selection, trigger: draft.method)
        }
    }

    private var steps: some View {
        VStack(alignment: .leading, spacing: 4) {
            caption(L10n.tr("做法"))
            Group {
                let prompt = L10n.tr("每行写一步。不写也行，保存时按调法补上基本步骤。")
                if isStatic {
                    Text(draft.steps.isEmpty ? prompt : draft.steps)
                        .foregroundStyle(draft.steps.isEmpty ? promptColor : theme.ink)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    TextField(L10n.tr("做法"), text: $draft.steps, prompt: Text(prompt).foregroundStyle(promptColor), axis: .vertical)
                        .textFieldStyle(.plain)
                        // Three lines from the start, so the whole prompt can be read.
                        .lineLimit(3...)
                        .foregroundStyle(theme.ink)
                        .tint(theme.accent)
                        .focused($focus, equals: .steps)
                        .accessibilityIdentifier("recipe-steps")
                }
            }
            .font(InkFont.body(16))
            .ruledPaper(minLines: 3)
            .background {
                Color.clear.contentShape(.rect).onTapGesture { focus = .steps }
            }
        }
    }

    // MARK: More

    private var more: some View {
        VStack(alignment: .leading, spacing: 14) {
            Button {
                withAnimation(Animation.ink(.snappy, reduceMotion: reduceMotion)) { showsMore.toggle() }
            } label: {
                HStack(spacing: 6) {
                    Text(L10n.tr("更多信息"))
                    Image(systemName: "chevron.down").imageScale(.small).rotationEffect(.degrees(showsMore ? 180 : 0))
                }
                .font(InkFont.caption(14))
                .foregroundStyle(theme.inkSoft)
                .frame(minHeight: 44)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            if showsMore {
                VStack(alignment: .leading, spacing: 16) {
                    UnderlineField(L10n.tr("英文名（选填）"), text: $draft.nameEn, font: InkFont.body(16))
                    if !draft.isVersion { UnderlineField(L10n.tr("版本名称"), text: $draft.versionName, font: InkFont.body(16)) }
                    UnderlineField(L10n.tr("一句话描述（选填）"), text: $draft.tagline, font: InkFont.body(16))
                    UnderlineField(L10n.tr("来源链接（选填）"), text: $draft.sourceURL, font: InkFont.body(16))
                    #if os(iOS)
                        .textInputAutocapitalization(.never)
                        .keyboardType(.URL)
                    #endif
                    if draft.hasInvalidSource {
                        Text(L10n.tr("来源链接需要以 https:// 或 http:// 开头。")).font(InkFont.caption(13)).foregroundStyle(theme.accent)
                    }
                    UnderlineField(L10n.tr("作者或出处（选填）"), text: $draft.sourceNote, font: InkFont.body(16))
                }
                .transition(.ink(.opacity.combined(with: .move(edge: .top)), reduceMotion: reduceMotion))
            }
        }
    }

    private func caption(_ text: String) -> some View {
        Text(text).font(InkFont.caption(13.5)).foregroundStyle(theme.inkSoft)
    }

    // MARK: Save

    private var canSave: Bool { draft.isValid && !draft.hasInvalidSource }

    private var saveHint: String {
        if !draft.hasName { return L10n.tr("先写下这一杯的名字") }
        if !draft.pastedLines.isEmpty { return L10n.tr("先核对粘贴的材料和用量") }
        if draft.items.isEmpty { return L10n.tr("至少加一样材料") }
        if !draft.isValid { return L10n.tr("用量要写成大于 0 的数字") }
        if draft.hasInvalidSource { return L10n.tr("来源链接需要以 https:// 或 http:// 开头。") }
        return ""
    }

    private var saveBar: some View {
        VStack(spacing: 8) {
            if let error = model.error {
                Text(error).font(InkFont.caption(13)).foregroundStyle(theme.accent).multilineTextAlignment(.center)
            }
            Button(action: actions.save) {
                Label(actions.delete != nil ? L10n.tr("保存修改") : L10n.tr("保存"), systemImage: "checkmark")
                    .labelStyle(InkLabelStyle())
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.ink)
            .disabled(!canSave)
            .accessibilityIdentifier("recipe-save")
            .accessibilityHint(saveHint)
            .frame(maxWidth: 480)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 22)
        .padding(.top, 14)
        .padding(.bottom, 8)
        .background {
            // Fades the page out under the button; taps fall through it to the page.
            PaperBackground()
                .mask(LinearGradient(colors: [.clear, .black, .black], startPoint: .top, endPoint: .bottom))
                .ignoresSafeArea()
                .allowsHitTesting(false)
        }
    }
}

/// "金酒 ········ 45 ml": an ingredient line written like the menu. The amount opens a small editor: the number, its
/// unit, whether it can be left out, and taking the line away.
private struct MeasureLine: View {
    @Binding var item: EditableMeasure
    let catalog: Catalog
    @Binding var editing: Bool
    let remove: () -> Void
    /// Taking the line away waits for its editor to close: the editor reads the line until it has gone.
    @State private var removing = false
    @FocusState private var amountFocused: Bool
    @Environment(\.inkTheme) private var theme

    private var name: String { catalog[item.ingredient]?.name ?? item.ingredient.rawValue }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(name).font(InkFont.item(17)).foregroundStyle(theme.ink)
            if item.optional {
                Text(L10n.tr("可省略")).font(InkFont.caption(12)).foregroundStyle(theme.inkSoft)
            }
            LeaderDots()
                .alignmentGuide(.firstTextBaseline) { d in d[.bottom] - 2 }
                .frame(minWidth: 10)
            // Written like the recipe page's amounts, underlined to say it can be changed.
            Button { editing = true } label: {
                Text(amounts: item.item.map { Serving.text(for: $0.amount, ounces: item.ounces) } ?? "?", size: 16)
                    .font(InkFont.body(16))
                    .monospacedDigit()
                    .foregroundStyle(item.item == nil ? theme.accent : theme.ink)
                    .overlay(alignment: .bottom) { HandUnderline(color: theme.inkFaint, seed: 71).offset(y: 6) }
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L10n.tr("{0}用量", name))
            .accessibilityValue(item.item.map { Serving.text(for: $0.amount, ounces: item.ounces, spoken: true) } ?? "")
            .sheet(isPresented: $editing) {
                editor.presentationDetents([.height(310), .large]).presentationBackground { PaperBackground() }
            }
        }
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(name).font(InkFont.item(17)).foregroundStyle(theme.ink)
                Spacer()
                InkConfirmButton { editing = false }
            }
            HStack(spacing: 10) {
                TextField(L10n.tr("用量"), text: $item.amount)
                #if os(iOS)
                    .keyboardType(.decimalPad)
                #endif
                    .font(InkFont.hand(28))
                    .foregroundStyle(theme.ink)
                    .tint(theme.accent)
                    .focused($amountFocused)
                    .frame(maxWidth: 110)
                    .padding(.bottom, 2)
                    .overlay(alignment: .bottom) { HandRule(seed: 61, color: theme.inkFaint) }
                    .accessibilityLabel(L10n.tr("{0}用量", name))
                MeasureUnitPicker(item: $item).tint(theme.ink)
            }
            if let reading = item.reading {
                Text(amounts: reading, size: 13).font(InkFont.caption(13)).foregroundStyle(theme.inkSoft)
            }
            InkToggle(L10n.tr("可选材料"), isOn: $item.optional)
            Button(L10n.tr("删掉"), systemImage: "trash", role: .destructive) {
                amountFocused = false
                removing = true
                editing = false
            }
            .font(InkFont.body(15))
        }
        .padding(18)
        .frame(width: 290)
        .background(PaperBackground())
        .onAppear { amountFocused = true }
        .onDisappear { if removing { remove() } }
    }
}

/// The units an amount can be written in, each as one of it reads in that line ("1 oz", "1 抖").
public struct MeasureUnitPicker: View {
    @Binding var item: EditableMeasure

    public init(item: Binding<EditableMeasure>) { _item = item }

    public var body: some View {
        PaperMenu(L10n.tr("单位")) {
            ForEach(EditableMeasure.units, id: \.self) { unit in
                Button { item.unit = unit } label: {
                    if item.unit == unit { Label(item.unitLabel(unit), systemImage: "checkmark") }
                    else { Text(item.unitLabel(unit)) }
                }
            }
        } label: {
            Label(item.unitLabel(item.unit), systemImage: "chevron.down").font(InkFont.item(16))
        }
    }
}
