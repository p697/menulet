import Catalog
import CoreText
import Engine
import Ink
import SwiftUI

/// "跟着调" — the recipe one step per page, big enough to read from across the counter,
/// with buttons and swipes that still work when your hands are wet.
///
/// The app keeps the screen awake while this is presented (`UIApplication.shared.isIdleTimerDisabled = true` on
/// appear, restored on disappear): nobody touches the phone with wet hands, and auto-lock would drop them out of the
/// drink halfway. Check it on a device.
public struct FollowAlongScreen: View {
    public struct Model: Sendable {
        public var recipe: Recipe
        /// Pre-edit slots for temporary swaps in handwritten instructions.
        public var openedRecipe: Recipe?
        public var strength: Strength
        /// How many drinks are being made. The prep list shows totals; a drink made in its own glass shows one
        /// glass's worth on each step.
        public var servings: Int
        public var lines: [LineMatch]
        public var catalog: Catalog
        /// Ingredients already on the shopping list (so their cart turns into a tick).
        public var onShoppingList: Set<IngredientID>

        public init(recipe: Recipe, strength: Strength, servings: Int, lines: [LineMatch], catalog: Catalog,
                    onShoppingList: Set<IngredientID> = [], openedRecipe: Recipe? = nil) {
            self.recipe = recipe
            self.openedRecipe = openedRecipe
            self.strength = strength
            self.servings = servings
            self.lines = lines
            self.catalog = catalog
            self.onShoppingList = onShoppingList
        }
    }

    public struct Actions {
        public var close: () -> Void
        /// The drinks are made: go on to log them, all `Model.servings` of them, with what 尝一口 added (each remedy
        /// poured in, in order).
        public var finish: ([TasteFix.Remedy]) -> Void
        /// Puts a missing ingredient on the shopping list. Without it the prep list has no cart buttons.
        public var addToShoppingList: ((Ingredient) -> Void)?
        /// "这次换一下": opens `MeasureSheet` for this drink. Without it the prep list offers no change.
        public var adjust: (() -> Void)?

        public init(close: @escaping () -> Void, finish: @escaping ([TasteFix.Remedy]) -> Void, addToShoppingList: ((Ingredient) -> Void)? = nil,
                    adjust: (() -> Void)? = nil) {
            self.close = close
            self.finish = finish
            self.addToShoppingList = addToShoppingList
            self.adjust = adjust
        }
    }

    /// Where the guide opens. The app starts at `.prep`; previews can open any page.
    public enum Page: Hashable, Sendable {
        case prep
        /// Zero-based index into `recipe.steps`.
        case step(Int)
        /// "尝一口": before a shaken or stirred drink is strained, after one built in the glass is mixed.
        case taste
        case done
    }

    /// A step's timer. The screen keeps it, so it runs on while the pages turn.
    public struct StepClock: Equatable, Sendable {
        /// The most recent numbered step. A tasting break has its own page.
        public let step: Int
        let page: Page
        public let started: Date
        public let ends: Date
        /// Time is up, and it rang.
        public var rang: Bool

        /// A `seconds`-long timer on `step`, `elapsed` seconds in; previews start one part way.
        public init(step: Int, seconds: Int, elapsed: TimeInterval = 0, now: Date = .now, tasting: Bool = false) {
            self.step = step
            page = tasting ? .taste : .step(step)
            started = now - elapsed
            ends = started + TimeInterval(seconds)
            rang = elapsed >= TimeInterval(seconds)
        }
    }

    let model: Model
    let actions: Actions
    @State private var plans = PlanCache()
    @State private var page: Page
    @State private var clock: StepClock?
    /// Counts the timers that rang, for the tap back.
    @State private var rings = 0
    /// What the last taste said, and the remedies poured in since the first.
    @State private var verdict: TasteFix.Verdict?
    @State private var tasted: [TasteFix.Remedy] = []
    @State private var confirmingClose = false
    @State private var showingDemonstration = false
    @FocusState private var focused: Bool
    @Environment(\.inkTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isStaticRender) private var isStatic

    /// - Parameters:
    ///   - clock: a timer already running; for previews.
    ///   - verdict: what 尝一口 says already; for previews.
    public init(model: Model, actions: Actions, page: Page = .prep, clock: StepClock? = nil, verdict: TasteFix.Verdict? = nil) {
        self.model = model
        self.actions = actions
        _page = State(initialValue: page)
        _clock = State(initialValue: clock)
        _verdict = State(initialValue: verdict)
    }

    private var plan: FollowPlan { plans.plan(for: model, tasting: tasted) }
    /// The page in view, as a place in `plan.pages`; the prep list when the page asked for isn't there.
    private var index: Int { plan.pages.firstIndex(of: page) ?? 0 }
    private var lastIndex: Int { plan.pages.count - 1 }
    private var doneIndex: Int { plan.pages.firstIndex(of: .done) ?? 0 }
    private var isOnStep: Bool {
        switch plan.pages[index] {
        case .step, .taste: true
        case .prep, .done: false
        }
    }

    /// Keep the current guide and its real timer alive beneath the demonstration sheet.
    private var demonstration: MixingPlan? {
        guard model.servings == 1, tasted.isEmpty else { return nil }
        return MixingPlan(recipe: model.recipe, lines: model.lines, catalog: model.catalog)
    }

    public var body: some View {
        VStack(spacing: 0) {
            topBar.frame(maxWidth: 1180)
            PagesAndBar {
                Pager(index: index, count: lastIndex + 1, go: go) { page($0) }
                    .overlay(alignment: .bottom) { PaperFade() }
                    .readsPaperFold()
            } bar: {
                bottomBar
            }
        }
        .paperGutter()
        .readsPaperFold()
        .background(PaperBackground())
        .sheet(isPresented: $showingDemonstration) {
            if let demonstration {
                NavigationStack {
                    MixingPreviewScreen(plan: demonstration, close: { showingDemonstration = false }, follow: nil)
                }
            }
        }
        .focusable(interactions: .edit)
        .focusEffectDisabled()
        .focused($focused)
        .onAppear { focused = true }
        .onKeyPress(.leftArrow) {
            go(index - 1)
            return .handled
        }
        .onKeyPress(.rightArrow) {
            go(index + 1)
            return .handled
        }
        .onKeyPress(keys: [.return, .space]) { _ in
            primaryAction()
            return .handled
        }
        .sensoryFeedback(trigger: index) { _, new in new == doneIndex ? .success : .selection }
        .task(id: clock?.ends) { await ring() }
        .onChange(of: model.recipe.items) {
            // Editing the prep list starts a new pour. A previous tasting
            // must never put a removed ingredient back into its journal.
            tasted = []
            verdict = nil
            clock = nil
        }
        .sensoryFeedback(.success, trigger: rings)
        // Pulling the sheet down mid-drink is the same as the cross: it asks first.
        .interactiveDismissDisabled(isOnStep)
    }

    /// Turns to a page and reads it out: VoiceOver stays on the button that turned it, so tapping "下一步" again and
    /// again walks through the recipe by ear.
    private func go(_ target: Int) {
        let clamped = min(max(target, 0), lastIndex)
        guard clamped != index else { return }
        // A timer that rang has done its job once the pages move on, unless they move back to its step.
        if let clock, clock.rang, plan.pages[clamped] != clock.page { self.clock = nil }
        withAnimation(reduceMotion ? nil : .pageTurn) { page = plan.pages[clamped] }
        announce(clamped)
    }

    /// Waits out the running timer, then chimes, taps back and says so.
    private func ring() async {
        guard let clock, !clock.rang, !isStatic else { return }
        do { try await Task.sleep(for: .seconds(max(clock.ends.timeIntervalSinceNow, 0))) } catch { return }
        withAnimation(reduceMotion ? nil : .spring(duration: 0.4, bounce: 0.3)) { self.clock?.rang = true }
        rings += 1
        Chime.play()
        let finished = clock.page == .taste ? L10n.tr("好了") : L10n.tr("第 {0} 步的计时到了", clock.step + 1)
        AccessibilityNotification.Announcement(finished).post()
    }

