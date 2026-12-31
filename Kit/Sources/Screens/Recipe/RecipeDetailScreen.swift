import Catalog
import Engine
import Ink
import SwiftUI

/// A recipe, written like a page from a bartender's notebook. The first screen shows the drink, what it still needs and
/// the start of its ingredients; drinks like it and where it comes from follow the method.
public struct RecipeDetailScreen: View {
    public struct Model: Sendable {
        public var recipe: Recipe
        public var strength: Strength
        public var lines: [LineMatch]
        public var catalog: Catalog
        public var versions: [Recipe]
        public var isFavorite: Bool
        /// "我的收藏" under the heart, the first time a drink is kept.
        public var showsFavoriteHint: Bool
        public var tweaks: [RecipeTweak]

        public init(recipe: Recipe, strength: Strength, lines: [LineMatch], catalog: Catalog, isFavorite: Bool,
                    versions: [Recipe] = [], showsFavoriteHint: Bool = false, tweaks: [RecipeTweak] = []) {
            self.versions = versions
            self.recipe = recipe
            self.strength = strength
            self.lines = lines
            self.catalog = catalog
            self.isFavorite = isFavorite
            self.showsFavoriteHint = showsFavoriteHint
            self.tweaks = tweaks
        }

        public var missingCount: Int { lines.filter { $0.status.blocksMaking }.count }
    }

    public struct Actions {
        public var followAlong: (Int) -> Void
        public var log: () -> Void
        public var selectVersion: (Recipe) -> Void
        /// Open an ingredient's page (`IngredientDetailScreen`), as the cabinet does.
        public var openIngredient: (Ingredient) -> Void
        /// Puts a missing ingredient on the shelf, and says how many more drinks that makes.
        public var shelve: ((Ingredient) -> Int)?
        /// "报告配方问题": write to us about this recipe. Hidden when nil, and on the user's own recipes.
        public var reportProblem: (() -> Void)?
        public var batch: (() -> Void)?
        public var addToMenu: (() -> Void)?
        public var stamp: String?
        public var replay: (RecipeSnapshot) -> Void

        public init(followAlong: @escaping (Int) -> Void, log: @escaping () -> Void, selectVersion: @escaping (Recipe) -> Void = { _ in },
                    openIngredient: @escaping (Ingredient) -> Void = { _ in },
                    shelve: ((Ingredient) -> Int)? = nil, reportProblem: (() -> Void)? = nil, batch: (() -> Void)? = nil,
                    addToMenu: (() -> Void)? = nil, stamp: String? = nil,
                    replay: @escaping (RecipeSnapshot) -> Void = { _ in }) {
            self.followAlong = followAlong
            self.log = log
            self.selectVersion = selectVersion
            self.openIngredient = openIngredient
            self.shelve = shelve
            self.reportProblem = reportProblem
            self.batch = batch
            self.addToMenu = addToMenu
            self.stamp = stamp
            self.replay = replay
        }
    }

