import Catalog
import Engine
import Ink
import SwiftUI

/// A hand-written list, kept near the top of the cabinet so it is at hand in the shop.
///
/// Ticking a row crosses it off and moves it under "买到了"; nothing is final yet, and tapping it again puts it back.
/// Crossed-off things move into the cabinet together, in one write, a few seconds after the last tick, when the page goes
/// away, or at once with "放进酒柜". With VoiceOver on there is no timer: the button or leaving the page does it.
struct ShoppingList: View {
    let entries: [ShoppingEntry]
    /// Owned things marked running low that are not on the list yet.
    let runningLow: [Ingredient]
    let showsHint: Bool
    let markBought: (Set<IngredientID>) -> Void
    let remove: (ShoppingEntry) -> Void
    let addRunningLow: () -> Void

    /// Crossed off, in the order they were ticked, waiting to move into the cabinet.
    @State private var bought: [ShoppingEntry] = []
    @State private var isExpanded = false
    @State private var handOff: Task<Void, Never>?
    /// The user's own ticks and unticks, and hand-overs: each says so once, by touch.
    @State private var ticks = 0
    @State private var handOvers = 0
    @Environment(\.inkTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver

    /// Rows shown before "还有 N 样", so a long list does not push the shelves away.
    private static let folded = 3
    /// Long enough to notice a wrong tick and take it back.
    private static let grace: Duration = .seconds(4)

    var body: some View {
        let crossed = Set(bought.map(\.id))
        let toBuy = entries.filter { !crossed.contains($0.id) }
        let folds = !isExpanded && toBuy.count > Self.folded + 1
        let shown = folds ? Array(toBuy.prefix(Self.folded)) : toBuy
        VStack(alignment: .leading, spacing: 0) {
            MenuSectionHeader(L10n.tr("购物清单"), english: "Shopping list", count: toBuy.isEmpty ? nil : toBuy.count)
                .padding(.bottom, 4)
            ForEach(shown) { entry in
                ShoppingRow(entry: entry, isBought: false, toggle: { tick(entry) }, remove: { remove(entry) })
            }
            if folds {
                more(toBuy.count - shown.count)
            }
            if !bought.isEmpty {
                boughtSection
            }
            if !runningLow.isEmpty {
                RunningLowLine(items: runningLow, also: !toBuy.isEmpty, add: addRunningLow)
            }
            if showsHint, !toBuy.isEmpty {
                Text(verbatim: L10n.tr("买到了就勾掉，它会自己搬进酒柜。"))
                    .font(InkFont.caption(13))
                    .foregroundStyle(theme.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 12)
            }
        }
        .sensoryFeedback(.selection, trigger: ticks)
        .sensoryFeedback(.success, trigger: handOvers)
        .onChange(of: entries) {
            // Taken off the list some other way while crossed off: it must not land in the cabinet.
            let ids = Set(entries.map(\.id))
            bought.removeAll { !ids.contains($0.id) }
            if bought.isEmpty { cancelHandOff() }
        }
        .onChange(of: scenePhase) {
            if scenePhase != .active { handOver() }
        }
        .onDisappear(perform: handOver)
    }

    private func more(_ count: Int) -> some View {
        Button {
            withAnimation(Animation.ink(.snappy, reduceMotion: reduceMotion)) { isExpanded = true }
        } label: {
            HStack(spacing: 6) {
                Text(L10n.tr("还有 {0} 样", count))
                Image(systemName: "chevron.down").font(.system(size: 13, weight: .regular))
            }
            .font(InkFont.body(15))
            .foregroundStyle(theme.inkSoft)
            .padding(.leading, ShoppingRow.nameInset)
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L10n.tr("还有 {0} 样，展开", count))
    }

    private var boughtSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 8) {
                Text(L10n.tr("买到了"))
                    .font(InkFont.caption(13))
                    .foregroundStyle(theme.inkSoft)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                Button(L10n.tr("放进酒柜"), action: handOver)
                    .buttonStyle(.inkQuiet)
                    .padding(.trailing, -12)
                    .accessibilityHint(L10n.tr("把买到的这几样放进酒柜"))
            }
            .padding(.top, 10)
            ForEach(bought) { entry in
                ShoppingRow(entry: entry, isBought: true, toggle: { untick(entry) }, remove: nil)
            }
        }
    }

    private func tick(_ entry: ShoppingEntry) {
        withAnimation(Animation.ink(.snappy, reduceMotion: reduceMotion)) { bought.append(entry) }
        ticks += 1
        scheduleHandOff()
    }

    private func untick(_ entry: ShoppingEntry) {
        withAnimation(Animation.ink(.snappy, reduceMotion: reduceMotion)) { bought.removeAll { $0.id == entry.id } }
        ticks += 1
        scheduleHandOff()
    }

    /// Every tick restarts the wait, so a run of ticks in the shop moves in together.
    private func scheduleHandOff() {
        cancelHandOff()
        guard !bought.isEmpty, !voiceOver else { return }
        handOff = Task {
            try? await Task.sleep(for: Self.grace)
            guard !Task.isCancelled else { return }
            handOver()
        }
    }

    private func cancelHandOff() {
        handOff?.cancel()
        handOff = nil
    }

    /// Moves everything crossed off into the cabinet at once; the app takes them off the list as it does.
    private func handOver() {
        cancelHandOff()
        guard !bought.isEmpty else { return }
        let ids = Set(bought.map(\.id))
        withAnimation(Animation.ink(.easeOut(duration: 0.35), reduceMotion: reduceMotion)) {
            bought = []
            markBought(ids)
        }
        handOvers += 1
    }
}