    /// The steps reached so far, counting the one in view.
    private var stepsReached: Int {
        plan.pages[...index].reduce(0) { count, page in if case .step = page { count + 1 } else { count } }
    }

    /// What the filled button at the bottom does, also bound to Return and Space.
    private func primaryAction() {
        if plan.steps.isEmpty { actions.close() } else if index == doneIndex { actions.finish(tasted) } else { go(index + 1) }
    }

    private func announce(_ index: Int) {
        let parts: [String] = switch plan.pages[index] {
        case .prep: [L10n.tr("备料：先把这些备齐")]
        case .done: [L10n.tr("{0}，调成了", model.recipe.name)] + plan.swaps.map(\.spoken)
            + [model.strength.followReminder(servings: model.servings)]
        case .step(let step): ["\(progressDescription(index))：\(plan.steps[step].text)", plan.steps[step].note].compactMap { $0 }
            + plan.steps[step].measures.map { $0.spoken(onStep: true, servings: model.servings, perGlass: plan.perGlass) }
        case .taste: [L10n.tr("尝一口"), TastePage.advice]
        }
        var announcement = AttributedString(parts.map { $0.hasSuffix("。") ? String($0.dropLast()) : $0 }.joined(separator: "。"))
        announcement.accessibilitySpeechAnnouncementPriority = .high
        AccessibilityNotification.Announcement(announcement).post()
    }

    /// A stray tap on the cross shouldn't throw away the step you're on.
    private func close() {
        if isOnStep { confirmingClose = true } else { actions.close() }
    }

    // MARK: Pages

    @ViewBuilder private func page(_ i: Int) -> some View {
        switch plan.steps.isEmpty ? nil : plan.pages[i] {
        case nil:
            NoStepsPage(recipe: model.recipe)
        case .prep:
            PrepPage(model: model, plan: plan, add: actions.addToShoppingList, adjust: actions.adjust,
                     demonstration: demonstration, watch: { showingDemonstration = true })
        case .done:
            DonePage(recipe: plan.servedRecipe, servings: model.servings, strength: model.strength, swaps: plan.swaps,
                     revealed: index == doneIndex)
        case .taste:
            if let taste = plan.taste {
                TastePage(taste: taste, plan: plan, catalog: model.catalog, servings: model.servings,
                          verdict: $verdict, tasted: $tasted, clock: clock) { duration in
                    if let duration {
                        clock = StepClock(step: max(stepsReached - 1, 0), seconds: duration, tasting: true)
                    } else if clock?.page == .taste {
                        clock = nil
                    }
                }
            }
        case .step(let step):
            StepPage(number: step + 1, count: plan.steps.count, step: plan.steps[step], keep: plan.names, glassware: model.recipe.glass,
                     servings: model.servings, perGlass: plan.perGlass, clock: clock?.page == .step(step) ? clock : nil,
                     demonstration: demonstration,
                     active: index == i && !showingDemonstration) { seconds in
                clock = seconds.map { StepClock(step: step, seconds: $0) }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("follow.step.\(step)")
        }
    }

    // MARK: Bars

    private var topBar: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                PaperCloseButton(action: close)
                    .confirmationDialog(L10n.tr("结束跟着调？"), isPresented: $confirmingClose, titleVisibility: .visible) {
                        Button(L10n.tr("结束"), role: .destructive, action: actions.close)
                            .accessibilityIdentifier("follow.end")
                        Button(L10n.tr("接着调"), role: .cancel) {}
                    } message: {
                        Text(verbatim: L10n.tr("做到第 {0} 步了，结束后要从头再来。", stepsReached))
                    }
                    .keyboardShortcut(.cancelAction)
                    .accessibilityLabel(L10n.tr("结束跟着调"))
                    .accessibilityIdentifier("follow.close")
                ProgressLine(fraction: progress, description: progressDescription(index))
                if !typeSize.isAccessibilitySize {
                    demonstrationButton
                    otherStepTimer
                }
            }
            if typeSize.isAccessibilitySize {
                demonstrationButton
                otherStepTimer
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, 24)
        .frame(minHeight: 48)
    }

    @ViewBuilder private var demonstrationButton: some View {
        if isOnStep, demonstration != nil {
            Button { showingDemonstration = true } label: {
                Label(L10n.tr("完整演示"), systemImage: "play.circle").labelStyle(InkLabelStyle())
                    .fixedSize(horizontal: false, vertical: true)
            }
            .buttonStyle(.inkQuiet)
            .accessibilityIdentifier("follow.demonstration")
        }
    }

    @ViewBuilder private var otherStepTimer: some View {
        if let clock, plan.pages[index] != clock.page, let back = plan.pages.firstIndex(of: clock.page) {
            TimerTag(clock: clock) { go(back) }
        }
    }

    /// Prep starts the line and the done page ends it, so the last step still leaves a stretch to go.
    private var progress: CGFloat { lastIndex == 0 ? 0 : CGFloat(index) / CGFloat(lastIndex) }

    private func progressDescription(_ index: Int) -> String {
        switch plan.pages[index] {
        case .prep: L10n.tr("备料")
        case .done: L10n.tr("已完成")
        case .step(let step): L10n.tr("第 {0} 步，共 {1} 步", step + 1, plan.steps.count)
        case .taste: L10n.tr("尝一口")
        }
    }

    /// Two buttons side by side at equal width, stacked instead once a label would no longer fit.
    @ViewBuilder private var bottomBar: some View {
        let buttons = barButtons
        Group {
            if let secondary = buttons.secondary {
                ViewThatFits(in: .horizontal) {
                    EqualWidthRow(spacing: 12) {
                        secondary.accessibilityIdentifier("follow.previous")
                        buttons.primary.accessibilityIdentifier("follow.primary")
                    }
                    VStack(spacing: 10) {
                        buttons.primary.accessibilityIdentifier("follow.primary")
                        secondary.accessibilityIdentifier("follow.previous")
                    }
                }
            } else {
                buttons.primary.accessibilityIdentifier("follow.primary")
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 10)
    }

    private var barButtons: (secondary: PageButton?, primary: PageButton) {
        if plan.steps.isEmpty {
            return (nil, PageButton(title: L10n.tr("再看看配方"), primary: true, action: actions.close))
        }
        switch plan.pages[index] {
        case .prep:
            // Without its main spirit the drink can still be started, but that is no longer the obvious next step.
            return (nil, PageButton(title: L10n.tr("开始调"), icon: "arrow.forward", iconTrailing: true, primary: plan.missingBase == nil,
                                    action: primaryAction))
        case .done:
            return (PageButton(title: L10n.tr("再看看配方"), primary: false, action: actions.close),
                    PageButton(title: model.servings > 1 ? L10n.tr("记下这 {0} 杯", model.servings) : L10n.tr("记一杯"), icon: "square.and.pencil",
                               primary: true, action: primaryAction))
        default:
            let back = PageButton(title: L10n.tr("上一步"), icon: "arrow.backward", primary: false) { go(index - 1) }
            let next = plan.pages[index + 1] == .done
                ? PageButton(title: L10n.tr("调好了"), icon: "checkmark", primary: true, action: primaryAction)
                : PageButton(title: L10n.tr("下一步"), icon: "arrow.forward", iconTrailing: true, primary: true, action: primaryAction)
            return (back, next)
        }
    }
}

/// Holds the plan while the screen is up. Working it out reads every step with regular expressions (a few
/// milliseconds), and whoever presents this screen may rebuild it at any time; the plan only changes with the drink.
@MainActor private final class PlanCache {
    private var made: (language: String, recipe: Recipe, opened: Recipe?, servings: Int, lines: [LineMatch],
                       tasting: [TasteFix.Remedy], plan: FollowPlan)?

    func plan(for model: FollowAlongScreen.Model, tasting: [TasteFix.Remedy]) -> FollowPlan {
        if let made, made.language == L10n.language, made.servings == model.servings, made.lines == model.lines, made.recipe == model.recipe,
           made.opened == model.openedRecipe, made.tasting == tasting { return made.plan }
        let plan = FollowPlan(model, after: tasting)
        made = (L10n.language, model.recipe, model.openedRecipe, model.servings, model.lines, tasting, plan)
        return plan
    }
}

