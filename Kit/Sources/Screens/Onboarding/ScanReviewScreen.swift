import Catalog
import Ink
import SwiftUI

/// What the label scanner found, for the user to confirm before it goes into the cabinet.
public struct ScanReviewScreen: View {
    public struct Model: Sendable {
        public var candidates: [ScanCandidate]
        public var isScanning: Bool
        /// The photo being read, shown in the viewfinder meanwhile.
        public var photo: Image?
        /// The model's explanation, including partial or empty results.
        public var note: String?
        public var errorMessage: String?
        public var scanningTitle: String
        /// Whether the original photo is available for retry.
        public var canRetry: Bool
        public var canRetake: Bool

        public init(candidates: [ScanCandidate], isScanning: Bool = false, photo: Image? = nil, note: String? = nil,
                    canRetry: Bool = false, canRetake: Bool = true, errorMessage: String? = nil,
                    scanningTitle: String = L10n.tr("正在读酒标")) {
            self.candidates = candidates
            self.isScanning = isScanning
            self.photo = photo
            self.note = note
            self.errorMessage = errorMessage
            self.scanningTitle = scanningTitle
            self.canRetry = canRetry
            self.canRetake = canRetake
        }
    }

    public struct Actions {
        /// Hands back what to add, brands as corrected and categories as picked. Empty when nothing is new or the user
        /// removed every result; the flow ends either way.
        public var confirm: ([ScanCandidate]) -> Void
        public var retake: () -> Void
        public var addManually: () -> Void
        /// Leaves without adding anything, from any state. Shown top-left.
        public var cancel: () -> Void
        /// Asks which ingredient a bottle read without one is, and hands it back. Such bottles cannot go in before.
        public var pickIngredient: (ScanCandidate, @escaping (Ingredient) -> Void) -> Void
        /// Retries the same photo.
        public var retry: () -> Void

        public init(confirm: @escaping ([ScanCandidate]) -> Void, retake: @escaping () -> Void, addManually: @escaping () -> Void,
                    cancel: @escaping () -> Void, pickIngredient: @escaping (ScanCandidate, @escaping (Ingredient) -> Void) -> Void = { _, _ in },
                    retry: @escaping () -> Void = {}) {
            self.confirm = confirm
            self.retake = retake
            self.addManually = addManually
            self.cancel = cancel
            self.pickIngredient = pickIngredient
            self.retry = retry
        }
    }

    let model: Model
    let actions: Actions
    /// What the user did to the rows. Kept as changes from each row's default, so bottles that arrive later, say from
    /// another photo, start as they should without undoing earlier choices.
    @State private var choices: ReviewChoices
    @Environment(\.inkTheme) private var theme

    /// - Parameter removed: bottles to leave out from the start, say when reopening an earlier review.
    public init(model: Model, actions: Actions, removed: Set<ScanCandidate.ID> = []) {
        self.model = model
        self.actions = actions
        _choices = State(initialValue: ReviewChoices(removed: model.candidates.map(\.id).filter { removed.contains($0) }))
    }

    /// Uncertain readings require an explicit category choice before inclusion.
    private var chosen: [ScanCandidate] { choices.chosen(from: model.candidates, ticksUnsure: false) }
    private var nothingNew: Bool { model.candidates.allSatisfy(\.alreadyOwned) }