struct ShoppingRow: View {
    let entry: ShoppingEntry
    let isBought: Bool
    let toggle: () -> Void
    /// Nil once crossed off: then the row can only be put back.
    let remove: (() -> Void)?
    @Environment(\.inkTheme) private var theme

    private static let gap: CGFloat = 12
    /// Where names start, for anything that lines up under them.
    static let nameInset = TickCircle.size + gap

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 16) {
                // Only the circle and the name tick; the reason and the gap before × do not.
                Button(action: toggle) {
                    HStack(alignment: .center, spacing: Self.gap) {
                        TickCircle(isOn: isBought)
                        name
                    }
                    .frame(minHeight: 44)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(entry.ingredient.name + (entry.reason.map { "，\($0)" } ?? ""))
                .accessibilityValue(isBought ? L10n.tr("已买到") : L10n.tr("未买到"))
                .accessibilityAddTraits(.isToggle)
                .accessibilityHint(isBought ? L10n.tr("放回清单") : L10n.tr("勾掉，稍后放进酒柜"))
                .accessibilityActions {
                    if let remove { Button(L10n.tr("移出清单"), action: remove) }
                }
                Spacer(minLength: 0)
                if let remove {
                    Button(action: remove) {
                        Image(systemName: "xmark")
                            .font(.system(size: 14, weight: .regular))
                            .foregroundStyle(theme.ink.opacity(0.6))
                            .frame(width: 44, height: 44)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .padding(.trailing, -14)
                    .accessibilityLabel(L10n.tr("把{0}移出清单", entry.ingredient.name))
                }
            }
            if !isBought, let reason = entry.reason {
                Text(reason)
                    .font(InkFont.caption(13))
                    .foregroundStyle(theme.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, Self.nameInset)
                    .padding(.top, -8)
                    .padding(.bottom, 6)
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, 2)
    }

    @ViewBuilder private var name: some View {
        let text = Text(entry.ingredient.name).font(InkFont.item(18))
        if isBought {
            // Crossed off: one line, so the pen stroke goes through all of it.
            text.foregroundStyle(theme.inkSoft)
                .lineLimit(1)
                .overlay { HandStrike().padding(.horizontal, -3) }
        } else {
            text.foregroundStyle(theme.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// "金巴利、青柠汁也快用完了" — running-low bottles, one tap from the list. The action drops under the text
/// at accessibility sizes.
struct RunningLowLine: View {
    let items: [Ingredient]
    /// Whether the list above already has things on it.
    let also: Bool
    let add: () -> Void
    @Environment(\.inkTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let names = items.map(\.name).joined(separator: L10n.listSeparator)
        let stacked = typeSize.isAccessibilitySize
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
                             : AnyLayout(HStackLayout(alignment: .center, spacing: 8))
        layout {
            Text(also ? L10n.tr("{0}也快用完了", names) : L10n.tr("{0}快用完了", names))
                .font(InkFont.body(15))
                .foregroundStyle(theme.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
            if !stacked { Spacer(minLength: 4) }
            Button(action: add) {
                Label(L10n.tr("加到清单"), systemImage: "cart.badge.plus").labelStyle(InkLabelStyle())
            }
            .buttonStyle(.inkQuiet)
            // The quiet button pads its text by 12; line that up with the text edge.
            .padding(stacked ? .leading : .trailing, -12)
            .accessibilityLabel(L10n.tr("把{0}加到购物清单", names))
        }
        .padding(.top, 8)
    }
}