// MARK: - Pages

private struct PrepPage: View {
    let model: FollowAlongScreen.Model
    let plan: FollowPlan
    let add: ((Ingredient) -> Void)?
    let adjust: (() -> Void)?
    let demonstration: MixingPlan?
    let watch: () -> Void
    @Environment(\.inkTheme) private var theme
    @Environment(\.paperFold) private var fold
    @Environment(\.facingBar) private var bar

    private var recipe: Recipe { plan.servedRecipe }
    /// Rows keep a column for cart buttons when any line has one, so every amount ends on the same edge.
    private var showsCart: Bool { add != nil && plan.measures.contains { $0.status.blocksMaking } }

    var body: some View {
        InkScroll {
            PaperColumns(enabled: fold.span != nil, breakpoint: 0, spacing: 48, fold: fold.inset(by: 24).map {
                ($0.lowerBound - 24)...($0.upperBound + 24)
            }) {
                gathering
                VStack(alignment: .leading, spacing: 0) {
                    if !recipe.garnish.isEmpty {
                        section(L10n.tr("装饰"), english: "Garnish", seed: 73)
                        ForEach(recipe.garnish, id: \.self) { GarnishRow(garnish: $0) }
                    }
                    section(L10n.tr("工具"), english: "Tools", seed: 72, below: 16)
                    ToolShelf(tools: plan.tools, glasses: model.servings)
                    Color.clear.frame(height: PaperFade.height + 8 + bar)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 24)
            .padding(.top, 12)
        }
    }

    private var gathering: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            if let demonstration {
                Button(action: watch) {
                    Label(L10n.tr("先看完整演示 · {0} 秒", Int(ceil(demonstration.storyboard.duration))), systemImage: "play.circle")
                        .labelStyle(InkLabelStyle())
                }
                .buttonStyle(.inkQuiet)
                .padding(.leading, -12)
                .padding(.top, 8)
                .accessibilityIdentifier("follow.prep-demonstration")
            }
            if !plan.makeAhead.isEmpty {
                MakeAheadNote(lines: plan.makeAhead, keep: plan.names).padding(.top, 26)
            }
            if !plan.measures.isEmpty {
                section(L10n.tr("材料"), english: "Ingredients", seed: 71) {
                    if let adjust {
                        Button(action: adjust) {
                            Label(L10n.tr("这次换一下"), systemImage: "pencil").labelStyle(InkLabelStyle())
                        }
                        .buttonStyle(.inkQuiet)
                        // The quiet button's own inset, so its text ends on the margin.
                        .padding(.trailing, -12)
                        .accessibilityIdentifier("follow-adjust")
                    }
                }
                ServingNote(recipe: recipe, servings: model.servings)
                ForEach(plan.measures) { measure in
                    MeasureRow(measure: measure, servings: model.servings, onStep: false) { cart(for: measure) }
                }
                if let missingNote {
                    BalancedText(missingNote, keeping: plan.names) { $0.font(InkFont.body(15)).foregroundStyle(theme.inkSoft) }
                        .padding(.top, 8)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var header: some View {
        HStack(alignment: .bottom, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                // On one line when it fits; a long name gets its own line rather than breaking at a dot.
                ViewThatFits(in: .horizontal) {
                    Text(verbatim: "\(recipe.name) · \(counts)")
                    VStack(alignment: .leading, spacing: 2) {
                        Text(recipe.name)
                        Text(counts)
                    }
                }
                .font(InkFont.caption(15))
                .foregroundStyle(theme.inkSoft)
                Text(L10n.tr("先把这些备齐"))
                    .font(InkFont.display())
                    .foregroundStyle(theme.ink)
                    // Wraps beside the drink rather than being cut short ("Get these ready first").
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
            }
            Spacer(minLength: 0)
            FolioDrink(recipe: recipe, wash: false).frame(width: 58, height: 80)
        }
    }

    private var counts: String { L10n.tr("{0} 杯 · {1} 步", model.servings, plan.steps.count) }

    @ViewBuilder private func cart(for measure: Measure) -> some View {
        if showsCart {
            if measure.status == .missing, let add, let ingredient = model.catalog[measure.ingredient] {
                ShoppingListButton(ingredient: ingredient, isOnList: model.onShoppingList.contains(measure.ingredient), add: add)
            } else {
                Color.clear.frame(width: 36, height: 1)
            }
        }
    }

    /// A section's title over a pen rule, and whatever it offers at the end of the title's line, or under it when the
    /// two don't fit.
    private func section(_ title: String, english: String, seed: UInt64, below: CGFloat = 6,
                         @ViewBuilder trailing: () -> some View = { EmptyView() }) -> some View {
        let trailing = trailing()
        return VStack(alignment: .leading, spacing: 0) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    MenuSectionTitle(title: title, english: english).fixedSize()
                    Spacer(minLength: 0)
                    trailing
                }
                VStack(alignment: .leading, spacing: 0) {
                    MenuSectionTitle(title: title, english: english)
                    trailing
                }
            }
            HandRule(seed: seed, color: theme.ink.opacity(0.7)).padding(.top, 6).padding(.bottom, below)
        }
        .padding(.top, 30)
    }

    /// One sentence under the list, in the bartender's voice; the rings and cart buttons say the rest.
    private var missingNote: String? {
        if let base = plan.missingBase { return L10n.tr("这杯的主角{0}还没到，补上再调。", base) }
        let names = plan.measures.filter { $0.status.blocksMaking }.map(\.name)
        let what = switch names.count {
        case 0: ""
        case 1: names[0]
        case 2: L10n.tr("{0}和{1}", names[0], names[1])
        default: L10n.tr("这 {0} 样", names.count)
        }
        return what.isEmpty ? nil : L10n.tr("少了{0}，味道会走样。", what)
    }
}

/// A recipe with nothing written under 做法: nothing to follow, so say so and send them back to the recipe.
private struct NoStepsPage: View {
    let recipe: Recipe
    @Environment(\.inkTheme) private var theme

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 8)
            FolioDrink(recipe: recipe).frame(maxHeight: 200)
            Text(L10n.tr("这杯还没写做法"))
                .font(InkFont.title(26))
                .foregroundStyle(theme.ink)
                .padding(.top, 24)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 24)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 24)
    }
}