    public var body: some View {
        Group {
            if model.isScanning {
                ScanReviewScanning(title: model.scanningTitle, photo: model.photo, note: nil)
            } else if model.candidates.isEmpty {
                emptyState
            } else {
                results
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .sheetCloseButton(actions.cancel)
        .background(PaperBackground())
        .onChange(of: model.isScanning) { _, scanning in
            guard !scanning else { return }
            let count = model.candidates.count
            AccessibilityNotification.Announcement(model.errorMessage != nil ? L10n.tr("识别未完成")
                : count == 0 ? L10n.tr("这张没认出来") : L10n.count("认出了 {0} 样", count)).post()
        }
    }

    // MARK: Results

    private var results: some View {
        InkScroll {
            VStack(alignment: .leading, spacing: 0) {
                if let note = model.note { ScanNote(text: note).padding(.bottom, 12) }
                if visibleCandidates.isEmpty {
                    Text(L10n.tr("都不放了"))
                        .font(InkFont.body(17))
                        .foregroundStyle(theme.inkSoft)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 24)
                }
                ForEach(visibleCandidates) { candidate in
                    PhotoScanCandidateRow(candidate: candidate, choices: $choices) {
                        actions.pickIngredient(candidate) { choices.pick($0, for: candidate.id) }
                    }
                }
                if !choices.removed.isEmpty {
                    Button { choices.undoRemoval() } label: {
                        Label(L10n.tr("撤销删除"), systemImage: "arrow.uturn.backward")
                            .font(InkFont.body(15))
                            .frame(minHeight: 44)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(theme.inkSoft)
                    .accessibilityIdentifier("scan-review-undo")
                    .frame(maxWidth: .infinity)
                }
                Button(L10n.tr("手动添加"), action: actions.addManually)
                    .buttonStyle(.inkQuiet)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 16)
                Color.clear.frame(height: 24)
            }
            .padding(.horizontal, 22)
            .padding(.top, 8)
        }
        .accessibilityIdentifier("scan-review-results")
        .inkBottomBar {
            ButtonPair {
                Button { actions.confirm(chosen) } label: {
                    Text(confirmTitle)
                        .contentTransition(.numericText(value: Double(chosen.count)))
                        .frame(maxWidth: .infinity)
                }
                .animation(.snappy, value: chosen.count)
            } secondary: {
                retakeButton
            }
        }
        .sensoryFeedback(.selection, trigger: choices.removed)
    }

    private var visibleCandidates: [ScanCandidate] { choices.visible(from: model.candidates) }

    private var confirmTitle: String {
        if !chosen.isEmpty { return L10n.count("放进酒柜 {0} 样", chosen.count) }
        return nothingNew ? L10n.tr("好的") : L10n.tr("都不放了")
    }

    // MARK: Nothing found

    private var emptyState: some View {
        InkScroll {
            VStack(alignment: .leading, spacing: 0) {
                ScanViewfinder {
                    BottleIllustration(vessel: .roundBottle, color: "#E4DCCB", seed: 12)
                        .frame(width: Viewfinder.bottle.width, height: Viewfinder.bottle.height)
                        .rotationEffect(.degrees(-14))
                        .opacity(0.6)
                        .overlay(alignment: .topTrailing) {
                            Text("?")
                                .font(InkFont.hand(38))
                                .foregroundStyle(theme.inkSoft)
                                .offset(x: 26, y: -10)
                        }
                }
                .frame(maxWidth: .infinity)
                .padding(.top, Viewfinder.top)
                PageHeader(model.errorMessage == nil ? L10n.tr("这张没认出来") : L10n.tr("识别未完成"),
                           subtitle: model.errorMessage == nil && model.note == nil ? L10n.tr("酒标有时不好认，换个拍法再试一次：") : "")
                    .padding(.top, 30)
                if let explanation = model.errorMessage ?? model.note { ScanNote(text: explanation).padding(.top, 12) }
                if model.errorMessage == nil && model.note == nil {
                    VStack(alignment: .leading, spacing: 4) {
                        tip(1, L10n.tr("让酒标正对镜头，占满大半个画面。"))
                        tip(2, L10n.tr("开灯，避开玻璃上的反光。"))
                        tip(3, L10n.tr("一次拍一两瓶，别让瓶子挡住彼此。"))
                    }
                    .padding(.top, 18)
                }
                if model.canRetry {
                    Button(L10n.tr("重新识别"), action: actions.retry)
                        .buttonStyle(.ink)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 22)
                }
                Color.clear.frame(height: 24)
            }
            .padding(.horizontal, 22)
        }
        .inkBottomBar {
            if model.canRetake {
                ButtonPair {
                    retakeButton
                } secondary: {
                    Button(action: actions.addManually) { Text(L10n.tr("手动添加")).frame(maxWidth: .infinity) }
                }
            } else {
                Button(action: actions.addManually) { Text(L10n.tr("手动添加")).frame(maxWidth: .infinity) }
                    .buttonStyle(.ink)
            }
        }
    }

    private var retakeButton: some View {
        Button(action: actions.retake) {
            Label(L10n.tr("再拍一张"), systemImage: "camera").labelStyle(InkLabelStyle()).frame(maxWidth: .infinity)
        }
    }