    let model: Model
    let actions: Actions
    @State private var servings = 1
    @State private var showingDemonstration = false
    @State private var followAfterDemonstration = false
    /// The page's visible height, and how far below the drawing the second ingredient ends: together they say how tall
    /// the drawing can be with the first two ingredients still on the first screen. 0 until measured.
    @State private var visibleHeight: CGFloat = 0
    @State private var fold: ClosedRange<CGFloat>?
    @State private var heroBottom: CGFloat = 0
    @State private var firstLinesBottom: CGFloat = 0
    /// The drink has been poured: the seal goes down after it.
    @State private var poured = false
    /// How many times each ingredient line has been pointed out by the status, to pulse its mark.
    @State private var pointedOut: [Int: Int] = [:]
    @Environment(\.inkTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.isStaticRender) private var isStatic
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openURL) private var openURL
    @Environment(\.openHomeBar) private var openBar
    @Environment(\.practicedCocktails) private var practiced
    @Environment(\.folioImageRenderer) private var renderImage
    @Environment(\.inkZoom) private var zoom
    @State private var followSource = "follow-button-" + UUID().uuidString
    @State private var scroll = PaintScroll()
    /// A page of its own stage: only the first page's drink arrives with its paint as it was left there.
    @State private var ownStage = PaintStage()
    @State private var arrived = false
    @State private var strokeRoom: CGFloat = 345
    /// The page being pulled down from its top, to go back to where it came from.
    @State private var pull = PagePull()
    @Environment(\.foldBack) private var foldBack
    @Environment(\.isRehearsal) private var isRehearsal

    public init(model: Model, actions: Actions) {
        self.model = model
        self.actions = actions
    }

    private var recipe: Recipe { model.recipe }
    /// The gap between two open pages, margins included, inside the page's own margins.
    private var spread: ClosedRange<CGFloat>? {
        guard !typeSize.isAccessibilitySize else { return nil }
        return fold.map { ($0.lowerBound - Self.margin * 2)...$0.upperBound }
    }
    private static let margin: CGFloat = 19

    /// The drink as paint, where there is a print to paint it on.
    private var drink: PaintDrink? { PaintCanvas.paints || isStatic ? PaintDrink.of(recipe, catalog: model.catalog) : nil }
    private var stage: PaintStage { !isRehearsal && PaintStage.shared.drink?.id == recipe.id ? .shared : ownStage }

    public var body: some View {
        PaintPage { page in sheet(on: page) }
    }

    private func sheet(on page: PaintFrame) -> some View {
        ScrollViewReader { scroller in
            InkScroll {
                // Read across the whole of an open iPhone Duo, the drink stays on the left page while its recipe turns
                // on the right.
                PaperColumns(enabled: spread != nil, breakpoint: 0, fold: spread) {
                    VStack(alignment: .leading, spacing: 0) {
                        frontispiece(on: page) { line in point(at: line, with: scroller) }
                        if !recipe.isPersonal && model.versions.count > 1 { versionPicker.padding(.top, 14) }
                        if typeSize.isAccessibilitySize { actionButtons.padding(.top, 20) }
                        if recipe.isPersonal {
                            HStack {
                                Text(verbatim: recipe.glass.name).font(InkFont.body(19))
                                Text(verbatim: recipe.ice.name).font(InkFont.english(19)).foregroundStyle(theme.inkSoft)
                            }.padding(.top, 16)
                        }
                    }
                    .staysOnPage(spread != nil)
                    VStack(alignment: .leading, spacing: 0) {
                        ingredients.padding(.top, 14)
                        if recipe.isPersonal, let add = actions.addToMenu {
                            Button(action: add) {
                                Text(verbatim: "＋ " + L10n.tr("加入酒单")).font(InkFont.body(16))
                                    .padding(.horizontal, 20).frame(minHeight: 44)
                                    .overlay(Capsule().stroke(theme.accent.opacity(0.5), lineWidth: 0.7))
                            }.buttonStyle(.plain).foregroundStyle(theme.accent).frame(maxWidth: .infinity)
                                .padding(.top, 10).accessibilityIdentifier("recipe.menu")
                        }
                        if recipe.isPersonal {
                            HStack {
                                if let batch = actions.batch { batchButton(batch) }
                                Spacer()
                                ServingsStepper(servings: $servings)
                            }
                        }
                        SpecStrip(recipe: recipe, strength: model.strength).padding(.top, 14)
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 12) { recipeTools }.fixedSize(horizontal: true, vertical: false)
                            VStack { recipeTools }
                        }.frame(maxWidth: .infinity).padding(.top, 10)
                        if recipe.isPersonal && model.versions.count > 1 { versionPicker.padding(.top, 14) }
                        if !model.tweaks.isEmpty {
                            RecipeTweaks(entries: model.tweaks, catalog: model.catalog, replay: actions.replay).padding(.top, 30)
                        }
                        steps.padding(.top, 30)
                        if !recipe.tips.isEmpty { tips.padding(.top, 28) }
                        if let story = recipe.story { StoryNote(text: story).padding(.top, 28) }
                        source.padding(.top, 30)
                        if let report = actions.reportProblem, !recipe.isPersonal {
                            InkTextLink(L10n.tr("配方有不对的地方？"), title: L10n.tr("报告配方问题"), action: report)
                                .frame(maxWidth: .infinity)
                                .padding(.top, 24)
                        }
                        Color.clear.frame(height: 120)
                    }
                }
                .frame(maxWidth: spread == nil ? 720 : nil)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, Self.margin)
                .coordinateSpace(.named(Self.page))
                // The glass is already in place when the page arrives; the words come in around it.
                .opacity(isShown ? 1 : 0).offset(y: isShown || reduceMotion ? 0 : 8)
                .modifier(PulledAway(pull: pull))
            }
            .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y + $0.contentInsets.top } action: { _, value in
                scroll.y = spread == nil ? value : 0
                if !isRehearsal { RecipeStand.isInSight = value < 60 }
                if foldBack != nil { pull.moved(to: value) }
            }
            .onScrollPhaseChange { before, now, context in
                let top = context.geometry.contentOffset.y + context.geometry.contentInsets.top
                if now == .interacting { pull.begin(at: top) } else if before == .interacting, pull.letGo() { foldBack?.action() }
            }
            .sensoryFeedback(.impact(weight: .light, intensity: 0.6), trigger: pull.isFar) { _, far in far }
            // The scroll view's own frame lies between the navigation bar and the buttons.
            .onScrollGeometryChange(for: CGFloat.self) { $0.containerSize.height } action: { visibleHeight = $1 }
            // Laid out flat, the gallery has no scroll view to ask: the page's own frame, above the buttons, stands in.
            .frame(minHeight: isStatic ? 0 : nil, maxHeight: isStatic ? .infinity : nil, alignment: .top)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { if isStatic { visibleHeight = $0 } }
        }
        .paperGutter()
        .environment(\.paperFold, PaperFold(span: spread == nil ? nil : fold))
        .background(alignment: .top) {
            if let drink {
                PaintBackdrop(stage: stage, drink: drink, page: page, area: glassArea(on: page), scroll: scroll)
            }
        }
        .background(PaperBackground())
        .onChange(of: page, initial: true) { _, page in
            // Before its first layout the page has no height worth remembering.
            if spread == nil, !isRehearsal, page.size.height > 240 { RecipeStand.last = (page.origin.y, page.size.height) }
        }
        // Beside the first page, a swipe there takes the shared stage away and this page's glass moves to its own.
        .task(id: [recipe.id, stage === PaintStage.shared ? "shared" : "own"]) {
            guard let drink, !isRehearsal else { return }
            RecipeStand.isInSight = spread == nil
            stage.show(drink, entrance: arrived ? .painted : .wet)
            withAnimation(.easeOut(duration: isStatic || reduceMotion ? 0 : 0.24)) { arrived = true }
        }
        .overlay(alignment: .topTrailing) { favoriteHint }
        .safeAreaInset(edge: .bottom) {
            if !typeSize.isAccessibilitySize { actionBar.padding(.leading, fold?.upperBound ?? 0).opacity(isShown ? 1 : 0).modifier(PulledAway(pull: pull)) }
        }
        .readsFold($fold, leaving: 320)
        .sheet(isPresented: $showingDemonstration, onDismiss: {
            if followAfterDemonstration { followAfterDemonstration = false; actions.followAlong(servings) }
        }) {
            if let demonstration {
                NavigationStack {
                    MixingPreviewScreen(plan: demonstration, close: { showingDemonstration = false }, follow: {
                        followAfterDemonstration = true
                        showingDemonstration = false
                    })
                }
            }
        }
    }

    private var isShown: Bool { drink == nil || arrived || isStatic || isRehearsal }

    /// Scrolls the ingredient list to `line` and pulses its mark, so the status line shows what it means.
    private func point(at line: Int, with scroller: ScrollViewProxy) {
        withAnimation(reduceMotion ? nil : .snappy) { scroller.scrollTo(Self.lineID(line), anchor: .center) }
        if !reduceMotion { pointedOut[line, default: 0] += 1 }
    }

    private static func lineID(_ index: Int) -> String { "ingredient-\(index)" }

    // MARK: Sections

    nonisolated private static let page = "recipe-page"

    /// The drawing is 270 tall, and gives way (down to 190) only as far as it takes to show the first two ingredients
    /// on the first screen: on a short phone, at large text sizes, or under long words.
    nonisolated static func heroHeight(visible: CGFloat, below: CGFloat) -> CGFloat {
        guard visible > 0, below > 0 else { return 270 }
        // 4 above the drawing, and a little room before the buttons' fade.
        return min(270, max(190, visible - below - 4 - 12))
    }

    private var shouldPrintPersonal: Bool {
        recipe.isPersonal && !isStatic && renderImage != nil
    }

    /// Where the glass stands above its name. Read across an open iPhone Duo, it has the left page to itself.
    private func glassArea(on page: PaintFrame) -> CGRect {
        guard let fold, spread != nil else { return RecipeStand.area(width: page.size.width, page: page.size.height) }
        return CGRect(x: 24, y: 2, width: fold.lowerBound - 48, height: min(420, page.size.height * 0.62) - 30)
    }

    /// The painted page: the glass on the sheet behind, then its name.
    private func painted(on page: PaintFrame, point: @escaping (Int) -> Void) -> some View {
        let echo = !recipe.nameEn.isEmpty && L10n.showsEnglishEcho(recipe.nameEn, title: recipe.name)
        return VStack(alignment: .leading, spacing: 0) {
            Color.clear.frame(height: glassArea(on: page).height + 30)
                .paintTouches(stage)
                .accessibilityElement()
                .accessibilityLabel(recipe.name)
                .accessibilityAction { stage.finish() }
                .accessibilityIdentifier("recipe.glass")
            VStack(alignment: .leading, spacing: 5) {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 11) { names(echo).fixedSize() }
                    VStack(alignment: .leading, spacing: 1) { names(echo) }
                }
                ZStack(alignment: .topLeading) {
                    Text(verbatim: recipe.tagline).font(InkFont.body(15)).foregroundStyle(theme.inkSoft)
                        .lineSpacing(3).fixedSize(horizontal: false, vertical: true)
                        .opacity(stage.isBusy ? 0 : 1)
                    PourLabel(stage: stage).transition(.identity)
                }
                .transaction { $0.animation = nil }
                if hasPantry { status(point: point).padding(.vertical, 2) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(theme.ink)
    }

    @ViewBuilder private func names(_ echo: Bool) -> some View {
        Text(verbatim: echo ? recipe.nameEn : recipe.name)
            .font(echo || InkFont.isLatin ? .custom(InkFont.serif, size: 40, relativeTo: .title) : InkFont.title(30))
            .accessibilityAddTraits(.isHeader)
        if echo { Text(verbatim: recipe.name).font(InkFont.body(18)) }
    }

    private var hero: some View {
        let height = spread != nil ? min(340, max(190, visibleHeight * 0.52)) : recipe.isPersonal ? min(250, max(190, visibleHeight * 0.37)) : min(198, Self.heroHeight(visible: visibleHeight, below: firstLinesBottom - heroBottom))
        return ZStack {
            if FolioDrink.hasPlate(for: recipe, theme: theme) || shouldPrintPersonal {
                Group {
                    if shouldPrintPersonal, let renderImage {
                        PersonalPlate(recipe: recipe, height: height, render: renderImage)
                            .frame(width: height, height: height)
                            .id(recipe)
                    } else {
                        FolioPlate(recipe.id)
                    }
                }
                    .frame(height: height)
                    .modifier(PrintReveal(visible: isStatic || reduceMotion || poured))
                    .task(id: recipe.id) {
                        guard !poured else { return }
                        withAnimation(isStatic || reduceMotion ? nil : .easeOut(duration: 0.82)) { poured = true }
                    }
            } else {
                                PortraitLight(hex: PortraitLight.signature(of: recipe.look.colors))
                    .frame(width: 230 * height / 270, height: 230 * height / 270)
                    .offset(x: 18 * height / 270, y: 6 * height / 270)
                DrinkIllustration(recipe).onAppear { poured = true }
                    .frame(height: height)
            }
        }
        .frame(maxWidth: .infinity)
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(Self.page)).maxY } action: { heroBottom = $0 }
        .padding(.top, 4)
    }

    private var hasPantry: Bool {
        !recipe.isPersonal && model.lines.contains { line in
            switch line.status {
            case .have(let id): !Pantry.staples.contains(id)
            case .substitute, .uncertain: true
            case .missing, .optionalMissing: false
            }
        }
    }

    @ViewBuilder private func frontispiece(on page: PaintFrame, point: @escaping (Int) -> Void) -> some View {
        if drink != nil { painted(on: page, point: point) } else { printed(point: point) }
    }

    /// The reader's own drinks and edited ones, which have no print to paint on.
    private func printed(point: @escaping (Int) -> Void) -> some View {
        VStack(spacing: 5) {
            if recipe.isPersonal {
                if let stamp = actions.stamp {
                    Text(verbatim: stamp).font(InkFont.hand(22)).foregroundStyle(theme.accent)
                }
            } else {
                let echo = !recipe.nameEn.isEmpty && L10n.showsEnglishEcho(recipe.nameEn, title: recipe.name)
                Text(verbatim: echo ? recipe.nameEn : recipe.name)
                    .font(echo || InkFont.isLatin ? .custom(InkFont.serif, size: 36, relativeTo: .title) : InkFont.body(24))
                    .accessibilityAddTraits(.isHeader)
                if echo { Text(verbatim: recipe.name).font(InkFont.body(19)) }
            }
            hero
            if recipe.isPersonal {
                Text(verbatim: recipe.name).font(InkFont.body(24)).accessibilityAddTraits(.isHeader)
            }
            if !recipe.tagline.isEmpty {
                Text(verbatim: recipe.tagline).font(InkFont.body(15)).foregroundStyle(theme.inkSoft)
                    .lineSpacing(3).fixedSize(horizontal: false, vertical: true).padding(.top, 4)
            }
            if hasPantry { status(point: point).padding(.vertical, 10) }
        }
        .multilineTextAlignment(.center).foregroundStyle(theme.ink)
        .padding(recipe.isPersonal ? 16 : 0)
        .overlay {
            if recipe.isPersonal {
                Rectangle().stroke(theme.ink.opacity(0.3), lineWidth: 0.8)
                Rectangle().inset(by: 4).stroke(theme.ink.opacity(0.3), lineWidth: 0.8)
            }
        }
    }

    @ViewBuilder private var recipeTools: some View {
        if recipe.isPersonal && openBar.isAvailable {
            Button { zoom.from(followSource) { actions.followAlong(servings) } } label: {
                Label(L10n.tr("跟着调"), systemImage: "arrow.forward").labelStyle(InkLabelStyle())
            }.inkZoomSource(followSource).buttonStyle(.inkQuiet).accessibilityIdentifier("recipe.follow")
        }
        if recipe.isPersonal && openBar.isAvailable && demonstration != nil {
            Button { showingDemonstration = true } label: {
                Label(L10n.tr("看调酒"), systemImage: "play.fill").labelStyle(InkLabelStyle())
            }.buttonStyle(.inkQuiet).accessibilityIdentifier("recipe.demonstration")
        }
        Button(action: actions.log) {
            Label(L10n.tr("记一杯"), systemImage: "square.and.pencil").labelStyle(InkLabelStyle())
        }
        .buttonStyle(.inkQuiet)
        .accessibilityIdentifier("recipe.log")
    }

    /// What the drink still needs, by name when it is one thing; a tap takes the list to that line. A drink that can be
    /// made gets a small confirmation once it has been poured.
    @ViewBuilder private func status(point: @escaping (Int) -> Void) -> some View {
        let lines = model.lines
        if let index = lines.firstIndex(where: { $0.status.needsConfirmation }) {
            StatusLink(color: theme.accent, action: { point(index) }) { Text(L10n.tr("需确认品类")) }
        } else if let index = lines.firstIndex(where: { $0.status == .missing }) {
            if model.missingCount == 1 {
                let ingredient = lines[index].item.ingredient
                StatusLink(color: theme.accent, action: { point(index) }) {
                    Text(L10n.tr("还差{0}", model.catalog[ingredient]?.name ?? ingredient.rawValue))
                }
            } else {
                StatusLink(color: theme.inkSoft, action: { point(index) }) { CountText("还差 {0} 样", count: model.missingCount) }
            }
        } else if let index = lines.firstIndex(where: { if case .substitute = $0.status { true } else { false } }) {
            StatusLink(color: theme.inkSoft, action: { point(index) }) { Text(L10n.tr("替代后可调")) }
        } else {
            let status = InkStatus(L10n.tr("材料齐了"))
            ZStack {
                status.hidden()
                if poured || isStatic { status.confirmIn(delay: 0) }
            }
        }
    }

    private var versionPicker: some View {
        let label = Label(recipe.versionName, systemImage: "chevron.down").font(InkFont.item(17)).foregroundStyle(theme.ink)
        return Group {
            // A menu cannot be drawn into a still picture; the gallery shows what it reads.
            if isStatic {
                label
            } else {
                PaperMenu {
                    ForEach(model.versions) { version in
                        Button { actions.selectVersion(version) } label: {
                            Label(version.versionName, systemImage: version.id == recipe.id ? "checkmark" : "wineglass")
                        }
                    }
                } label: { label }
            }
        }
        .accessibilityIdentifier("recipe-version")
    }

    private func batchButton(_ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(L10n.tr("整瓶预调")).font(InkFont.item(14)).foregroundStyle(theme.inkSoft)
                .fixedSize().padding(.horizontal, 5).frame(minHeight: 44).contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    private var ingredients: some View {
        let paints = drink ?? PaintDrink.sketch(recipe, catalog: model.catalog)
        let marks = paints.map { PaintDrink.positions(of: model.lines.map(\.item), in: $0) } ?? [:]
        let fullest = paints?.paints.map(\.volume).max() ?? 1
        return VStack(alignment: .leading, spacing: 0) {
            if !recipe.isPersonal {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 5) {
                        MenuSectionTitle(title: L10n.tr("材料"), english: "Ingredients").fixedSize()
                        Spacer(minLength: 0)
                        if let batch = actions.batch { batchButton(batch) }
                        ServingsStepper(servings: $servings).fixedSize()
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        MenuSectionTitle(title: L10n.tr("材料"), english: "Ingredients")
                        ServingsStepper(servings: $servings)
                        if let batch = actions.batch { batchButton(batch) }
                    }
                }
                HandRule(seed: 41, color: theme.ink.opacity(0.7)).padding(.top, 6).padding(.bottom, 6)
            }
            ServingNote(recipe: recipe, servings: servings)
            ForEach(Array(model.lines.enumerated()), id: \.offset) { index, line in
                IngredientLine(line: line, catalog: model.catalog, servings: servings, localizeRecipeNote: !recipe.isPersonal,
                               paint: paints.flatMap { paints in marks[index].map { .init(stage: drink == nil ? nil : stage, drink: paints, index: $0, share: paints.paints[$0].volume / fullest, room: strokeRoom, dry: shows(line) && line.status == .missing) } },
                               showAvailability: hasPantry || actions.shelve != nil, pointedOut: pointedOut[index, default: 0],
                               open: actions.openIngredient, shelve: actions.shelve)
                    .id(Self.lineID(index))
                    .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(Self.page)).maxY } action: {
                        if index == min(1, model.lines.count - 1) { firstLinesBottom = $0 }
                    }
            }
            if !recipe.garnish.isEmpty {
                Text(verbatim: L10n.tr("装饰：{0}", recipe.garnish.map(\.name).joined(separator: L10n.listSeparator)))
                    .font(InkFont.body(15)).foregroundStyle(theme.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8).padding(.bottom, 4)
                    .accessibilityIdentifier("recipe.garnishes")
            }
            if let note = Self.measureNote(for: recipe.items) {
                Text(amounts: note, size: 13)
                    .font(InkFont.caption(13))
                    .foregroundStyle(theme.inkSoft)
                    .padding(.top, 6)
            }
        }
        // Strokes compare across rows, so they share one length whatever else a row holds.
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { strokeRoom = $0 }
    }

    private func shows(_ line: LineMatch) -> Bool { (hasPantry || actions.shelve != nil) && !Pantry.staples.contains(line.item.ingredient) }

    /// "1 抖 ≈ 0.8 ml · 1 吧勺 ≈ 5 ml": what the bar's own measures come to, in the units the rest is read in. A footnote
    /// under the list, only when the recipe uses them. Each pair is isolated (FSI…PDI) so right-to-left text keeps its
    /// number and unit together rather than running "ml · 1" into one stretch.
    nonisolated static func measureNote(for items: [RecipeItem]) -> String? {
        let units = [AmountUnit.dash, .barspoon].filter { unit in items.contains { $0.amount.unit == unit } }
        guard !units.isEmpty else { return nil }
        return units.map { unit in
            let one = Amount(1, unit)
            return "\u{2068}" + Serving.text(for: one) + " ≈ " + Serving.volume(one.millilitres ?? 0) + "\u{2069}"
        }.joined(separator: " · ")
    }

    private var steps: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                MenuSectionTitle(title: L10n.tr("做法"), english: "Method")
                Spacer(minLength: 8)
                if demonstration != nil && (!recipe.isPersonal || !openBar.isAvailable) {
                    Button { showingDemonstration = true } label: { Label(L10n.tr("看调酒"), systemImage: "play.circle") }
                        .buttonStyle(.inkQuiet)
                        .accessibilityIdentifier("recipe.demonstration")
                }
            }
            HandRule(seed: 42, color: theme.ink.opacity(0.7)).padding(.top, 6).padding(.bottom, 10)
            ForEach(Array(recipe.steps.enumerated()), id: \.offset) { index, step in
                HStack(alignment: .firstTextBaseline, spacing: 14) {
                    Text("\(index + 1)")
                        .font(InkFont.hand(26)).handRoom()
                        .foregroundStyle(theme.inkSoft)
                        .frame(width: 18, alignment: .center)
                    Text(amounts: step, size: 17)
                        .font(InkFont.body(17))
                        .foregroundStyle(theme.ink)
                        .lineSpacing(4)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, 8)
            }
        }
    }

    private var demonstration: MixingPlan? { MixingPlan(recipe: recipe, lines: model.lines, catalog: model.catalog) }

    private var tips: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "pencil.line").font(.system(size: 14))
                Text(L10n.tr("小贴士")).font(InkFont.item(17))
            }
            .foregroundStyle(theme.ink)
            ForEach(recipe.tips, id: \.self) { tip in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text("—").font(InkFont.body(15)).foregroundStyle(theme.inkSoft)
                    Text(amounts: tip, size: 15.5)
                        .font(InkFont.body(15.5))
                        .foregroundStyle(theme.ink.opacity(0.85))
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Where the recipe comes from, as a footnote: the note, then the link out.
    @ViewBuilder private var source: some View {
        let link = recipe.sourceURL.flatMap(URL.init(string:)).flatMap { ["http", "https"].contains($0.scheme ?? "") ? $0 : nil }
        if recipe.sourceNote != nil || link != nil {
            VStack(alignment: .leading, spacing: 4) {
                Text(L10n.tr("出处")).font(InkFont.caption(13)).foregroundStyle(theme.inkSoft).accessibilityAddTraits(.isHeader)
                if let note = recipe.sourceNote {
                    Text(note)
                        .font(InkFont.caption(13))
                        .foregroundStyle(theme.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let link {
                    Button { openURL(link) } label: {
                        Label(L10n.tr("查看配方来源"), systemImage: "arrow.up.forward")
                            .labelStyle(InkLabelStyle(iconTrailing: true))
                            .font(InkFont.caption(14))
                            .foregroundStyle(theme.ink)
                            .frame(minHeight: 44)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(.isLink)
                }
            }
        }
    }

    @ViewBuilder private var favoriteHint: some View {
        if model.showsFavoriteHint {
            Label(L10n.tr("我的收藏"), systemImage: "heart.fill").labelStyle(InkLabelStyle())
                .font(InkFont.caption(14))
                .foregroundStyle(theme.inkSoft)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                // Paper showing through around the words, without an edge, so they read over the page.
                .background { theme.paper.blur(radius: 6) }
                .padding(.trailing, 14)
                .transition(.opacity)
        }
    }

    private var actionBar: some View {
        actionButtons
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 19)
        .padding(.top, 10)
        .padding(.bottom, 8)
        // Paper under the whole bar, and the page fading into it just above.
        // What shows through the fade still answers a tap.
        .background { PaperFade(edge: .bottom, length: 28).padding(.top, -28) }
    }

    /// The same pair of actions as the printed recipe: follow it, or take the glass to the counter.
    @ViewBuilder private var actionButtons: some View {
        if openBar.isAvailable && recipe.isPersonal {
            mixButton
        } else if openBar.isAvailable {
            ViewThatFits(in: .horizontal) {
                actionRow
                // In long words and large type the pair stays on one line a while longer, a little smaller.
                if !typeSize.isAccessibilitySize { actionRow.dynamicTypeSize(...DynamicTypeSize.xLarge) }
                VStack(spacing: 0) { followButton; varyButton }.frame(maxWidth: .infinity)
            }
            .font(InkFont.item(19))
            .foregroundStyle(theme.ink)
        } else {
            followButton
        }
    }

    private var actionRow: some View {
        HStack(spacing: 18) { followButton.fixedSize(); Spacer(minLength: 0); varyButton.fixedSize() }
    }

    private var varyButton: some View {
        Button { openBar(recipe) } label: {
            Text(L10n.tr("调我的版本")).frame(minHeight: 44).contentShape(.rect)
        }
        .accessibilityValue(practiced.contains(recipe.cocktailID) ? CoastOrder.tr("已试调") : "")
        .buttonStyle(.plain).accessibilityIdentifier("recipe.mix")
    }

    private var mixButton: some View {
        Button { openBar(recipe) } label: { actionLabel(L10n.tr("再调这一杯"), systemImage: nil) }
        .accessibilityValue(practiced.contains(recipe.cocktailID) ? CoastOrder.tr("已试调") : "")
        .buttonStyle(.ink)
        .accessibilityIdentifier("recipe.mix")
    }

    private var followButton: some View {
        Button { zoom.from(followSource) { actions.followAlong(servings) } } label: {
            Text(L10n.tr("跟着调")).frame(minHeight: 44).contentShape(.rect)
        }
        .inkZoomSource(followSource)
        .buttonStyle(.plain)
        .accessibilityIdentifier("recipe.follow")
    }

    private func actionLabel(_ title: String, systemImage: String?) -> some View {
        Group {
            if let systemImage { Label(title, systemImage: systemImage).labelStyle(InkLabelStyle()) } else { Text(title) }
        }
        .lineLimit(typeSize.isAccessibilitySize ? nil : 1)
        .frame(maxWidth: .infinity, minHeight: 23)
    }
}

/// How a recipe page opened over another goes back there when it is pulled down. Nil where something else sees to that.
public struct FoldBack {
    let action: () -> Void
    public init(action: @escaping () -> Void) { self.action = action }
}

extension EnvironmentValues {
    @Entry public var foldBack: FoldBack?
}

/// A finger pulling the page down from its top. The scroll view does the moving; this only watches how far it has come, and
/// a scroll that began further down never counts.
@MainActor @Observable final class PagePull {
    /// 0–1: at 1 letting go folds the page.
    private(set) var amount = 0.0
    private(set) var isFar = false
    @ObservationIgnored private var fromTop = false
    @ObservationIgnored private var held = false
    /// Let go far enough down: the words leave now, and not before, so that a page held halfway can still be read.
    private(set) var gone = false
    /// The scroll view gives way by about half of what the finger does.
    static let reach = 76.0

    func begin(at top: CGFloat) {
        held = true
        gone = false
        fromTop = top < 2
    }

    func moved(to top: CGFloat) {
        guard !gone else { return }
        let next = fromTop ? min(1, max(0, -top / Self.reach)) : 0
        if next != amount { amount = next }
        if isFar != (held && next >= 1) { isFar.toggle() }
    }

    /// Whether the page was let go far enough down. If it was, its words do not come back.
    func letGo() -> Bool {
        held = false
        gone = isFar
        return gone
    }
}

/// The words grow lighter under the finger and leave when it lets go; the glass stays, for the page underneath to take over.
private struct PulledAway: ViewModifier {
    let pull: PagePull
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func body(content: Content) -> some View {
        content.opacity(1 - pull.amount * 0.4).animation(reduceMotion ? nil : .easeOut(duration: 0.14)) { $0.opacity(pull.gone ? 0 : 1) }
    }
}

/// The page's status in words, as a link down to the line it is about.
private struct StatusLink<Label: View>: View {
    let color: Color
    let action: () -> Void
    @ViewBuilder let label: Label

    var body: some View {
        Button(action: action) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                label.font(InkFont.item(16))
                Image(systemName: "arrow.down").font(.system(size: 11, weight: .medium)).accessibilityHidden(true)
            }
            .foregroundStyle(color)
            // A finger's height to tap, without taking that much room beside the name.
            .contentShape(.rect.inset(by: -12))
        }
        .buttonStyle(.plain)
        .accessibilityHint(L10n.tr("查看材料"))
    }
}