/// One step: its number, what to do, what goes in, and the glass as it stands after it. The page is laid out the same
/// for every step, so turning the pages watches one glass fill up.
private struct StepPage: View {
    let number: Int
    let count: Int
    let step: FollowPlan.Step
    let keep: [String]
    let glassware: Glassware
    let servings: Int
    let perGlass: Bool
    let clock: FollowAlongScreen.StepClock?
    let demonstration: MixingPlan?
    let active: Bool
    /// Starts a timer this long, or stops it with nil.
    let time: (Int?) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.inkTheme) private var theme

    @Environment(\.atelierCounter) private var counter
    @Environment(\.isStaticRender) private var isStatic
    @Environment(\.paperFold) private var fold

    /// The glass is drawn as tall as the page leaves room for, within these heights.
    private static let glassHeight: ClosedRange<CGFloat> = 150...210
    /// A long step drops a size so its measures still come into view on a small phone.
    private var textSize: CGFloat { step.text.count > 30 ? 28 : 34 }

    var body: some View {
        FoldedPage {
            if fold.span != nil {
                // The words read down the left page; the glass has the right one.
                FillOrScroll { content(fills: false) }.frame(maxWidth: .infinity)
            } else {
                standing
            }
        } work: {
            if fold.span != nil {
                GeometryReader { room in centeredIllustration(in: room.size) }.padding(.horizontal, 12)
            } else {
                FillOrScroll { doings.padding(.horizontal, 32).padding(.top, 10) }
            }
        } flat: {
            flat
        }
    }

    /// Facing the reader across the counter: what to do on the left, how it looks on the right.
    private var standing: some View {
        GeometryReader { room in
            let art = room.size.width * 0.46
            HStack(spacing: 0) {
                FillOrScroll { words.frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 32).padding(.trailing, 12) }
                    .frame(width: room.size.width - art)
                centeredIllustration(in: CGSize(width: art, height: room.size.height - 12))
            }
            .frame(maxHeight: .infinity)
        }
    }

    private var flat: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let roomy = size.width >= 600 && size.height >= 500
            if size.width >= 820 && size.width >= size.height && !typeSize.isAccessibilitySize {
                // An open spread on a wide table. Keep the phone's landscape layout.
                InkScroll {
                    HStack(alignment: roomy ? .center : .top, spacing: 24) {
                        content(fills: false).frame(width: min(460, size.width * 0.43))
                        if roomy {
                            centeredIllustration(in: CGSize(width: min(1180, size.width) - 24 - min(460, size.width * 0.43),
                                                            height: min(540, size.height - 32)))
                        } else {
                            illustration().frame(maxWidth: .infinity).frame(height: 360).padding(.top, 28)
                        }
                    }
                    .frame(maxWidth: 1180, minHeight: roomy ? size.height - 16 : nil)
                    .frame(maxWidth: .infinity)
                }
            } else {
                // A long step always keeps the measures legible, even if the
                // illustration must give way to a scrolling page of text.
                ViewThatFits(in: .vertical) {
                    content(fills: true, centered: roomy)
                    InkScroll { content(fills: false) }
                }
                .frame(maxWidth: roomy ? 850 : nil)
                .frame(maxWidth: .infinity)
            }
        }
    }

    /// CounterScene reserves a fifth of its height above the glass for tools.
    /// Center the painted glass, not that transparent margin. Film frames already
    /// center their own subjects.
    private func centeredIllustration(in size: CGSize) -> some View {
        // A page to itself on iPhone Duo; beside the words it leaves them some air.
        let height = min(480, size.width * (fold == PaperFold() ? 0.77 : 1.12), size.height)
        let margin = demonstration == nil && (counter == nil || isStatic) ? height * (1 - CounterScene.glassShare) : 0
        return illustration(availableHeight: height)
            .frame(width: size.width, height: height)
            .offset(y: -min(margin, size.height - height) / 2)
            .frame(width: size.width, height: size.height)
    }

    /// The step's number, what to do, and the bartender's aside.
    private var words: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .lastTextBaseline, spacing: 6) {
                StepNumeral(number: number).foregroundStyle(theme.accent)
                Text(verbatim: "/\(count)").font(InkFont.hand(24)).handRoom().foregroundStyle(theme.inkSoft)
            }
            .environment(\.layoutDirection, .leftToRight)
            .accessibilityHidden(true)
            BalancedText(step.text, keeping: keep) {
                $0.font(InkFont.display(textSize)).foregroundStyle(theme.ink).lineSpacing(textSize * 0.28)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(L10n.tr("第 {0} 步：{1}", number, step.text))
            .accessibilityAddTraits(.isHeader)
            if let note = step.note {
                BalancedText(note, keeping: keep) { $0.font(InkFont.body(17)).foregroundStyle(theme.inkSoft) }
                    .padding(.top, 12)
            }
        }
    }

    /// The timer to start and what to pour.
    private var doings: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let seconds = step.seconds {
                StepTimer(seconds: seconds, clock: clock, time: time, large: fold.bend != nil && step.measures.isEmpty)
                    .padding(.top, 8)
            }
            if !step.measures.isEmpty {
                HandRule(seed: UInt64(80 + number), color: theme.ink.opacity(0.7)).padding(.top, 24).padding(.bottom, 4)
                ForEach(step.measures) { MeasureRow(measure: $0, servings: servings, onStep: true, perGlass: perGlass) }
            }
        }
    }

    private func content(fills: Bool, centered: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            words
            doings
            if fills && centered {
                GeometryReader { room in centeredIllustration(in: room.size) }
                    .frame(minHeight: demonstration == nil ? Self.glassHeight.lowerBound / CounterScene.glassShare : 288)
                    .padding(.top, 16)
            } else if fills {
                Spacer(minLength: 16)
                illustration()
                    .frame(minHeight: Self.glassHeight.lowerBound / CounterScene.glassShare,
                           idealHeight: Self.glassHeight.lowerBound / CounterScene.glassShare,
                           maxHeight: Self.glassHeight.upperBound / CounterScene.glassShare)
                    .frame(maxWidth: .infinity)
                    .layoutPriority(1)
            }
            Color.clear.frame(height: 16)
        }
        .padding(.horizontal, 24)
    }
    private func illustration(availableHeight: CGFloat? = nil) -> some View {
        Group {
            if let demonstration, let interval = demonstration.storyboard.interval(forStep: number - 1) {
                MixingFilm(plan: demonstration, interval: interval, compact: true, active: active, availableHeight: availableHeight)
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("mixing.step.\(number - 1)")
            } else if !isStatic, let painting = counter?(glassware, step.servingIce, step.glass, .step(step.tool)) {
                painting
            } else {
                CounterScene(glass: glassware, drink: step.glass, tool: step.tool, seed: UInt64(number))
            }
        }
    }

}

/// "尝一口": a dip of a clean spoon before the drink is served. Four words to circle, the remedy written large (never
/// more alcohol). Only an explicit confirmation adds to the log. Turning the page skips it.
private struct TastePage: View {
    let taste: FollowPlan.Taste
    let plan: FollowPlan
    let catalog: Catalog
    let servings: Int
    @Binding var verdict: TasteFix.Verdict?
    @Binding var tasted: [TasteFix.Remedy]
    let clock: FollowAlongScreen.StepClock?
    let time: (Int?) -> Void
    @Environment(\.inkTheme) private var theme

    static var advice: String { L10n.tr("用干净的吧勺或吸管蘸一点尝尝。") }

    private var fix: TasteFix.Fix? { taste.fixes.first { $0.verdict == verdict } }

    var body: some View {
        FoldedPage {
            VStack(alignment: .leading, spacing: 0) {
                heading
                Spacer(minLength: 12)
                balance
                Spacer(minLength: 12)
            }
            .padding(.horizontal, 24)
        } work: {
            FillOrScroll { choices.padding(.horizontal, 24).padding(.top, 20) }
        } flat: {
            // Center the scale in spare space. Small screens keep the full instruction and controls.
            ViewThatFits(in: .vertical) {
                content(fills: true)
                InkScroll { content(fills: false) }
            }
        }
    }

