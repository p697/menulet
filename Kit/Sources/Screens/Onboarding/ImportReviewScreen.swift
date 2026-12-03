import Catalog
import Ink
import SwiftUI

/// "搬来我的酒柜": a cabinet kept in another app, read off its screenshots or a pasted list, for the user to confirm
/// before it is circled. Everything is read on the phone. Present it in a `NavigationStack`, which carries the close button.
public struct ImportReviewScreen: View {
    public enum Stage: Sendable {
        /// What to bring, and how.
        case start
        case reading
        case done
    }

    public struct Model: Sendable {
        public var stage: Stage
        /// The first screenshot, in the viewfinder while reading.
        public var photo: Image?
        public var candidates: [ScanCandidate]
        /// Lines that read like an item but name nothing the catalog knows, as written.
        public var unread: [String]

        public init(stage: Stage, photo: Image? = nil, candidates: [ScanCandidate] = [], unread: [String] = []) {
            self.stage = stage
            self.photo = photo
            self.candidates = candidates
            self.unread = unread
        }
    }

    public struct Actions {
        public var chooseScreenshots: () -> Void
        /// Reads the list on the clipboard.
        public var paste: () -> Void
        /// Hands back what to circle, brands as corrected and kinds as picked.
        public var confirm: ([ScanCandidate]) -> Void
        /// Asks which ingredient an unrecognised line is, searching for the line first, and hands it back.
        public var pickIngredient: (String, @escaping (Ingredient) -> Void) -> Void
        /// Leaves without circling anything. Shown top-left.
        public var cancel: () -> Void

        public init(chooseScreenshots: @escaping () -> Void, paste: @escaping () -> Void, confirm: @escaping ([ScanCandidate]) -> Void,
                    pickIngredient: @escaping (String, @escaping (Ingredient) -> Void) -> Void, cancel: @escaping () -> Void) {
            self.chooseScreenshots = chooseScreenshots
            self.paste = paste
            self.confirm = confirm
            self.pickIngredient = pickIngredient
            self.cancel = cancel
        }
    }

    let model: Model
    let actions: Actions
    @State private var choices = ReviewChoices()
    /// Unrecognised lines the user said what they are, in the order they did.
    @State private var named: [(line: String, ingredient: Ingredient)] = []
    @Environment(\.inkTheme) private var theme

    public init(model: Model, actions: Actions) {
        self.model = model
        self.actions = actions
    }

    /// What was read, then the lines the user named.
    private var candidates: [ScanCandidate] {
        model.candidates + named.map { ScanCandidate(id: "line|" + $0.line, ingredient: $0.ingredient, brand: nil, evidence: $0.line, alreadyOwned: false) }
    }

    private var unread: [String] { model.unread.filter { line in !named.contains { $0.line == line } } }

    /// A list is the user's own: even what was only read as far as its kind is ticked, marked for a look.
    private var chosen: [ScanCandidate] { choices.chosen(from: candidates, ticksUnsure: true) }