// MARK: - Pieces

/// Chinese section title with a small English echo.
struct MenuSectionTitle: View {
    let title: String
    let english: String
    @Environment(\.inkTheme) private var theme

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title).font(InkFont.headline()).foregroundStyle(theme.ink)
            if L10n.showsEnglishEcho(english, title: title) {
                Text(english).font(InkFont.english(15)).foregroundStyle(theme.inkSoft).accessibilityHidden(true)
            }
        }
        .accessibilityAddTraits(.isHeader)
    }
}

/// Method · glass · ice · strength, laid out like the spec line on a menu. Chinese labels four short columns; other
/// languages write the values on one line, like the share card, and fall back to two rows of two where it does not fit.
struct SpecStrip: View {
    let recipe: Recipe
    let strength: Strength
    @Environment(\.inkTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize

    /// An alcohol-free drink says so rather than "about 0%".
    private var specs: [(label: String, value: String)] {
        [(L10n.tr("调法"), recipe.method.name), (L10n.tr("杯子"), recipe.glass.name), (L10n.tr("冰"), recipe.ice.name),
         (strength.isKnown ? L10n.tr("酒精度") : "", strength.confirmsAlcoholFree(recipe) ? L10n.tr("无酒精") : strength.label)]
    }

    var body: some View {
        let specs = specs
        Group {
            if !strength.isKnown {
                // The full warning needs more space than the usual percentage.
                let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 8))
                VStack(spacing: 10) {
                    layout { ForEach(specs.prefix(3), id: \.label) { spec($0) } }
                    Text(verbatim: strength.label).font(InkFont.item(15)).foregroundStyle(theme.accent)
                        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                }
            } else if typeSize.isAccessibilitySize {
                VStack(spacing: 14) { ForEach(specs, id: \.label) { spec($0) } }
            } else if L10n.isChinese {
                HStack(spacing: 0) {
                    ForEach(Array(specs.enumerated()), id: \.offset) { index, item in
                        if index > 0 { divider }
                        spec(item)
                    }
                }
            } else {
                let values = values(specs)
                ViewThatFits(in: .horizontal) {
                    line(values)
                    VStack(spacing: 6) { line(Array(values.prefix(2))); line(Array(values.suffix(2))) }
                    // Four columns cannot hold longer words; two rows of two keep every value whole.
                    Grid(horizontalSpacing: 14, verticalSpacing: 14) {
                        GridRow { spec(specs[0]); spec(specs[1]) }
                        GridRow { spec(specs[2]); spec(specs[3]) }
                    }
                }
            }
        }
        .padding(.vertical, 12)
        .overlay(alignment: .top) { HandRule(seed: 51, color: theme.inkFaint) }
        .overlay(alignment: .bottom) { HandRule(seed: 52, color: theme.inkFaint) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(specs.map { $0.label.isEmpty ? $0.value : "\($0.label) \($0.value)" }
            .joined(separator: L10n.listSeparator))
    }