    private var balance: some View {
        TasteBalance(taste: taste, recipe: plan.servedRecipe, verdict: verdict).frame(maxWidth: .infinity)
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(L10n.tr("尝一口"))
                .font(InkFont.display(34))
                .foregroundStyle(theme.ink)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, 20)
            BalancedText(Self.advice) { $0.font(InkFont.body(17)).foregroundStyle(theme.inkSoft) }
                .padding(.top, 8)
        }
    }

    private var choices: some View {
        VStack(alignment: .leading, spacing: 0) {
            WordFlow(lineSpacing: 0) {
                ForEach(taste.fixes, id: \.verdict) { fix in
                    CircleChoice(fix.verdict.name, selected: verdict == fix.verdict) {
                        time(nil)
                        verdict = verdict == fix.verdict ? nil : fix.verdict
                    }
                }
            }
            .padding(.horizontal, -14)
            .padding(.top, 18)
            // Read at arm's length like the steps: never smaller than the largest standard text size.
            .dynamicTypeSize(DynamicTypeSize.xxxLarge...)
            .sensoryFeedback(trigger: verdict) { _, new in new == .justRight || new == nil ? nil : .selection }
            if let fix {
                remedy(fix).padding(.top, 18)
            }
            ForEach(tasted, id: \.self) { adjustment in
                if case .add(let id, let ml) = adjustment {
                    addition(id, ml: ml)
                }
            }
        }
    }

    private func content(fills: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            heading
            choices
            if fills {
                Spacer(minLength: 16)
                balance
                Spacer(minLength: 4)
            }
            Color.clear.frame(height: 16)
        }
        .padding(.horizontal, 24)
    }

    @ViewBuilder private func remedy(_ fix: TasteFix.Fix) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            if let remedy = fix.remedy, taste.needsRoom(for: remedy, after: tasted) {
                BalancedText(CoastOrder.tr("杯里留点余量，不够就换只大杯。")) {
                    $0.font(InkFont.body(16)).foregroundStyle(theme.accent)
                }
                .accessibilityIdentifier("follow.taste.room")
            }
            instruction(fix.remedy)
                .tightPunctuation()
                .font(InkFont.display(28))
                .foregroundStyle(theme.ink)
                .lineSpacing(6)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("follow.taste.remedy")
            if let remedy = fix.remedy {
                if case .mixLonger(let seconds) = remedy,
                   clock == nil || clock?.page == .taste || clock?.rang == true {
                    StepTimer(seconds: seconds, clock: clock?.page == .taste ? clock : nil, time: time, tasting: true)
                }
                switch remedy {
                case .add(let id, _):
                    Button(CoastOrder.tr("我加好了")) {
                        time(nil)
                        tasted = taste.adjusting(tasted, ingredient: id)
                        verdict = nil
                    }
                    .buttonStyle(.inkSecondary)
                    .accessibilityIdentifier("follow.taste.add")
                case .mixLonger:
                    Button(L10n.tr("再尝一口")) {
                        time(nil)
                        verdict = nil
                    }
                    .buttonStyle(.inkSecondary)
                }
            } else {
                InkStatus(L10n.tr("调好了")).confirmIn(delay: 0.1)
            }
        }
        .id(fix.verdict)
        .transition(.opacity)
    }

    /// What to do, the amount in red: what goes into the shaker or mixing glass for everyone, or into each glass.
    private func instruction(_ remedy: TasteFix.Remedy?) -> Text {
        switch remedy {
        case nil:
            return Text(verbatim: L10n.tr("就是这个味道。"))
        case .mixLonger(let seconds):
            return Text(verbatim: taste.vessel == .shaker ? L10n.tr("再摇 {0} 秒，让冰多化一点。", seconds) : L10n.tr("再搅 {0} 秒，让冰多化一点。", seconds))
        case .add(let id, let perGlass):
            let template = switch taste.vessel {
            case .shaker: L10n.tr("加 {0} {1}，再摇 3 秒。")
            case .mixingGlass: L10n.tr("加 {0} {1}，再搅几下。")
            case .glass: servings > 1 ? L10n.tr("每杯加 {0} {1}，轻轻搅一下。") : L10n.tr("加 {0} {1}，轻轻搅一下。")
            }
            let pieces = template.replacingOccurrences(of: "{1}", with: name(id)).components(separatedBy: "{0}")
            let amount = Text(amounts: Serving.text(for: Amount(total(perGlass), .ml)), size: 28).foregroundStyle(theme.accent)
            return pieces.dropFirst().reduce(Text(verbatim: pieces[0])) { Text("\($0)\(amount)\(Text(verbatim: $1))") }
        }
    }

    /// What goes into whatever is tasted: one glass, or the shaker holding all of them.
    private func total(_ perGlass: Double) -> Double { taste.vessel == .glass ? perGlass : perGlass * Double(servings) }

    /// As the steps call it: a stand-in's own name when one is used.
    private func name(_ id: IngredientID) -> String {
        plan.measures.first { $0.ingredient == id }?.useName ?? catalog[id]?.name ?? id.rawValue
    }

    private func addition(_ id: IngredientID, ml: Double) -> some View {
        let text = "\(Serving.text(for: Amount(total(ml), .ml))) \(name(id))"
        return HStack(spacing: 8) {
            Text(verbatim: L10n.tr("已经加了：{0}", text))
                .font(InkFont.body(16))
                .foregroundStyle(theme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("follow.taste.amount.\(id.rawValue)")
            Button {
                tasted = taste.adjusting(tasted, ingredient: id, undo: true)
            } label: {
                Label(CoastOrder.tr("撤销"), systemImage: "arrow.uturn.backward")
            }
            .buttonStyle(.inkQuiet)
            .accessibilityLabel(CoastOrder.tr("撤销") + " " + name(id))
            .accessibilityIdentifier("follow.taste.undo.\(id.rawValue)")
        }
        .padding(.top, 10)
    }
}

extension TasteFix.Verdict {
    var name: String {
        switch self {
        case .tooSour: L10n.tr("太酸")
        case .tooSweet: L10n.tr("太甜")
        case .tooStrong: L10n.tr("太冲")
        case .justRight: L10n.tr("刚好")
        }
    }
}

private struct DonePage: View {
    let recipe: Recipe
    let servings: Int
    let strength: Strength
    let swaps: [FollowSwap]
    /// Reveals the finished drink and its celebratory line when the page arrives.
    let revealed: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.inkTheme) private var theme
    @Environment(\.atelierCounter) private var counter
    @Environment(\.layoutDirection) private var direction
    @Environment(\.isStaticRender) private var isStatic

    /// The original painting belongs to the unchanged recipe. For a personal
    /// pour, keep the very same glass the guide just showed, without its tool.
    @ViewBuilder private var finishedGlass: some View {
        if !isStatic, !FolioDrink.isInEdition(recipe),
           let painting = counter?(recipe.glass, recipe.ice, DrinkSpec(recipe), .served(revealed: revealed || reduceMotion)) {
            painting
        } else {
            // The plate already carries the painter's wash. Let that very
            // pigment travel to the edge, including on the night paper.
            FolioDrink(recipe: recipe)
                .modifier(PrintReveal(visible: revealed || reduceMotion || isStatic))
                .animation(revealed && !reduceMotion && !isStatic ? .easeOut(duration: 1.25) : nil, value: revealed)
        }
    }

    var body: some View {
        FoldedPage {
            GeometryReader { room in
                finishedGlass
                    .frame(width: min(room.size.width - 48, room.size.height - 40, 380), height: min(room.size.height - 40, 380))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        } work: {
            FillOrScroll { VStack(spacing: 0) { lines }.padding(24).frame(maxWidth: .infinity) }
        } flat: {
            flat
        }
    }

    private var flat: some View {
        GeometryReader { room in
            InkScroll {
                receipt(pictureHeight: min(300, max(146, room.size.height * (swaps.isEmpty ? 0.50 : 0.44))))
                    .frame(minHeight: room.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    private func receipt(pictureHeight: CGFloat) -> some View {
        VStack(spacing: 0) {
            Spacer(minLength: 8)
            VStack(spacing: 0) {
                finishedGlass
                    .frame(maxWidth: pictureHeight)
                    .frame(height: pictureHeight)
                lines
            }
            .layoutPriority(1)
            Spacer(minLength: 8)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 24)
    }

    @ViewBuilder private var lines: some View {
        Text(L10n.tr("调成"))
            .font(InkFont.isLatin ? InkFont.english(32) : InkFont.title(26))
            .foregroundStyle(theme.accent)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 16)
            .opacity(revealed ? 1 : 0)
            .offset(y: revealed || reduceMotion ? 0 : 6)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.25).delay(0.1), value: revealed)
        Text(recipe.name)
            .font(InkFont.title(34))
            .foregroundStyle(theme.ink)
            .multilineTextAlignment(.center)
            .padding(.top, 22)
            .accessibilityAddTraits(.isHeader)
        OriginalName(recipe.name, original: recipe.nameEn)
            .font(InkFont.english(20))
            .foregroundStyle(theme.inkSoft)
            .multilineTextAlignment(.center)
            .padding(.top, 2)
        if !swaps.isEmpty {
            Text(verbatim: swaps.map { $0.summary(rightToLeft: direction == .rightToLeft) }.joined(separator: " · "))
                .font(InkFont.item(18))
                .foregroundStyle(theme.accent)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 10)
                .accessibilityLabel(swaps.map(\.spoken).joined(separator: L10n.listSeparator))
                .accessibilityIdentifier("follow.swaps")
        }
        BalancedText(strength.followReminder(servings: servings), alignment: .center) {
            $0.font(InkFont.caption(14)).foregroundStyle(theme.inkSoft).multilineTextAlignment(.center)
        }
        .padding(.top, 16)
    }
}