    public var body: some View {
        Group {
            switch model.stage {
            case .start: start
            case .reading: ScanReviewScanning(title: L10n.tr("正在读截图"), photo: model.photo)
            case .done where model.candidates.isEmpty && model.unread.isEmpty: empty
            case .done: results
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .sheetCloseButton(actions.cancel)
        .background(PaperBackground())
        .onChange(of: model.stage) { _, stage in
            guard stage == .done else { return }
            AccessibilityNotification.Announcement(L10n.count("读到 {0} 样", model.candidates.count)).post()
        }
    }

    // MARK: Start

    private var start: some View {
        InkScroll {
            VStack(alignment: .leading, spacing: 0) {
                PageHeader(L10n.tr("搬来我的酒柜"), english: "Bring your bar") {
                    Text(verbatim: L10n.tr("在原来的 App 里截下酒柜，选进来，一样样认出来给你过目。"))
                }
                shelf.padding(.top, 34)
                VStack(alignment: .leading, spacing: 4) {
                    tip(1, L10n.tr("截「我的酒柜」那一页，不用截配方。"))
                    tip(2, L10n.tr("一页放不下就往下滚，接着截，最多 10 张，重复的会合并。"))
                    tip(3, L10n.tr("记在备忘录里的清单，拷贝了直接粘贴。"))
                }
                .padding(.top, 30)
                Text(verbatim: L10n.tr("全程在手机上识别，截图不会上传。"))
                    .font(InkFont.caption(14))
                    .foregroundStyle(theme.inkSoft)
                    .padding(.top, 18)
                Color.clear.frame(height: 24)
            }
            .padding(.horizontal, 22)
        }
        .inkBottomBar { sourceButtons }
    }

    /// Three bottles on a plank: the cabinet about to move in.
    private var shelf: some View {
        VStack(spacing: 0) {
            HStack(alignment: .bottom, spacing: 18) {
                BottleIllustration(vessel: .tallBottle, color: "#DCE8E4", seed: 31).frame(height: 80)
                BottleIllustration(vessel: .squareBottle, color: "#C7843A", seed: 32).frame(height: 70)
                BottleIllustration(vessel: .slimBottle, color: "#B8452F", seed: 33).frame(height: 84)
            }
            ShelfPlank(seed: 34).frame(width: 190, height: ShelfPlank.height)
        }
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
    }

    private var sourceButtons: some View {
        ButtonPair {
            Button(action: actions.chooseScreenshots) {
                Label(L10n.tr("选截图"), systemImage: "photo.on.rectangle").labelStyle(InkLabelStyle()).frame(maxWidth: .infinity)
            }
        } secondary: {
            Button(action: actions.paste) {
                Label(L10n.tr("粘贴清单"), systemImage: "doc.on.clipboard").labelStyle(InkLabelStyle()).frame(maxWidth: .infinity)
            }
        }
    }

    private func tip(_ number: Int, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Text("\(number)")
                .font(InkFont.hand(26))
                .foregroundStyle(theme.accent)
                .frame(width: 18)
            Text(verbatim: text)
                .font(InkFont.body(17))
                .foregroundStyle(theme.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 5)
        .accessibilityElement(children: .combine)
    }

    // MARK: Nothing read

    private var empty: some View {
        InkScroll {
            VStack(alignment: .leading, spacing: 0) {
                PageHeader(L10n.tr("没读到酒")) {
                    Text(verbatim: L10n.tr("没认出酒和材料。换几张截图，或者拷贝一份文字清单再粘贴。"))
                }
                shelf.opacity(0.5).padding(.top, 34)
                Color.clear.frame(height: 24)
            }
            .padding(.horizontal, 22)
        }
        .inkBottomBar { sourceButtons }
    }

    // MARK: Results

    private var results: some View {
        InkScroll {
            VStack(alignment: .leading, spacing: 0) {
                PageHeader {
                    CountText("读到 {0} 样", count: candidates.count, numberFont: InkFont.hand(52), numberColor: theme.accent)
                        .font(InkFont.display())
                } subtitle: {
                    Text(verbatim: L10n.tr("认错的点一下划掉，其余的放进酒柜。"))
                }
                HandRule(seed: 88, color: theme.ink.opacity(0.7))
                    .padding(.top, 22)
                    .padding(.bottom, 4)
                ForEach(candidates) { candidate in
                    ScanCandidateRow(candidate: candidate, choices: $choices, ticksUnsure: true,
                                     evidence: L10n.tr("清单上写着 {0}", candidate.evidence), unsureNote: L10n.tr("需确认")) {}
                }
                if !unread.isEmpty { unreadLines.padding(.top, 30) }
                Color.clear.frame(height: 24)
            }
            .padding(.horizontal, 22)
        }
        .inkBottomBar {
            Button { actions.confirm(chosen) } label: {
                Text(chosen.isEmpty ? L10n.tr("都不放了") : L10n.count("放进酒柜 {0} 样", chosen.count))
                    .contentTransition(.numericText(value: Double(chosen.count)))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.ink)
            .animation(.snappy, value: chosen.count)
        }
        .sensoryFeedback(.selection, trigger: choices.flipped)
    }

    /// What was read but not recognised, as written, each with a way to say what it is.
    private var unreadLines: some View {
        VStack(alignment: .leading, spacing: 6) {
            MenuSectionHeader(L10n.count("没认出的 {0} 行", unread.count), english: "Not recognized")
            ForEach(unread, id: \.self) { line in
                HStack(alignment: .center, spacing: 12) {
                    Text(line)
                        .font(InkFont.body(16))
                        .foregroundStyle(theme.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    Button(L10n.tr("选一个")) {
                        actions.pickIngredient(line) { ingredient in named.append((line, ingredient)) }
                    }
                    .buttonStyle(.inkQuiet)
                    .accessibilityLabel(L10n.tr("「{0}」是哪一样", line))
                }
                .frame(minHeight: 44)
            }
        }
    }
}

/// A list pasted as text: one thing to a line, or several to a line ("gin, vodka、campari").
public enum PastedList {
    public static func lines(in text: String) -> [String] {
        text.split(whereSeparator: { separators.contains($0) || $0.isNewline })
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    private static let separators: Set<Character> = [",", "，", "、", ";", "；", "|"]
}