    private func spec(_ item: (label: String, value: String)) -> some View {
        VStack(spacing: 4) {
            Text(item.label).font(InkFont.caption(12.5)).foregroundStyle(theme.inkSoft)
            Text(item.value).font(InkFont.item(16)).foregroundStyle(theme.ink).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
    }

    /// The values without their labels, so the strength is said in full: "About 19% alcohol".
    private func values(_ specs: [(label: String, value: String)]) -> [String] {
        specs.prefix(3).map(\.value) + [strength.confirmsAlcoholFree(recipe) ? specs[3].value : strength.spokenLabel]
    }

    /// "Stir · Rocks glass · Big cube · About 19% alcohol", on one line. VoiceOver reads the labelled specs instead.
    private func line(_ values: [String]) -> some View {
        let dot = Text(verbatim: "  ·  ").foregroundStyle(theme.inkFaint)
        return values.dropFirst().reduce(Text(verbatim: values[0])) { Text("\($0)\(dot)\(Text(verbatim: $1))") }
            .font(InkFont.item(16))
            .foregroundStyle(theme.ink)
            .lineLimit(1)
            .frame(maxWidth: .infinity)
            .accessibilityHidden(true)
    }

    private var divider: some View {
        InkLine(pen: Pen(width: 1, wobble: 0.4, taper: 4, overshoot: 0, pressure: 0.2), seed: 7, color: theme.inkFaint) { rect in
            var path = Path()
            path.move(to: CGPoint(x: rect.midX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
            return path
        }
        .frame(width: 2, height: 30)
    }
}

struct ServingsStepper: View {
    @Binding var servings: Int
    var minimum = 1
    var label: String? = nil
    @Environment(\.inkTheme) private var theme

    var body: some View {
        HStack(spacing: 4) {
            button("minus", enabled: servings > minimum) { servings -= 1 }
            Text(L10n.count("{0} 杯", servings))
                .font(InkFont.item(16)).lineLimit(1).minimumScaleFactor(0.7)
                .foregroundStyle(theme.ink)
                .monospacedDigit()
                .frame(minWidth: 44)
                .contentTransition(.numericText())
                .animation(.snappy, value: servings)
            button("plus", enabled: servings < 12) { servings += 1 }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label ?? L10n.tr("份数"))
        .accessibilityValue(L10n.count("{0} 杯", servings))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: if servings < 12 { servings += 1 }
            case .decrement: if servings > minimum { servings -= 1 }
            @unknown default: break
            }
        }
    }

    private func button(_ symbol: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(theme.ink.opacity(enabled ? 1 : 0.3))
                .frame(width: 28, height: 28)
                .background(HandRing(color: theme.ink.opacity(enabled ? 0.55 : 0.2)))
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }
}

/// One line of the recipe: tapping it opens the ingredient's page. What is at home asks for nothing; what is missing
/// steps back, and can be put on the shelf from here.
struct IngredientLine: View {
    let line: LineMatch
    let catalog: Catalog
    let servings: Int
    var localizeRecipeNote = true
    /// Its stroke, for what goes into the glass; what may be left out has none.
    var paint: PaintMeasure?
    let showAvailability: Bool
    /// Bumped when the page's status points at this line: it pulses once.
    var pointedOut = 0
    let open: (Ingredient) -> Void
    var shelve: ((Ingredient) -> Int)?
    /// How many more drinks it made, for a moment after it went on the shelf.
    @State private var gained: Int?
    @Environment(\.inkTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var ingredient: Ingredient? { catalog[line.item.ingredient] }
    private var name: String { ingredient?.name ?? line.item.ingredient.rawValue }
    private var amount: String { Serving.text(for: line.item.amount, servings: servings) }
    private var isMissing: Bool { showAvailability && (line.status == .missing || line.status == .optionalMissing) }

    @ViewBuilder private var offer: some View {
        if let gained {
            Text(gained > 0 ? L10n.count("多调 {0} 杯", gained) : L10n.tr("放进酒架了")).font(InkFont.body(14)).foregroundStyle(theme.inkSoft)
                .transition(.opacity).accessibilityHidden(true)
        } else if line.status == .missing || line.status == .optionalMissing, let ingredient, let shelve, !Pantry.staples.contains(ingredient.id) {
            Button {
                let more = shelve(ingredient)
                InkFeedback.added()
                AccessibilityNotification.Announcement(more > 0 ? L10n.count("多调 {0} 杯", more) : L10n.tr("放进酒架了")).post()
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.3)) { gained = more }
            } label: {
                Text(ingredient.kind.isBottle ? L10n.tr("放进酒架") : L10n.tr("我有")).font(InkFont.body(15)).foregroundStyle(theme.inkSoft)
                    .frame(minHeight: 44).contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L10n.tr("放进酒架") + L10n.listSeparator + name)
            .accessibilityIdentifier("recipe.pan." + ingredient.id.rawValue)
        }
    }