extension Strength {
    func followReminder(servings: Int) -> String {
        guard isKnown else { return label + "\n" + CoastOrder.tr("慢慢喝，喝完就别开车了。") }
        guard alcoholGrams > 0 else { return L10n.tr("慢慢享用。") }
        let grams = Int(alcoholGrams.rounded())
        if grams == 0 { return spokenLabel + "\n" + CoastOrder.tr("慢慢喝，喝完就别开车了。") }
        return servings > 1 ? L10n.tr("每杯约含 {0} 克酒精。慢慢喝，喝完就别开车了。", grams) : L10n.tr("这杯约含 {0} 克酒精。慢慢喝，喝完就别开车了。", grams)
    }
}

// MARK: - Pieces

/// The big step number. Instrument Serif, whose 1 can't pass for a 7; its ink, not its glyph box, starts on the
/// margin. It keeps one size at every text size: it's a marker, the step text is what has to grow.
private struct StepNumeral: View {
    let number: Int
    private static let size: CGFloat = 76

    var body: some View {
        let text = String(number)
        Text(verbatim: text)
            .font(InkFont.numeral(Self.size))
            .offset(x: -(text.first.flatMap { Self.leftBearings[$0] } ?? 0))
    }

    /// The blank each figure keeps on its left, read from the font once.
    private static let leftBearings: [Character: CGFloat] = {
        let font = CTFontCreateWithName(InkFont.serif as CFString, size, nil)
        var bearings: [Character: CGFloat] = [:]
        for figure in "0123456789" {
            var character = Array(String(figure).utf16)
            var glyph = CGGlyph()
            guard CTFontGetGlyphsForCharacters(font, &character, &glyph, 1) else { continue }
            bearings[figure] = CTFontGetBoundingRectsForGlyphs(font, .horizontal, &glyph, nil, 1).minX
        }
        return bearings
    }()
}

/// "搅拌约 20 秒": a tap starts it, and a pen ring draws itself round the seconds left; a tap on it stops it. When time
/// is up the phone chimes and taps back (the screen does that, so it rings on any page) and "好了" is ticked beside it.
private struct StepTimer: View {
    let seconds: Int
    let clock: FollowAlongScreen.StepClock?
    let time: (Int?) -> Void
    var tasting = false
    /// iPhone Duo standing half open: a dial as big as a kitchen timer, lying flat under wet hands.
    var large = false
    @Environment(\.inkTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if large { kitchenTimer } else { line }
    }