    private func tip(_ number: Int, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Text("\(number)")
                .font(InkFont.hand(26))
                .foregroundStyle(theme.accent)
                .frame(width: 18)
            Text(text)
                .font(InkFont.body(17))
                .foregroundStyle(theme.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 5)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Choices

/// What the user did to a review's rows: ticks flipped from their default, brands corrected, categories picked.
struct ReviewChoices {
    var flipped: Set<ScanCandidate.ID> = []
    /// Removal order allows undo without losing edited brands or confirmed categories.
    var removed: [ScanCandidate.ID] = []
    var brands: [ScanCandidate.ID: String] = [:]
    var picked: [ScanCandidate.ID: Ingredient] = [:]

    func ingredient(of candidate: ScanCandidate) -> Ingredient? { picked[candidate.id] ?? candidate.ingredient }

    /// The brand as shown and edited: the one read, unless it only repeats the name (金巴利 is both).
    func brand(of candidate: ScanCandidate) -> String {
        brands[candidate.id] ?? candidate.brand.flatMap { $0 == ingredient(of: candidate)?.name ? nil : $0 } ?? ""
    }

    /// Ticked unless the user flipped it: new bottles of a known kind, unsure ones only with `ticksUnsure` or once the
    /// user picked their kind.
    func isTicked(_ candidate: ScanCandidate, ticksUnsure: Bool) -> Bool {
        guard !removed.contains(candidate.id), !candidate.alreadyOwned, ingredient(of: candidate) != nil else { return false }
        let byDefault = ticksUnsure || !candidate.needsReview || picked[candidate.id] != nil
        return byDefault != flipped.contains(candidate.id)
    }

    /// The ticked bottles, with their kind and brand as the user left them.
    func chosen(from candidates: [ScanCandidate], ticksUnsure: Bool) -> [ScanCandidate] {
        candidates.filter { isTicked($0, ticksUnsure: ticksUnsure) }.map { candidate in
            var chosen = candidate
            chosen.ingredient = ingredient(of: candidate)
            let brand = brand(of: candidate).trimmingCharacters(in: .whitespacesAndNewlines)
            chosen.brand = brand.isEmpty ? nil : brand
            return chosen
        }
    }

    func visible(from candidates: [ScanCandidate]) -> [ScanCandidate] {
        candidates.filter { !removed.contains($0.id) }
    }

    mutating func remove(_ id: ScanCandidate.ID) {
        guard !removed.contains(id) else { return }
        removed.append(id)
    }

    mutating func undoRemoval() { _ = removed.popLast() }

    mutating func toggle(_ id: ScanCandidate.ID) { flipped.formSymmetricDifference([id]) }

    /// Picking what a bottle is also ticks it.
    mutating func pick(_ ingredient: Ingredient, for id: ScanCandidate.ID) {
        picked[id] = ingredient
        flipped.remove(id)
    }
}

// MARK: - Rows

/// Photo results have explicit controls; text editing never doubles as a selection gesture.
private struct PhotoScanCandidateRow: View {
    let candidate: ScanCandidate
    @Binding var choices: ReviewChoices
    let pickIngredient: () -> Void
    @Environment(\.inkTheme) private var theme

    private var ingredient: Ingredient? { choices.ingredient(of: candidate) }
    private var name: String { ingredient?.name ?? candidate.brand ?? L10n.tr("选品类") }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Group {
                if let ingredient {
                    BottleIllustration(ingredient)
                } else {
                    BottleIllustration(vessel: .roundBottle, color: "#E4DCCB", seed: InkRandom.hash(candidate.id))
                }
            }
            .frame(width: 40, height: 66)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(name)
                    .font(InkFont.item(18))
                    .foregroundStyle(theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                if candidate.alreadyOwned {
                    let brand = choices.brand(of: candidate)
                    if !brand.isEmpty {
                        Text(brand).font(InkFont.body(15)).foregroundStyle(theme.inkSoft)
                    }
                    Text(L10n.tr("已在酒柜")).font(InkFont.caption(13)).foregroundStyle(theme.inkSoft)
                } else {
                    if let ingredient, ![.fruit, .herb].contains(ingredient.kind) {
                        BrandField(text: Binding(get: { choices.brand(of: candidate) }, set: { choices.brands[candidate.id] = $0 }))
                    }
                    if ingredient == nil {
                        categoryButton(L10n.tr("选品类"))
                    } else if !choices.isTicked(candidate, ticksUnsure: false) {
                        categoryButton(L10n.tr("需确认品类"))
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button { choices.remove(candidate.id) } label: {
                Image(systemName: "trash")
                    .font(.system(size: 20, weight: .regular))
                    .foregroundStyle(theme.inkSoft)
                    .frame(width: 44, height: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L10n.tr("删除识别结果：{0}", choices.brand(of: candidate).isEmpty ? name : choices.brand(of: candidate)))
            .accessibilityIdentifier("scan-review-remove-" + candidate.id)
        }
        .padding(.vertical, 10)
        .accessibilityElement(children: .contain)
    }

    private func categoryButton(_ title: String) -> some View {
        Button(title, action: pickIngredient)
            .font(InkFont.body(15))
            .foregroundStyle(theme.accent)
            .frame(minHeight: 44)
            .buttonStyle(.plain)
    }
}

/// One bottle found: drawing, name, its brand to correct in place, and the text it was read from.
/// New finds toggle between kept and crossed out; one without a kind asks for it; ones already in the cabinet are only shown.
struct ScanCandidateRow: View {
    let candidate: ScanCandidate
    @Binding var choices: ReviewChoices
    let ticksUnsure: Bool
    /// The label or list line it was read from, as the page words it.
    let evidence: String
    /// Said at the row's end while the reading is unsure.
    let unsureNote: String
    let pickIngredient: () -> Void
    @Environment(\.inkTheme) private var theme

    private enum Mark { case kept, crossedOut, unsure, owned }

    private var ingredient: Ingredient? { choices.ingredient(of: candidate) }
    private var isTicked: Bool { choices.isTicked(candidate, ticksUnsure: ticksUnsure) }

    private var mark: Mark {
        if candidate.alreadyOwned { return .owned }
        if isTicked { return .kept }
        // Unsure and never touched: waiting for a look, not crossed out.
        if ingredient == nil || candidate.needsReview && !ticksUnsure && !choices.flipped.contains(candidate.id) { return .unsure }
        return .crossedOut
    }

    var body: some View {
        if candidate.alreadyOwned {
            row
                .accessibilityElement(children: .combine)
                .accessibilityLabel(accessibilityText)
        } else {
            row
                .background {
                    // The whole row toggles; the brand field on it takes its own taps.
                    Button(action: tap) { Color.clear.contentShape(.rect) }
                        .buttonStyle(.plain)
                        .accessibilityLabel(accessibilityText)
                        .accessibilityValue(ingredient == nil ? L10n.tr("选品类") : isTicked ? L10n.tr("放进酒柜") : L10n.tr("已划掉"))
                        .accessibilityAddTraits(ingredient == nil ? [] : .isToggle)
                }
        }
    }

    private func tap() {
        if ingredient == nil { pickIngredient() } else { choices.toggle(candidate.id) }
    }

    private var row: some View {
        HStack(alignment: .center, spacing: 14) {
            Group {
                if let ingredient {
                    BottleIllustration(ingredient)
                } else {
                    BottleIllustration(vessel: .roundBottle, color: "#E4DCCB", seed: InkRandom.hash(candidate.id))
                }
            }
            .frame(width: 40, height: 66)
            .opacity(mark == .crossedOut ? 0.4 : mark == .owned ? 0.7 : 1)
            .allowsHitTesting(false)
            VStack(alignment: .leading, spacing: 4) {
                // What the row's button already says; only the brand field speaks for itself.
                name.allowsHitTesting(false).accessibilityHidden(true)
                if hasBrand, !candidate.alreadyOwned, mark != .crossedOut {
                    BrandField(text: Binding(get: { choices.brand(of: candidate) }, set: { choices.brands[candidate.id] = $0 }))
                } else if let brand = shownBrand {
                    Text(brand).font(InkFont.body(15)).foregroundStyle(theme.inkSoft).lineLimit(1).allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                // Label text as printed, often in capitals: room for a second line.
                Text(evidence)
                    .font(InkFont.caption(13))
                    .foregroundStyle(theme.inkSoft)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .opacity(mark == .crossedOut ? 0.6 : 1)
            Spacer(minLength: 4)
            trailing.allowsHitTesting(false).accessibilityHidden(true)
        }
        .padding(.vertical, 10)
        .contentShape(.rect)
    }

    /// Fresh fruit and herbs come without one.
    private var hasBrand: Bool { ingredient.map { ![.fruit, .herb].contains($0.kind) } ?? false }

    /// The brand as text, where it is not for editing: already at home, or crossed out.
    private var shownBrand: String? {
        let brand = choices.brand(of: candidate)
        return brand.isEmpty || !hasBrand ? nil : brand
    }

    private var name: some View {
        Text(ingredient?.name ?? candidate.brand ?? candidate.evidence)
            .font(InkFont.item(18))
            .foregroundStyle(candidate.alreadyOwned ? theme.inkSoft : theme.ink)
            .fixedSize(horizontal: false, vertical: true)
            .overlay { strike }
    }

    @ViewBuilder private var trailing: some View {
        if ingredient == nil {
            Text(L10n.tr("选品类"))
                .font(InkFont.item(15))
                .foregroundStyle(theme.ink)
                .background(alignment: .bottom) { HandUnderline(color: theme.ink.opacity(0.5), seed: 41).offset(y: 5) }
        } else {
            switch mark {
            case .owned:
                HStack(spacing: 4) {
                    HandCheck(color: theme.inkSoft).frame(width: 13, height: 13)
                    Text(L10n.tr("已在酒柜"))
                }
                .font(InkFont.caption(13))
                .foregroundStyle(theme.inkSoft)
            case .unsure:
                HStack(spacing: 4) {
                    HandRing(color: theme.inkFaint).frame(width: 14, height: 14)
                    Text(unsureNote)
                }
                .font(InkFont.caption(13))
                .foregroundStyle(theme.inkSoft)
            case .kept where candidate.needsReview && ticksUnsure:
                Text(unsureNote).font(InkFont.caption(13)).foregroundStyle(theme.inkSoft)
            default:
                EmptyView()
            }
        }
    }

    /// A quick pen stroke through the name when the user rejects it.
    private var strike: some View {
        InkLine(pen: Pen(width: 1.6, wobble: 0.5, wavelength: 40, taper: 5, overshoot: 2, pressure: 0.3),
                seed: InkRandom.hash(candidate.id), color: theme.ink, progress: mark == .crossedOut ? 1 : 0) { rect in
            var path = Path()
            path.move(to: CGPoint(x: rect.minX - 3, y: rect.midY + 2))
            path.addLine(to: CGPoint(x: rect.maxX + 3, y: rect.midY - 1))
            return path
        }
        .animation(.easeOut(duration: 0.25), value: mark == .crossedOut)
    }

    private var accessibilityText: String {
        var parts = [ingredient?.name ?? candidate.brand ?? candidate.evidence]
        if let brand = shownBrand { parts.append(brand) }
        parts.append(evidence)
        if candidate.alreadyOwned { parts.append(L10n.tr("已在酒柜")) } else if candidate.needsReview { parts.append(unsureNote) }
        return parts.joined(separator: L10n.clauseSeparator)
    }
}

/// A bottle's brand written on a faint line, to correct in place. Empty is fine.
struct BrandField: View {
    @Binding var text: String
    @Environment(\.inkTheme) private var theme
    @Environment(\.isStaticRender) private var isStatic

    var body: some View {
        Group {
            if isStatic {
                Text(text.isEmpty ? L10n.tr("品牌（可不填）") : text)
                    .foregroundStyle(text.isEmpty ? theme.inkSoft.opacity(0.8) : theme.inkSoft)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                TextField(text: $text, prompt: Text(L10n.tr("品牌（可不填）")).foregroundStyle(theme.inkSoft.opacity(0.8))) {
                    Text(L10n.tr("品牌"))
                }
                .textFieldStyle(.plain)
                .foregroundStyle(theme.inkSoft)
                .tint(theme.accent)
                .autocorrectionDisabled()
                .submitLabel(.done)
            }
        }
        .font(InkFont.body(15))
        .frame(maxWidth: 240, minHeight: 30, alignment: .leading)
        .background(alignment: .bottom) { HandUnderline(color: theme.inkFaint, seed: 77).offset(y: 2) }
    }
}

/// One line on how a photo or a list was read, written in the margin under the title.
struct ScanNote: View {
    let text: String
    @Environment(\.inkTheme) private var theme

    var body: some View {
        Text(verbatim: text)
            .font(InkFont.item(15))
            .foregroundStyle(theme.ink)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.leading, 12)
            .overlay(alignment: .leading) {
                InkLine(pen: Pen(width: 1.4, wobble: 0.4, taper: 3, overshoot: 0, pressure: 0.2), seed: 64, color: theme.inkSoft) { rect in
                    var path = Path()
                    path.move(to: CGPoint(x: rect.midX, y: rect.minY + 2))
                    path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY - 2))
                    return path
                }
                .frame(width: 4)
            }
    }
}

// MARK: - Viewfinder

/// Compact illustration metrics for the empty result.
private enum Viewfinder {
    static let bottle = CGSize(width: 56, height: 94)
    static let top: CGFloat = 20
}

/// Four hand-drawn corner brackets, like a camera viewfinder, around its content.
struct ScanViewfinder<Content: View>: View {
    var size = CGSize(width: 150, height: 170)
    @ViewBuilder let content: Content
    @Environment(\.inkTheme) private var theme

    var body: some View {
        ZStack {
            InkLine(pen: Pen(width: 2, wobble: 0.4, taper: 4, overshoot: 0.8, pressure: 0.25), seed: 91, color: theme.ink.opacity(0.8)) { rect in
                let arm = min(rect.width, rect.height) * 0.2
                var path = Path()
                for (corner, dx, dy) in [(CGPoint(x: rect.minX, y: rect.minY), 1.0, 1.0), (CGPoint(x: rect.maxX, y: rect.minY), -1.0, 1.0),
                                         (CGPoint(x: rect.maxX, y: rect.maxY), -1.0, -1.0), (CGPoint(x: rect.minX, y: rect.maxY), 1.0, -1.0)] {
                    path.move(to: CGPoint(x: corner.x, y: corner.y + dy * arm))
                    path.addQuadCurve(to: CGPoint(x: corner.x + dx * arm, y: corner.y), control: corner)
                }
                return path
            }
            content
        }
        .frame(width: size.width, height: size.height)
        .accessibilityHidden(true)
    }
}

/// The photo and reading status sit together in the available space, scrolling only on short screens.
struct ScanReviewScanning: View {
    let title: String
    var photo: Image?
    var note: String?
    @State private var started = Date()
    @Environment(\.inkTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isStaticRender) private var isStatic

    var body: some View {
        GeometryReader { available in
            InkScroll {
                VStack(spacing: 0) {
                    ScanViewfinder(size: CGSize(width: 248, height: 288)) {
                        if let photo {
                            photo
                                .resizable()
                                .scaledToFill()
                                .frame(width: 224, height: 264)
                                .overlay { sweepLine(theme.shine) }
                                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        } else {
                            BottleIllustration(vessel: .squareBottle, color: "#C7843A", seed: 5)
                                .frame(width: 100, height: 168)
                                .frame(width: 224, height: 264)
                                .overlay { sweepLine(theme.ink.opacity(0.7)) }
                        }
                    }
                    VStack(spacing: 10) {
                        Text(title)
                            .font(InkFont.display(30))
                            .foregroundStyle(theme.ink)
                            .accessibilityAddTraits(.isHeader)
                        TimelineView(.periodic(from: started, by: 1)) { context in
                            Text(verbatim: context.date.timeIntervalSince(started) >= 8
                                 ? L10n.tr("有点慢，再等一下") : L10n.tr("正在识别，请稍等"))
                                .font(InkFont.body(16))
                                .foregroundStyle(theme.inkSoft)
                        }
                    }
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityElement(children: .combine)
                    .padding(.top, 32)
                    if let note { ScanNote(text: note).padding(.top, 18) }
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 24)
                .padding(.vertical, 32)
                .frame(minHeight: available.size.height)
            }
        }
    }

    /// Explicit line height and image-relative position keep the sweep inside the rounded photo.
    /// A timeline also works when the photo arrives after the placeholder has started animating.
    private func sweepLine(_ color: Color) -> some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion || isStatic)) { context in
            GeometryReader { proxy in
                let elapsed = context.date.timeIntervalSince(started)
                let progress = reduceMotion || isStatic ? 0.5 : 0.5 - 0.42 * cos(elapsed * .pi / 2)
                Capsule()
                    .fill(color.opacity(0.9))
                    .frame(width: proxy.size.width - 16, height: 2)
                    .shadow(color: color.opacity(0.6), radius: 5)
                    .position(x: proxy.size.width / 2, y: proxy.size.height * progress)
            }
        }
        .accessibilityHidden(true)
    }
}