    private var ingredientTitle: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(name).font(InkFont.item(17)).foregroundStyle(isMissing ? theme.inkSoft : theme.ink)
            if line.item.optional {
                Text(L10n.tr("可省略")).font(InkFont.caption(12)).foregroundStyle(theme.inkSoft)
            }
        }
        .phaseAnimator([1, 1.08, 1], trigger: pointedOut) { title, scale in title.scaleEffect(scale, anchor: .leading) }
    }

    private var quantity: some View {
        Text(amounts: amount, size: 16).font(InkFont.body(16)).foregroundStyle(theme.inkSoft).monospacedDigit()
    }

    /// The whole row is the way to the ingredient's page; the offer beside its name is a button of its own on top.
    private func opens(_ words: some View) -> some View {
        Button { if let ingredient { open(ingredient) } } label: { words.contentShape(.rect) }
            .buttonStyle(.plain)
            .disabled(ingredient == nil)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    opens(ingredientTitle.fixedSize().frame(minHeight: 44)).modifier(spokenLine)
                    offer.fixedSize()
                    opens(HStack { Spacer(minLength: 8); quantity.fixedSize() }.frame(minHeight: 44)).accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 0) {
                    opens(ingredientTitle.frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)).modifier(spokenLine)
                    HStack(alignment: .firstTextBaseline, spacing: 12) { quantity.accessibilityHidden(true); Spacer(minLength: 8); offer }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            // The stroke lies under the words like a swatch under its name.
            .padding(.bottom, paint == nil ? 0 : 9)
            .overlay(alignment: .bottomLeading) { paint }
            .padding(.bottom, paint == nil ? 2 : 5)
            if let note = line.detailNote(catalog: catalog, localizeRecipeNote: localizeRecipeNote) {
                Text(amounts: note, size: 13)
                    .font(InkFont.caption(13))
                    .foregroundStyle(theme.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, paint == nil ? -6 : -1)
                    .padding(.bottom, 7)
            }
        }
        .task(id: gained) {
            guard gained != nil else { return }
            try? await Task.sleep(for: .seconds(3))
            withAnimation(.easeOut(duration: 0.4)) { gained = nil }
        }
    }

    private var spokenLine: SpokenLine { SpokenLine(words: spoken, id: "recipe.ingredient.\(line.item.ingredient.rawValue)") }

    private struct SpokenLine: ViewModifier {
        let words: String
        let id: String
        func body(content: Content) -> some View {
            content.accessibilityElement(children: .ignore).accessibilityLabel(words).accessibilityIdentifier(id)
                .accessibilityHint(L10n.tr("查看材料")).accessibilityAddTraits(.isButton)
        }
    }

    /// The name, the amount, and what the marks say. A category to confirm is said by the note under the line.
    private var spoken: String {
        var parts = [name, Serving.text(for: line.item.amount, servings: servings, spoken: true)]
        if line.item.optional { parts.append(L10n.tr("可省略")) }
        if showAvailability && line.status == .missing { parts.append(L10n.tr("家里没有")) }
        return parts.joined(separator: L10n.listSeparator)
    }
}