    private var kitchenTimer: some View {
        let running = clock.map { !$0.rang } ?? false
        return Button { time(running ? nil : seconds) } label: {
            VStack(spacing: 16) {
                TimerDial(clock: running ? clock : nil, seconds: seconds, figures: 64).frame(width: 196, height: 196)
                if clock?.rang == true {
                    InkStatus(L10n.tr("好了"))
                } else {
                    Text(running ? L10n.tr("轻点停下") : L10n.tr("计时 {0} 秒", seconds))
                        .font(InkFont.caption(16)).foregroundStyle(theme.inkSoft)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(running ? L10n.tr("轻点停下") : clock?.rang == true ? L10n.tr("再计时 {0} 秒", seconds) : L10n.tr("计时 {0} 秒", seconds))
        .accessibilityIdentifier(running ? "follow.timer.stop" : "follow.timer.start")
        .frame(maxWidth: .infinity)
    }

    private var line: some View {
        HStack(spacing: 14) {
            if let clock, !clock.rang {
                Button { time(nil) } label: {
                    HStack(spacing: 14) {
                        TimerDial(clock: clock, seconds: seconds).frame(width: 64, height: 64)
                        Text(L10n.tr("轻点停下")).font(InkFont.caption(14)).foregroundStyle(theme.inkSoft)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier(tasting ? "follow.taste.timer.stop" : "follow.timer.stop")
                .transition(.opacity)
            } else {
                Button { time(seconds) } label: {
                    Label(clock == nil ? L10n.tr("计时 {0} 秒", seconds) : L10n.tr("再计时 {0} 秒", seconds), systemImage: "timer")
                }
                .labelStyle(InkLabelStyle())
                .buttonStyle(.inkQuiet)
                // The quiet button's own inset, so its icon starts on the margin.
                .padding(.leading, -12)
                .accessibilityIdentifier(tasting ? "follow.taste.timer.start" : "follow.timer.start")
                .transition(.opacity)
            }
            if clock?.rang == true {
                InkStatus(L10n.tr("好了"))
                    .transition(reduceMotion ? .opacity : .offset(y: 4).combined(with: .opacity))
            }
        }
        .frame(minHeight: 64, alignment: .leading)
    }
}

/// The time left inside a pen ring that draws itself round as it runs. Under Reduce Motion the ring stands still and
/// only the figures change.
private struct TimerDial: View {
    /// Nil before it starts, when the dial shows the whole `seconds`.
    let clock: FollowAlongScreen.StepClock?
    let seconds: Int
    var figures: CGFloat = 24
    @Environment(\.inkTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let pen = Pen(width: 2, wobble: 0.6, wavelength: 50, taper: 6, overshoot: 0, pressure: 0.25)

    var body: some View {
        ZStack {
            ring(color: theme.inkFaint, progress: 1)
            if let clock, !reduceMotion {
                TimelineView(.animation(minimumInterval: 1.0 / 20)) { context in
                    let elapsed = context.date.timeIntervalSince(clock.started) / clock.ends.timeIntervalSince(clock.started)
                    ring(color: theme.ink, progress: min(max(elapsed, 0), 1))
                }
            }
            // Written out second by second: the system's countdown text cuts handwritten figures off at the right. The
            // full time holds the place, so the figures stay put as they change.
            figure(seconds).hidden().overlay(alignment: .leading) {
                if let clock {
                    TimelineView(.periodic(from: clock.started, by: 1)) { context in
                        figure(max(0, Int(clock.ends.timeIntervalSince(context.date).rounded())))
                    }
                } else {
                    figure(seconds)
                }
            }
        }
    }

    private func figure(_ seconds: Int) -> some View {
        Text(verbatim: Duration.seconds(seconds).formatted(.time(pattern: .minuteSecond)))
            .font(InkFont.hand(figures))
            .monospacedDigit()
            .handRoom()
            .foregroundStyle(theme.ink)
            .fixedSize()
    }

    /// Round from twelve o'clock, the way a clock hand goes.
    private func ring(color: Color, progress: CGFloat) -> some View {
        InkLine(pen: Self.pen, seed: 43, color: color, progress: progress) { rect in
            Path { path in
                path.addArc(center: CGPoint(x: rect.midX, y: rect.midY), radius: min(rect.width, rect.height) / 2 - 3,
                            startAngle: .degrees(-90), endAngle: .degrees(270), clockwise: false)
            }
        }
    }
}

/// A step's timer while another page is in view: the time left, or "好了" once it rang. A tap goes back to the step.
private struct TimerTag: View {
    let clock: FollowAlongScreen.StepClock
    let open: () -> Void
    @Environment(\.inkTheme) private var theme

    var body: some View {
        Button(action: open) {
            HStack(spacing: 5) {
                Image(systemName: clock.rang ? "checkmark" : "timer").font(.system(size: 13, weight: .regular))
                if clock.rang {
                    Text(L10n.tr("好了"))
                } else {
                    Text(timerInterval: clock.started...clock.ends, countsDown: true).monospacedDigit()
                }
            }
            .font(InkFont.caption(15))
            .foregroundStyle(clock.rang ? theme.accent : theme.ink)
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint(clock.page == .taste ? L10n.tr("尝一口") : L10n.tr("回到第 {0} 步", clock.step + 1))
        .accessibilityIdentifier("follow.timer.return")
    }
}

/// An ingredient with its measure. Large on step pages so it reads at arm's length; the amount drops to its own line
/// when the row can't hold both (large text, long names). `trailing` is an optional end column (the cart button).
private struct MeasureRow<Trailing: View>: View {
    let measure: Measure
    let servings: Int
    /// Step pages name what actually goes in; the prep list keeps the recipe's wording and shows a status mark.
    let onStep: Bool
    let perGlass: Bool
    let trailing: Trailing
    @Environment(\.inkTheme) private var theme

    init(measure: Measure, servings: Int, onStep: Bool, perGlass: Bool = false, @ViewBuilder trailing: () -> Trailing) {
        self.measure = measure
        self.servings = servings
        self.onStep = onStep
        self.perGlass = perGlass
        self.trailing = trailing()
    }

    private var size: CGFloat { onStep ? 25 : 19 }
    private var name: String { onStep ? measure.useName : measure.name }
    private var note: String? { onStep ? measure.stepNote : measure.prepNote }
    /// A missing line is the one to notice on the prep list; on a step it steps back, as there is nothing to pour.
    private var nameColor: Color {
        guard measure.status == .missing else { return theme.ink }
        return onStep ? theme.inkSoft : theme.accent
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    // Whole, or the row gives way to the two-line layout below.
                    label.fixedSize()
                    LeaderDots().alignmentGuide(.firstTextBaseline) { d in d[.bottom] - 3 }.frame(minWidth: 10)
                    amount
                    trailing
                }
                VStack(alignment: .trailing, spacing: 2) {
                    label.frame(maxWidth: .infinity, alignment: .leading)
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        amount
                        trailing
                    }
                }
            }
            if let note {
                Text(amounts: note, size: 13)
                    .font(InkFont.caption(13))
                    .foregroundStyle(theme.inkSoft)
                    .padding(.leading, onStep ? 0 : 28)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, onStep ? 10 : 7)
    }

    /// Carries what VoiceOver reads for the whole line; the amount and note beside it stay quiet, the cart button doesn't.
    private var label: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            if !onStep {
                LineStatusMark(status: measure.status).frame(width: 18, height: 18).alignmentGuide(.firstTextBaseline) { d in d[.bottom] - 3 }
            }
            Text(name)
                .font(InkFont.item(size))
                .foregroundStyle(nameColor)
            if let tag = measure.tag {
                Text(tag).font(InkFont.caption(size * 0.7)).foregroundStyle(theme.inkSoft)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(measure.spoken(onStep: onStep, servings: servings, perGlass: perGlass))
    }

    private var amount: some View {
        AmountText(amount: measure.amount, servings: servings,
                   perGlass: perGlass || (onStep && measure.individual && servings > 1),
                   nameSize: size, figureSize: onStep ? 34 : 22, approximate: measure.approximate,
                   color: measure.status == .missing && onStep ? theme.inkSoft : theme.ink)
            .accessibilityHidden(true)
    }
}

extension MeasureRow where Trailing == EmptyView {
    init(measure: Measure, servings: Int, onStep: Bool, perGlass: Bool = false) {
        self.init(measure: measure, servings: servings, onStep: onStep, perGlass: perGlass) { EmptyView() }
    }
}

/// An amount set like a price on a menu: figures hand-written, the words around them small. "加满" is the instruction
/// and keeps the name's size, its volume only a guide. Drinks made glass by glass show one glass's worth, then "× 2 杯".
private struct AmountText: View {
    let amount: Amount
    let servings: Int
    let perGlass: Bool
    /// The ingredient name's size beside it.
    let nameSize: CGFloat
    let figureSize: CGFloat
    var approximate = false
    let color: Color
    @Environment(\.inkTheme) private var theme

    var body: some View {
        Text(styled).foregroundStyle(color).fixedSize()
    }

    private var words: Font { InkFont.caption(nameSize * 0.7) }

    private var styled: AttributedString {
        let scaled = perGlass ? 1 : servings
        let value = amount.unit == .topUp ? Amount(amount.value, .ml) : amount
        let text = Text.readableVolumes(in: Serving.text(for: value, servings: scaled))
        var result = if amount.unit == .topUp {
            piece(L10n.tr("加满"), InkFont.item(nameSize)) + piece(L10n.tr(" 约 ") + text, words)
        } else {
            figures(approximate ? L10n.tr("约 {0}", text) : text)
        }
        if perGlass {
            var times = piece(L10n.tr(" × {0} 杯", servings), words)
            times.foregroundColor = theme.inkSoft
            result += times
        }
        return result
    }

    private func piece(_ string: String, _ font: Font) -> AttributedString {
        var piece = AttributedString(string)
        piece.font = font
        return piece
    }

    private func figures(_ text: String) -> AttributedString {
        var result = AttributedString(), run = "", inFigure = false
        func flush() {
            guard !run.isEmpty else { return }
            result += piece(run, inFigure ? InkFont.hand(figureSize) : words)
            run = ""
        }
        for character in text {
            // "1½ oz": the fraction is part of the figure, in the same hand.
            let isFigure = (character.isASCII && character.isWholeNumber) || "¼½¾⅓⅔⅛".contains(character) || (character == "." && inFigure)
            if isFigure != inFigure {
                flush()
                inFigure = isFigure
            }
            run.append(character)
        }
        flush()
        return result
    }
}

/// A garnish on the prep list: nothing to measure and nothing to own, just something to have ready.
private struct GarnishRow: View {
    let garnish: Garnish
    @Environment(\.inkTheme) private var theme

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("—").font(InkFont.body(15)).foregroundStyle(theme.inkFaint).frame(width: 18)
            Text(garnish.name).font(InkFont.item(19)).foregroundStyle(theme.ink)
        }
        .padding(.vertical, 7)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.tr("装饰：{0}", garnish.name))
    }
}

/// Stand-ins to make before starting, on a slip of paper like the recipe page's tips.
private struct MakeAheadNote: View {
    let lines: [String]
    let keep: [String]
    @Environment(\.inkTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L10n.tr("先做好")).font(InkFont.item(17)).foregroundStyle(theme.ink)
            ForEach(lines, id: \.self) { line in
                BalancedText(line, keeping: keep) { $0.font(InkFont.body(15.5)).foregroundStyle(theme.ink.opacity(0.85)).lineSpacing(3) }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 3).fill(theme.paperShade)
                .rotationEffect(.degrees(-0.6))
        }
        .accessibilityElement(children: .combine)
    }
}

/// The tools for tonight standing on one counter from the margin, wrapping to another row when they run out of room.
private struct ToolShelf: View {
    let tools: [BarTool]
    /// Drinks being made: a serving glass each.
    let glasses: Int
    @Environment(\.inkTheme) private var theme

    var body: some View {
        WrappingRow(spacing: 12, rowSpacing: 18) {
            ForEach(tools, id: \.self) { tool in
                VStack(spacing: 8) {
                    BarToolIllustration(tool, seed: InkRandom.hash(tool.name)).frame(width: 60, height: 84)
                    Text(label(tool)).font(InkFont.caption(14)).foregroundStyle(theme.ink).fixedSize()
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.tr("要用到：") + tools.map { label($0, spoken: true) }.joined(separator: L10n.listSeparator))
    }

    private func label(_ tool: BarTool, spoken: Bool = false) -> String {
        guard case .glass = tool, glasses > 1 else { return tool.name }
        return spoken ? L10n.tr("{0} 个{1}", glasses, tool.name) : "\(tool.name) × \(glasses)"
    }
}

/// Subviews left to right at their own size, wrapping onto as few rows as they need, filled evenly; each row stands
/// on one line.
private struct WrappingRow: Layout {
    var spacing: CGFloat
    var rowSpacing: CGFloat

    private struct Row {
        var indices: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = rows(subviews, width: proposal.width ?? .infinity)
        let height = rows.map(\.height).reduce(0, +) + rowSpacing * CGFloat(max(rows.count - 1, 0))
        return CGSize(width: rows.map(\.width).max() ?? 0, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in rows(subviews, width: bounds.width) {
            var x = L10n.isRTL ? bounds.maxX : bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: L10n.isRTL ? x - size.width : x, y: y + row.height - size.height), proposal: .unspecified)
                x += (L10n.isRTL ? -1 : 1) * (size.width + spacing)
            }
            y += row.height + rowSpacing
        }
    }