/// The drink's back-story, set like a quotation in the margin.
struct StoryNote: View {
    let text: String
    @Environment(\.inkTheme) private var theme

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Text("“").font(.custom(InkFont.serif, size: 44)).foregroundStyle(theme.inkFaint).offset(y: -8)
            Text(text)
                .font(InkFont.body(15))
                .foregroundStyle(theme.inkSoft)
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Keep the plate while resizing, scaling the recipe, or returning from a sheet.
/// A switched recipe creates a new view and cancels the old image request.
struct PersonalPlate: View {
    let recipe: Recipe
    let height: CGFloat
    let render: FolioImageRenderer
    @State private var image: Image?
    @State private var finished = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if let image {
                // The bar's full-height frame includes space for a bottle over the glass.
                image.resizable().scaledToFit()
                    .scaleEffect(recipe.look.foamRise > 0 ? 1.06 : 1.3)
                    .offset(y: -height * (recipe.look.foamRise > 0 ? 0.035 : 0.135))
            } else if finished {
                FolioDrink(recipe: recipe)
            } else {
                PortraitLight(hex: PortraitLight.signature(of: recipe.look.colors))
                    .aspectRatio(1, contentMode: .fit)
            }
        }
        .accessibilityHidden(true)
        .task {
            guard !finished else { return }
            let picture = await render(recipe)
            guard !Task.isCancelled else { return }
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.28)) {
                image = picture
                finished = true
            }
        }
    }
}

private extension View {
    /// Holds a short left page still while the right one scrolls past it.
    func staysOnPage(_ stays: Bool) -> some View {
        visualEffect { content, page in
            content.offset(y: stays ? max(0, -page.frame(in: .scrollView).minY) : 0)
        }
    }
}