    private func rows(_ subviews: Subviews, width: CGFloat) -> [Row] {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let fewest = rows(sizes, width: width)
        guard fewest.count > 1 else { return fewest }
        // The same number of rows with the same count in each, the extra ones on top, when they fit.
        let even = rows(sizes, width: width, perRow: Int((Double(sizes.count) / Double(fewest.count)).rounded(.up)))
        return even.count == fewest.count && even.allSatisfy { $0.width <= width } ? even : fewest
    }

    private func rows(_ sizes: [CGSize], width: CGFloat, perRow: Int = .max) -> [Row] {
        var rows: [Row] = [], row = Row()
        for (index, size) in sizes.enumerated() {
            if !row.indices.isEmpty, row.indices.count == perRow || row.width + spacing + size.width > width {
                rows.append(row)
                row = Row()
            }
            row.width += (row.indices.isEmpty ? 0 : spacing) + size.width
            row.height = max(row.height, size.height)
            row.indices.append(index)
        }
        if !row.indices.isEmpty { rows.append(row) }
        return rows
    }
}

/// A pen line that draws itself further along as the steps go by.
private struct ProgressLine: View {
    let fraction: CGFloat
    let description: String
    @Environment(\.inkTheme) private var theme

    var body: some View {
        ZStack {
            HandRule(seed: 61, color: theme.inkFaint)
            InkLine(pen: Pen(width: 2.4, wobble: 0.6, wavelength: 60, taper: 8, overshoot: 0, pressure: 0.25), seed: 62,
                    color: theme.ink, progress: fraction) { rect in
                var path = Path()
                path.move(to: CGPoint(x: rect.minX, y: rect.midY))
                path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
                return path
            }
            .frame(height: 6)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.tr("进度"))
        .accessibilityValue(description)
    }
}

/// Paper fading in over the foot of the pages, so a page that runs on below reads as one that scrolls. The paper is
/// the grained one, so it meets the bar below without a seam.
private struct PaperFade: View {
    static let height: CGFloat = 24

    var body: some View {
        PaperBackground()
            .mask(LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom))
            .frame(height: Self.height)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// The pages with their buttons below; on an open iPhone Duo the buttons stand on the right page only, and the words
/// on the left run the whole height.
private struct PagesAndBar<Pages: View, Bar: View>: View {
    @ViewBuilder let pages: Pages
    @ViewBuilder let bar: Bar
    @State private var height: CGFloat = 0
    @Environment(\.paperFold) private var fold

    var body: some View {
        let layout = fold.span == nil ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(ZStackLayout(alignment: .bottomTrailing))
        layout {
            pages.environment(\.facingBar, fold.span == nil ? 0 : height)
            bar
                .frame(maxWidth: fold.span == nil ? 850 : .infinity)
                .background { if fold.span != nil { PaperBackground().overlay(alignment: .top) { PaperFade().offset(y: -PaperFade.height) } } }
                .onGeometryChange(for: CGFloat.self, of: \.size.height) { height = $0 }
                .padding(.leading, fold.span?.upperBound ?? 0)
        }
    }
}

/// A bottom-bar button: the standard ink button, full width, with its icon on either side.
private struct PageButton: View {
    let title: String
    var icon: String?
    var iconTrailing = false
    let primary: Bool
    let action: () -> Void
    @Environment(\.paperFold) private var fold

    var body: some View {
        Button(action: action) {
            Group {
                if let icon {
                    Label { Text(title).lineLimit(1) } icon: { Image(systemName: icon) }
                        .labelStyle(InkLabelStyle(iconTrailing: iconTrailing))
                } else {
                    Text(title).lineLimit(1)
                }
            }
            // Lying flat under a half-open iPhone Duo, a bigger target for wet hands.
            .frame(maxWidth: .infinity, minHeight: fold.bend == nil ? nil : 46)
        }
        .buttonStyle(primary ? .ink : .inkSecondary)
    }
}

/// Children side by side at equal widths. Its ideal width is what the widest child needs at that share,
/// so a `ViewThatFits` around it switches to a stack before any label is cut short.
struct EqualWidthRow: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard !subviews.isEmpty else { return .zero }
        let gaps = spacing * CGFloat(subviews.count - 1)
        let widest = subviews.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0
        let width = proposal.width ?? widest * CGFloat(subviews.count) + gaps
        let share = ProposedViewSize(width: (width - gaps) / CGFloat(subviews.count), height: nil)
        return CGSize(width: width, height: subviews.map { $0.sizeThatFits(share).height }.max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard !subviews.isEmpty else { return }
        let share = (bounds.width - spacing * CGFloat(subviews.count - 1)) / CGFloat(subviews.count)
        for (index, subview) in subviews.enumerated() {
            subview.place(at: CGPoint(x: bounds.minX + CGFloat(index) * (share + spacing), y: bounds.minY),
                          proposal: ProposedViewSize(width: share, height: bounds.height))
        }
    }
}

/// Horizontal pages that follow the finger, built from plain state and a drag so it behaves the same on iOS and macOS.
struct Pager<Content: View>: View {
    let index: Int
    let count: Int
    /// Asks the owner to turn to a page; the owner clamps and animates.
    let go: (Int) -> Void
    @ViewBuilder let page: (Int) -> Content
    @GestureState(resetTransaction: Transaction(animation: .pageTurn)) private var drag: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.layoutDirection) private var layoutDirection

    private var rtl: Bool { layoutDirection == .rightToLeft }

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            HStack(spacing: 0) {
                ForEach(0..<count, id: \.self) { position in
                    let i = rtl ? count - 1 - position : position
                    // Only the page in view and its neighbours are built; the rest just hold their place. VoiceOver
                    // doesn't drag, so it gets the page in view alone: the page it turned away from is gone, not
                    // hidden, and its focus can't stay behind on it.
                    Group {
                        if abs(i - index) <= (voiceOver ? 0 : 1) { page(i) } else { Color.clear }
                    }
                    .frame(width: width, height: proxy.size.height, alignment: .top)
                    .environment(\.layoutDirection, layoutDirection)
                    .accessibilityHidden(i != index)
                }
            }
            .offset(x: -CGFloat(rtl ? count - 1 - index : index) * width + drag)
            // With Reduce Motion, pages swap in place instead of sliding back after a drag.
            .transaction { if reduceMotion { $0.animation = nil } }
            .contentShape(.rect)
            .simultaneousGesture(swipe(width: width))
        }
        // Page geometry uses physical coordinates; each page restores the reader's text direction above.
        .environment(\.layoutDirection, .leftToRight)
        .clipped()
        .accessibilityElement(children: .contain)
        .accessibilityScrollAction { edge in
            switch edge {
            case .trailing, .bottom: go(index + 1)
            case .leading, .top: go(index - 1)
            }
        }
    }

    private func swipe(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 16)
            .updating($drag) { value, state, _ in
                let dx = value.translation.width
                guard abs(dx) > abs(value.translation.height) else { return }
                // Resist at either end instead of sliding into nothing.
                let logicalDX = rtl ? -dx : dx
                let pastEnd = (index == 0 && logicalDX > 0) || (index == count - 1 && logicalDX < 0)
                state = pastEnd ? dx * 0.25 : dx
            }
            .onEnded { value in
                guard abs(value.translation.width) > abs(value.translation.height) else { return }
                let projected = value.predictedEndTranslation.width * (rtl ? -1 : 1)
                if projected < -width / 3 { go(index + 1) } else if projected > width / 3 { go(index - 1) }
            }
    }
}

extension Animation {
    /// A page turning under the finger: quick, with a little settle.
    fileprivate static var pageTurn: Animation { .spring(duration: 0.45, bounce: 0.12) }
}
