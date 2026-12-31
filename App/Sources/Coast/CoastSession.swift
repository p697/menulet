import Catalog
import Engine
import Foundation
import Ink
import Observation

/// Keep a glass for each mode so looking at a recipe never spills the player's work.
/// Save discrete actions only. No per-frame writes, network traffic or ever-growing history.
@MainActor @Observable final class CoastSession {
    enum Sheet: String, Identifiable { case lessons, guests, glass, formula, palette, save, share, passport, reply, creations; var id: String { rawValue } }
    enum Shelf: String, CaseIterable {
        case tray, spirits, juice, mixers, flavor, garnish, cabinet
        var label: String {
            switch self {
            case .tray: CoastOrder.tr("常用")
            case .spirits: CoastOrder.tr("基酒")
            case .juice: L10n.tr("果汁")
            case .mixers: CoastOrder.tr("饮品")
            case .flavor: CoastOrder.tr("调味")
            case .garnish: CoastOrder.tr("装饰")
            case .cabinet: L10n.tr("酒架")
            }
        }
    }

    let writing: Bool
    let catalog: Catalog
    let palette: CoastPalette
    let reach = CoastReach()
    private var exercise: CoastPractice?
    let book: CoastPassport
    private(set) var nextPractice: Recipe?
    private(set) var pendingTrial: Recipe?
    private(set) var discovery: CoastDiscovery?
    private(set) var newMark = false
    nonisolated static let saveKey = "coast.journal.v1"
    private let defaults: UserDefaults
    private var state: Journal
    private var undoStacks: [Place: [Draft]] = [:]
    private var history: [Draft] {
        get { undoStacks[state.place, default: []] }
        set { undoStacks[state.place] = newValue }
    }
    private(set) var movie: CoastMotion?
    private(set) var shakerAtRest = false
    @ObservationIgnored private var lastSwing: TimeInterval = 0
    @ObservationIgnored private var lastKnock: TimeInterval = 0
    private(set) var served = false
    /// At most one guest notices a finished freestyle drink. A suggestion
    /// stays ephemeral until the maker explicitly offers a taste.
    private var visit: CoastLetterMatch.Visit?
    var admirer: CoastLetter? {
        guard case .taste(let letter) = visit else { return nil }
        return letter
    }
    var variation: CoastLetter? {
        guard case .variation(let letter) = visit else { return nil }
        return letter
    }
    private(set) var finishedSet = false
    private(set) var award: CoastCollection.Stamp = []
    private(set) var notice: String?
    /// The freestyle drink that was finished when its maker went over to a guest's table. Leaving the table leads back to it.
    private var finished: (draft: Draft, completed: (before: Draft, added: [String])?, visit: CoastLetterMatch.Visit?)?
    /// The glass as it stood before serving finished it like the original, and what went in.
    private(set) var completed: (before: Draft, added: [String])?
    var sheet: Sheet?
    /// The sheet may be rebuilt during a purchase or a fold. Its live text
    /// stays with this session. Commit to the journal only on an explicit save.
    private(set) var enteredTitle = ""

    func editTitle(_ value: String) {
        guard sheet == .save, linkedRecipe == nil else { return }
        enteredTitle = String(value.prefix(60))
    }
    var shelf = Shelf.tray
    var page = 0
    var isNight: Bool
    var reduced = false
    var sound: Bool {
        didSet {
            defaults.set(sound, forKey: MixingSoundPlayer.preferenceKey)
            if !sound { audio.stop() }
        }
    }

    @ObservationIgnored private var sequence: [CoastMotion] = []
    private var serveNext = false
    @ObservationIgnored private var runner: Task<Void, Never>?
    @ObservationIgnored private var feedback: Task<Void, Never>?
    @ObservationIgnored private var timer: Task<Void, Never>?
    @ObservationIgnored private let audio = CoastSounds()
    @ObservationIgnored private var shouldPersist = true

    init(catalog: Catalog, owned: Set<IngredientID>, recipe: Recipe? = nil,
         book: CoastPassport? = nil, writing: Bool = false, defaults: UserDefaults = L10n.defaults) {
        self.writing = writing
        self.book = book ?? CoastPassport(defaults: defaults)
        self.catalog = catalog
        self.palette = CoastPalette(catalog: catalog, owned: owned)
        self.defaults = defaults
        self.wash = defaults.integer(forKey: "coast.paper.wash")
        var journal = writing ? Journal(place: .own, own: Draft()) : Journal.read(from: defaults)
        journal.validate(in: catalog)
        if !CoastLetter.all.contains(where: { $0.id == journal.letterID }) {
            if let first = CoastLetter.all.first {
                journal.letterID = first.id
                journal.letter = Draft(cup: CoastCup(glass: first.glass))
            } else if journal.place == .letter { journal.place = .own }
        }
        if !CoastOrder.all.contains(where: { $0.id == journal.orderID }) || !journal.guest.cup.isValid(in: catalog) {
            if let order = journal.collection.firstUnserved ?? CoastOrder.all.first {
                journal.orderID = order.id
                journal.guest = Draft(cup: CoastCup(order: order))
            } else if journal.place == .guest { journal.place = .own }
        }
        let source = recipe ?? journal.trial.template.flatMap(catalog.recipe)
        let practice = source.flatMap { CoastPractice($0, catalog: catalog) }
        if let recipe, !journal.open(recipe, exercise: practice) {
            pendingTrial = recipe
            self.exercise = journal.trial.template.flatMap(catalog.recipe).flatMap { CoastPractice($0, catalog: catalog) }
        } else { self.exercise = practice }
        self.state = journal
        self.isNight = journal.place == .letter || journal.place == .guest && (CoastOrder.all.firstIndex { $0.id == journal.orderID } ?? 0) >= CoastOrder.guests.count
        self.sound = defaults.object(forKey: MixingSoundPlayer.preferenceKey) as? Bool ?? true
        if !writing, let kept = self.book.freestyle, kept.draft == journal.own { undoStacks[.own] = kept.history.filter { $0.cup.isValid(in: catalog) } }
        if recipe != nil && pendingTrial == nil { introducePractice() }
        refreshDiscovery()
        showNextItem()
        // A recipe preview occupies the sandbox temporarily until the first intentional edit.
        if recipe != nil { shouldPersist = false }
    }

    var visiting: Bool { state.place == .guest }
    var isTrial: Bool { state.place == .trial }
    var practice: CoastPractice? { isTrial && draft.improvised != true ? exercise : nil }
    var canRemix: Bool { isTrial && exercise != nil }
    var needsCrownSpace: Bool {
        if isTrial && exercise?.target.crown != nil { return true }
        if movie?.phase == .shaking { return cup.crown != nil }
        return (movie?.after ?? cup).crown != nil
    }
    /// The book already has this recipe. Do not make a second, identical personal copy.
    var linkedRecipe: String? {
        if let saved = draft.savedID { return saved }
        guard isTrial, let exercise, exercise.target.sameRecipe(as: cup),
              let id = draft.template, catalog.recipe(id) != nil else { return nil }
        return id
    }
    var completedPractice: Bool {
        practice?.target.sameRecipe(as: cup) == true && ready && draft.template.flatMap(Catalog.shared.recipe) != nil
    }
    var goalSteps: [CoastOrder.Step] { order?.steps ?? practice?.steps ?? [] }
    var targetGlass: Glassware? { draft.blind ? nil : (order?.glass ?? practice?.target.glass) }
    var targetIce: Ice? { draft.blind ? nil : (order?.ice ?? practice?.target.ice) }

    /// Keep an iced starter intact after detouring through an uniced glass.
    /// A trial starts empty, so its ice always remains the player's own step.
    func iceWhenTransferring(to glass: Glassware) -> Ice {
        guard CoastCup.acceptsIce(glass) else { return .none }
        if glass != cup.glass, let order, order.start != nil, order.glass == glass,
           cup.volume <= CoastCup.capacity(glass, order.ice) { return order.ice }
        return cup.ice
    }

    var goalIce: Ice {
        if case .ice(let ice) = discovery?.finishing { return ice }
        let expected = order?.ice ?? practice?.target.ice
        if let expected, expected != .none || service?.correction == .ice { return expected }
        return cup.glass == .rocks ? .bigCube : .cubes
    }
    var traySize = 5
    var usesPaper: Bool { isFree || isTrial }
    var wash: Int {
        didSet { defaults.set(wash, forKey: "coast.paper.wash") }
    }
    var isFree: Bool { state.place == .own }
    var postcard: CoastLetter? {
        if let letter { return ready ? letter : nil }
        guard let admirer, state.reply(to: admirer) != nil else { return nil }
        return admirer
    }
    var guestIndex: Int? { order?.guest ?? postcard?.guest }
    var letter: CoastLetter? {
        state.place == .letter ? CoastLetter.all.first { $0.id == state.letterID } : nil
    }
    var matched: CoastLetterMatch? { letter.map { CoastLetterMatch($0, cup: cup, catalog: catalog) } }
    var letterShortfall: String? {
        guard letter != nil, cup.volume < CoastLetterMatch.minimum else { return nil }
        return Serving.inline(CoastOrder.tr("至少倒入 45 ml")) + "  ·  +" + CoastVolume.label(CoastLetterMatch.minimum - cup.volume)
    }
    var fulfilled: Set<String> { state.fulfilled }
    func reply(to letter: CoastLetter) -> CoastCup? { state.reply(to: letter) }
    func inProgress(_ letter: CoastLetter) -> Bool { state.inProgress(letter) }
    func inProgress(_ order: CoastOrder, blind: Bool) -> Bool { state.inProgress(order, blind: blind) }
    var collection: CoastCollection { state.collection }
    var order: CoastOrder? { visiting ? CoastOrder.all.first { $0.id == state.orderID } : nil }
    var draft: Draft {
        get {
            switch state.place {
            case .guest: state.guest
            case .own: state.own
            case .trial: state.trial
            case .letter: state.letter
            }
        }
        set {
            switch state.place {
            case .guest: state.guest = newValue
            case .own: state.own = newValue
            case .trial: state.trial = newValue
            case .letter: state.letter = newValue
            }
        }
    }
    var cup: CoastCup { draft.cup }
    var service: CoastService? {
        if let order { return CoastService(order: order, cup: cup) }
        return practice.map { CoastService(practice: $0, cup: cup) }
    }
    var canUndo: Bool { !serveNext && !history.isEmpty }
    var prefersShaker: Bool {
        if letter?.needs.contains(.stir) == true { return false }
        return hint?.key == "shake" || discovery?.finishing == .mix(.shake) || letter?.needs.contains(.shake) == true ||
            (cup.glass == .coupe && (service == nil || draft.blind) && !cup.hasBubbles(in: catalog))
    }
    var hint: CoastOrder.Step? {
        guard !draft.blind, let service, service.correction == nil else { return nil }
        return service.next
    }

    var recovery: (move: CoastCup.Move, name: String)? {
        guard !draft.blind, let move = service?.setAside else { return nil }
        switch move {
        case .measure(let id, _): return (move, catalog[id]?.name ?? id.rawValue)
        case .ice: return (move, cup.ice.name)
        case .remove(let garnish): return (move, garnish.name)
        case .leaves: return (move, CoastPalette.Item.leaves.label(catalog))
        case .sugar: return CoastPalette.Item.solid(cup.sugar?.key).map { (move, $0.label(catalog)) }
        default: return nil
        }
    }
    var inHand: Bool {
        movie?.phase == .holding || movie?.phase == .circling || movie?.phase == .pressing || movie?.phase == .shaking ||
            (reach.item != nil && !reach.returning)
    }
    var prefersMuddler: Bool {
        cup.canMuddle && (hint?.key == "muddle" ||
            (service == nil && (cup.mint?.pressed == false || cup.sugar?.pressed == false)))
    }
    var ready: Bool { service?.ready ?? matched?.ready ?? (cup.volume > 0) }
    var title: String {
        if isTrial, draft.savedID == nil, let template = draft.template, let original = catalog.recipe(template),
           !original.isPersonal {
            if original.isNonAlcoholic && cup.measures.contains(where: { catalog.alcoholFraction(of: $0.id) != 0 }) {
                return CoastOrder.tr("我的特调")
            }
            return original.name
        }
        if !draft.name.isEmpty { return draft.name }
        if let discovery, discovery.sameRatio { return discovery.recipe.name }
        if let order, ready { return CoastOrder.tr(order.name) }
        if served, let postcard { return CoastOrder.tr(postcard.title) }
        return CoastOrder.tr("我的特调")
    }

    private func introducePractice() {
        if exercise?.hasSidecar == true { notify(CoastOrder.tr("试调只做主杯，配饮另盛。"), seconds: 3.2) }
        else if exercise?.hasRinse == true { notify(CoastOrder.tr("这份配方省去了涮杯。"), seconds: 3.2) }
        else if exercise?.half == true { notify(CoastOrder.tr("半份试调"), seconds: 2) }
        else if exercise?.simplified != false {
            notify(CoastOrder.tr(exercise == nil ? "这只杯子装不下了" : "这份配方只带入可量取的原料。"), seconds: 2.35)
        }
    }

    func practice(_ recipe: Recipe) {
        openPractice(recipe, fromEmpty: false)
    }

    func startLesson(_ recipe: Recipe) {
        openPractice(recipe, fromEmpty: true)
    }

    var recoverableTrials: [Draft] {
        state.unfinishedTrials.filter { trial in
            trial.protectsVariation && trial.template.flatMap(catalog.recipe) == nil &&
            (!isTrial || draft.template != trial.template)
        }
    }

    func recoverTrial(_ id: String) {
        guard !writing, !served, !serveNext, catalog.recipe(id) == nil else { return }
        settle()
        guard state.recoverTrial(id) else { return }
        exercise = nil
        pendingTrial = nil
        history.removeAll(keepingCapacity: true)
        resetStage()
        persist()
    }

    private func openPractice(_ recipe: Recipe, fromEmpty: Bool) {
        guard let goal = CoastPractice(recipe, catalog: catalog) else { return }
        settle()
        let opened = state.open(recipe, exercise: goal)
        pendingTrial = opened ? nil : recipe
        exercise = opened ? goal : state.trial.template.flatMap(catalog.recipe).flatMap { CoastPractice($0, catalog: catalog) }
        history.removeAll(keepingCapacity: true)
        if opened && fromEmpty && !draft.protectsVariation && (cup != goal.empty || practice == nil) {
            remember()
            draft = Draft(cup: goal.empty, name: recipe.name, template: recipe.id,
                          trialSource: recipe.isPersonal ? goal.target : nil)
        }
        resetStage()
        if opened { introducePractice() }
        showNextItem()
        persist()
    }

    // A lesson switch changes the guide, never the contents or the active undo stack.
    func setGuidance(_ enabled: Bool) {
        guard isTrial, exercise != nil, !served, !serveNext else { return }
        settle()
        draft.improvised = !enabled
        if !draft.protectsVariation { draft.delivered = nil }
        history = history.map { previous in
            var copy = previous
            copy.improvised = !enabled
            return copy
        }
        resetStage()
        showNextItem()
        persist()
    }

    /// A single, reversible shortcut into the filled, editable companion to a recipe.
    func togglePractice() {
        guard !served, !serveNext, isTrial, let exercise else { return }
        settle()
        remember()
        let fill = practice != nil
        draft.cup = fill ? exercise.target : exercise.empty
        if draft.trialSource != nil { draft.trialSource = exercise.target }
        draft.improvised = fill
        draft.pendingTitle = nil
        draft.delivered = nil
        draft.savedID = nil
        draft.byHand = false
        resetStage()
        if fill {
            animate(.init(before: cup, after: cup, move: .empty, start: Self.now, phase: .bloom, reduced: reduced))
        }
        persist()
        InkFeedback.added()
    }

    func choose(_ order: CoastOrder, blind: Bool = false, restart: Bool = true) {
        settle()
        if state.seat(order, blind: blind, restart: restart) { history.removeAll(keepingCapacity: true) }
        isNight = (CoastOrder.all.firstIndex(of: order) ?? 0) >= CoastOrder.guests.count
        resetStage()
        showNextItem()
        persist()
    }

    func changeMode() {
        if visiting { freestyle(); return }
        // Browsing freestyle never doubles as an explicit replay request.
        settle()
        state.place = .guest
        isNight = (CoastOrder.all.firstIndex { $0.id == state.orderID } ?? 0) >= CoastOrder.guests.count
        resetStage()
        showNextItem()
        persist()
    }

    func freestyle() {
        settle()
        finished = nil
        state.place = .own
        isNight = false
        resetStage()
        persist()
    }

    func read(_ letter: CoastLetter, restart: Bool = false) {
        settle()
        if state.open(letter, restart: restart) { history.removeAll(keepingCapacity: true) }
        isNight = true
        resetStage()
        persist()
    }

    /// Only the glass crosses tables. The private title, journal link,
    /// and complete undo stack stay with the maker's original.
    func makeVariation() {
        guard served, isFree, sheet == nil, let invitation = variation, !fulfilled.contains(invitation.id) else { return }
        // Back from the table and over to it again: that glass stands as it was left.
        let returns = finished?.draft == state.own
        guard returns || !inProgress(invitation) else { return }
        settle()
        finished = (state.own, completed, visit)
        let original = cup, resumes = returns && inProgress(invitation)
        if state.open(invitation, restart: !resumes) { history.removeAll(keepingCapacity: true) }
        if !resumes { draft = Draft(cup: original) }
        isNight = true
        resetStage()
        notify(CoastOrder.tr("原杯留在随心调"), seconds: 2.1)
        persist()
    }

    /// Back from the tables to the drink that stood finished, still waiting for its maker to keep it or not.
    func returnToFinished() -> Bool {
        guard let finished, state.place != .own, state.own == finished.draft else { return false }
        settle()
        state.place = .own
        isNight = false
        resetStage()
        served = true
        completed = finished.completed
        visit = finished.visit
        // A letter answered in the meantime has nothing left to ask.
        if let variation, fulfilled.contains(variation.id) {
            visit = CoastLetterMatch.visit(for: cup, catalog: catalog, answered: fulfilled, busy: state.inProgress)
        }
        persist()
        return true
    }

    func nextLetter() {
        let letters = CoastLetter.all
        guard let letter, let index = letters.firstIndex(of: letter) else { return }
        let next = letters.dropFirst(index + 1).first { !fulfilled.contains($0.id) }
            ?? letters.first { !fulfilled.contains($0.id) } ?? letters[(index + 1) % letters.count]
        read(next)
    }

    func reveal() {
        guard draft.blind else { return }
        draft.blind = false
        for i in history.indices { history[i].blind = false }
        selectShelf(.tray)
        persist()
    }

    /// The gauge and the shelf must agree about which bottles are in
    /// reach. Look at one visible slice, never scan the whole cabinet.
    func shelfPage(slots: Int) -> (pages: Int, page: Int, visible: ArraySlice<CoastPalette.Item>) {
        let selection: [CoastPalette.Item]
        if shelf != .tray {
            selection = palette.shelves[shelf, default: []]
        } else if isFree && draft.template == nil {
            selection = palette.pans
        } else {
            selection = palette.tray(for: order, practice: isTrial ? exercise : nil, letter: letter, draft: draft)
        }
        let pages = max(1, (selection.count + slots - 1) / slots)
        let index = min(page, pages - 1)
        // Overlap the preceding shelf on the final turn so the last
        // bottle never stands alone at the edge of an empty counter.
        let first = min(slots * index, max(0, selection.count - slots))
        return (pages, index, selection.dropFirst(first).prefix(slots))
    }

    func changeShelfPage(_ delta: Int, count: Int) {
        guard count > 0 else { return }
        page = (page + delta + count) % count
    }

    func selectShelf(_ value: Shelf) {
        page = 0
        shelf = value
    }

    func requested(_ id: IngredientID) -> Double? {
        guard !draft.blind else { return nil }
        if let order, order.start?.key == id.rawValue { return order.start?.ml }
        return goalSteps.first { $0.key == id.rawValue }?.ml
    }

    var fullMessage: String {
        cup.hasIce ? CoastCup.Issue.full.message : CoastOrder.tr("这只杯子装不下了")
    }

    /// A welcome pour can exactly fill the glass. The prompt stays on
    /// serving until someone actually tries to add more. Use the same
    /// intent for the text and the tap so a swap never hands over a drink.
    var offerLargerGlass: Bool {
        guard !served, cup.remaining < 0.001, cup.capacity < CoastCup.capacity(.collins, .none) else { return false }
        if notice == fullMessage { return true }
        return service == nil ? (letter == nil || !ready) : hint?.ml != nil
    }

    var offersService: Bool {
        !served && (service != nil || letter != nil) && ready && !offerLargerGlass
    }

    func portion(for id: IngredientID) -> Double {
        if let target = requested(id) {
            let needed = target - cup.amount(id)
            if needed > 0 { return min(needed, cup.remaining) }
        }
        return min(catalog[id].map(CoastCup.portion) ?? 30, cup.remaining)
    }

    func receive(_ move: CoastCup.Move) {
        if served && sheet == .formula { resume() }
        guard !served, !inHand, !serveNext else { return }
        var next = cup
        do {
            if move == .empty, let order {
                next = CoastCup(order: order)
            } else {
                try next.apply(move, in: catalog)
            }
            if case .glass(let glass) = move {
                let transferred = iceWhenTransferring(to: glass)
                if next.ice != transferred { try next.apply(.ice(transferred), in: catalog) }
            }
        } catch { notify(error == .full ? fullMessage : error.message); return }
        if next == cup {
            guard case .mix = move else { return }
        }
        let motion = CoastMotion(before: cup, after: next, move: move, start: Self.now, reduced: reduced)
        commit(motion)
    }

    var removesIce: Bool {
        let needs = hint?.key == "ice" || service?.correction == .ice
        return cup.hasIce && (!needs || goalIce == .none)
    }

    func tap(_ item: CoastPalette.Item) {
        guard !serveNext else { return }
        switch item {
        case .ice:
            receive(.ice(removesIce ? .none : goalIce))
        case .leaves:
            receive(.leaves(cup.mint == nil ? (practice?.target.mint?.leaves ?? 6) : 0))
        case .sugarCube, .sugarSpoon:
            let target = practice?.target.sugar
            let dose = item.id == target?.key ? target?.amount : Amount(1, item == .sugarCube ? .cube : .tsp)
            receive(.sugar(cup.sugar?.key == item.id ? nil : dose))
        case .drink(let id):
            let dose = portion(for: id)
            guard dose > 0 else { notify(fullMessage); return }
            receive(.pour(id, dose))
        case .garnish(let garnish):
            receive(cup.garnishes.contains(garnish) ? .remove(garnish) : .garnish(garnish))
        }
    }

    /// Commit only a release near the painted rim. A missed drag returns the
    /// ingredient to the shelf without a transaction or an entry in Undo.
    func pickUp(_ item: CoastPalette.Item, at point: CGPoint) {
        guard !served, !serveNext, !inHand, sheet == nil else { return }
        settle()
        reach.begin(item, at: point, cup: cup, catalog: catalog)
    }

    func drop(_ item: CoastPalette.Item, at point: CGPoint) {
        guard reach.item == item, !reach.returning else { return }
        reach.move(item, to: point)
        guard let landing = reach.landing else { reach.sendBack(reduced: reduced); return }
        reach.cancel()
        if item == .ice && removesIce { return }
        if case let .garnish(fruit) = item, fruit.canPlaceByHand {
            place(fruit, side: landing.side, origin: landing.origin)
        } else {
            tap(item)
        }
    }

    func place(_ garnish: Garnish, side: Int, origin: CGPoint? = nil) {
        guard !served, !inHand, !serveNext, garnish.canPlaceByHand else { return }
        let resolved = AtelierFrame.placementSide(for: garnish, preferred: side,
                                                  garnishes: cup.garnishes, sides: cup.garnishSides)
        var next = cup
        do { try next.place(garnish, side: resolved, in: catalog) }
        catch { notify(error.message); return }
        guard next != cup else { return }
        let release = origin ?? CGPoint(x: 0.69 * CGFloat(resolved), y: -0.48)
        let motion = CoastMotion(before: cup, after: next, move: .garnish(garnish),
                                 start: Self.now, reduced: reduced, garnishOrigin: release)
        commit(motion, byHand: true)
    }

    private func commit(_ motion: CoastMotion, byHand: Bool = false) {
        var motion = motion
        // Accept quick consecutive taps immediately. Animation lags at most two moves;
        // on faster input finish the pending pictures without dropping their actions.
        if sequence.count >= 2 { settle() }
        notice = nil
        remember()
        if let practice { motion.after = practice.finish(motion.after) }
        draft.cup = motion.after
        if motion.move == .empty {
            draft.byHand = false
            draft.pendingTitle = nil
            if !isTrial { draft.name = "" }
        }
        else { draft.byHand = draft.byHand || byHand }
        let variation = isTrial && (draft.improvised == true || draft.protectsVariation)
            && cup.ingredientCount > 0 && exercise?.target.sameRecipe(as: cup) != true
        draft.delivered = variation ? false : nil
        draft.savedID = nil
        refreshDiscovery()
        showNextItem()
        persist()
        if movie != nil { sequence.append(motion) }
        else { animate(motion) }
        InkFeedback.added()
    }

    private func refreshDiscovery() {
        discovery = isFree ? CoastDiscovery.recognize(cup) : nil
    }

    func accept(_ addition: CoastDiscovery.Addition) {
        guard isFree, !served, !inHand, discovery?.addition == addition else { return }
        receive(.pour(addition.id, addition.ml))
    }

    func acceptFinishing(_ move: CoastCup.Move) {
        guard isFree, !served, !inHand, discovery?.finishing == move else { return }
        receive(move)
    }

    private func showNextItem() {
        guard let hint, CoastPalette.Item.solid(hint.key) != nil || hint.ml != nil || Garnish(rawValue: hint.key) != nil else { return }
        let items = palette.tray(for: order, practice: isTrial ? exercise : nil, letter: letter, draft: draft)
        guard let i = items.firstIndex(where: { $0.id == hint.key }) else { return }
        shelf = .tray
        page = i / max(1, traySize)
    }

    private func remember() {
        history.append(draft)
        if history.count > 30 { history.removeFirst() }
    }

    func undo() {
        guard !serveNext, let previous = history.popLast() else { return }
        settle()
        draft = previous
        resetStage()
        showNextItem()
        persist()
        InkFeedback.removed()
    }

    /// A press can become a short tap, a continuous pour or a horizontal shelf swipe.
    func hold(_ id: IngredientID) -> UUID? {
        guard !served, !inHand, !serveNext else { return nil }
        let aim = portion(for: id)
        guard aim > 0 else { notify(fullMessage); return nil }
        var target = cup
        do { try target.apply(.pour(id, aim), in: catalog) }
        catch { notify(error.message); return nil }
        settle()
        let motion = CoastMotion(before: cup, after: target, move: .pour(id, aim),
                                 start: Self.now, phase: .holding, reduced: reduced)
        movie = motion
        notice = nil
        if sound { audio.play(motion) }
        // A haptic in the centre of the measuring window. Don't observe every frame.
        let targetTime = motion.pourTime(to: aim)
        feedback = Task { [weak self] in
            try? await Task.sleep(for: .seconds(targetTime))
            guard !Task.isCancelled, self?.movie?.id == motion.id else { return }
            InkFeedback.added()
        }
        // A guided dropper stops at the marked number of dashes. In
        // freestyle the player can choose between one and six.
        let stopAt = motion.usesPipette && requested(id) != nil ? aim : cup.remaining
        let stopTime = motion.pourTime(to: stopAt)
        runner = Task { [weak self] in
            try? await Task.sleep(for: .seconds(stopTime))
            guard !Task.isCancelled, self?.movie?.id == motion.id else { return }
            self?.release(motion.id)
        }
        return motion.id
    }

    func aim(_ x: Double, owner: UUID) {
        guard movie?.id == owner, movie?.phase == .holding else { return }
        movie?.x = min(1, max(-1, x))
    }

    func release(_ owner: UUID, at time: TimeInterval? = nil) {
        guard var current = movie, current.id == owner, current.phase == .holding, case let .pour(id, goal) = current.move else { return }
        let elapsed = max(0, (time ?? Self.now) - current.start)
        let raw = current.amount(at: elapsed)
        // If the finger lifts while the stroke is still approaching, finish the tap.
        // Once any liquid reaches the paper glass, preserve even a first trickle.
        // A cancelled gesture never reaches this path.
        let measured = usesPaper && !current.usesPipette
        if measured ? raw == 0 : (elapsed < CoastFlow.approach + 0.075 || raw < 0.5) {
            current.phase = .automatic
            finishGesture(current, byHand: false)
            return
        }
        let qty: Double
        if current.usesPipette { qty = requested(id) == nil ? raw : min(raw, goal) }
        else { qty = CoastFlow.release(raw, aim: goal, room: current.before.remaining) }
        var result = current.before
        do { try result.apply(.pour(id, qty), in: catalog) }
        catch { cancelGesture(); notify(error.message); return }
        current.after = result
        current.move = .pour(id, qty)
        current.phase = .released(at: elapsed)
        let accurate = abs(raw - goal) <= max(0.42, 0.12 * goal)
        finishGesture(current, byHand: accurate)
        if accurate { notify(CoastOrder.tr("恰到好处"), seconds: 0.95) }
    }

    func pressMint(depth: Double) {
        guard !served, !serveNext, prefersMuddler, !reduced, !inHand || movie?.phase == .pressing else { return }
        if movie?.phase != .pressing {
            settle()
            var after = cup
            guard (try? after.apply(.muddle, in: catalog)) != nil else { return }
            movie = CoastMotion(before: cup, after: after, move: .muddle, start: Self.now, phase: .pressing)
        }
        movie?.depth = min(1, max(0, depth))
        if depth >= 0.8 && movie?.pressed == false {
            movie?.pressed = true
            if sound { audio.press() }
            InkFeedback.added()
        }
    }

    func liftMuddler() {
        guard var current = movie, current.phase == .pressing else { return }
        current.phase = .lifting(at: Self.now - current.start)
        if current.pressed { finishGesture(current, byHand: true) }
        else {
            current.after = current.before
            animate(current)
        }
    }

    /// Displacement is expressed in hand strokes. At most one wake-up task
    /// is pending for a continuous gesture, regardless of touch sampling rate.
    func shake(x: Double, y: Double) {
        guard !served, !reduced, !serveNext, x.isFinite, y.isFinite,
              !inHand || movie?.phase == .shaking else { return }
        let now = Self.now
        if movie?.phase != .shaking {
            settle()
            var after = cup
            do { try after.apply(.mix(.shake), in: catalog) }
            catch { notify(error.message); return }
            let motion = CoastMotion(before: cup, after: after, move: .mix(.shake), start: now, phase: .shaking)
            notice = nil
            movie = motion
            if sound { audio.play(motion) }
        }
        guard var current = movie else { return }
        let previous = current.shakeReversals
        current.trackShake(x: x, y: y, at: now)
        movie = current
        if current.shakeReversals > previous && now - lastKnock > 0.11 {
            lastKnock = now
            InkFeedback.added()
        }
        lastSwing = now
        if shakerAtRest { shakerAtRest = false }
        if sound { audio.setMoving(true) }
        if runner == nil { watchShaker(current.id) }
    }

    private func watchShaker(_ id: UUID) {
        runner = Task { [weak self] in
            var delay = 0.15
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(delay))
                guard !Task.isCancelled, let self, let current = movie, current.id == id,
                      current.phase == .shaking else { return }
                let now = Self.now
                if now - lastSwing >= 0.14 { audio.setMoving(false) }
                let rest = current.start + current.grip.restTime - now
                if rest <= 0 {
                    shakerAtRest = true
                    runner = nil
                    return
                }
                delay = max(0.02, min(rest, now - lastSwing >= 0.14 ? rest : lastSwing + 0.15 - now))
            }
        }
    }

    var shookByHand: Bool {
        guard let current = movie, current.phase == .shaking else { return false }
        return current.shakeReversals > 0 && current.shakeTravel >= 1
    }

    func finishShake() {
        guard var current = movie, current.phase == .shaking else { return }
        current.phase = .decanting(at: Self.now - current.start)
        shakerAtRest = false
        finishGesture(current, byHand: shookByHand)
    }

    func circle(turns: Double) {
        guard !served, !serveNext, !reduced, cup.volume > 0, !inHand || movie?.phase == .circling else { return }
        if movie?.phase != .circling {
            settle()
            var after = cup
            guard (try? after.apply(.mix(.stir), in: catalog)) != nil else { return }
            let motion = CoastMotion(before: cup, after: after, move: .mix(.stir), start: Self.now, phase: .circling)
            movie = motion
            if sound { audio.play(motion) }
        }
        movie?.turns = turns
    }

    func finishCircle() {
        guard var current = movie, current.phase == .circling else { return }
        let path = abs(current.turns)
        guard path > 0.12 else { cancelGesture(); return }
        current.phase = .lifting(at: Self.now - current.start)
        finishGesture(current, byHand: path >= 0.86)
    }

    private func finishGesture(_ current: CoastMotion, byHand: Bool) {
        runner?.cancel()
        feedback?.cancel()
        movie = nil
        commit(current, byHand: byHand)
    }

    func cancelGesture(_ owner: UUID? = nil) {
        if inHand && (owner == nil || movie?.id == owner) { settle() }
    }

    func serve() {
        guard !served, !serveNext, reach.item == nil || reach.returning else { return }
        if let movie, movie.phase == .holding { release(movie.id) }
        if movie?.phase == .circling { finishCircle() }
        if movie?.phase == .shaking { finishShake() }
        if movie?.phase == .pressing { liftMuddler() }
        guard cup.volume > 0 else { notify(CoastCup.Issue.empty.message); return }
        if movie != nil {
            serveNext = true
            notice = CoastOrder.tr("出杯")
            return
        }
        finishOrder(animated: true)
    }

    /// Pressing Serve commits the current glass. Backgrounding or leaving
    /// during a bottle's withdrawal may skip the bloom, never the order.
    private func finishOrder(animated: Bool) {
        if let letterShortfall {
            notify(letterShortfall)
            return
        }
        completed = nil
        if let whole = finishedAsWritten() {
            completed = (draft, wanting)
            remember()
            draft.cup = whole
            refreshDiscovery()
        }
        award = []
        if let order {
            award = state.collection.serve(order, cup: cup, measured: draft.byHand, fromMemory: draft.blind)
            finishedSet = award.contains(.served) && collection.servedCount == CoastOrder.all.count
        }
        if completedPractice, let id = draft.template {
            newMark = book.record(id, byHand: draft.byHand)
            nextPractice = book.suggestion(after: id)
        }
        if let letter, ready { sendReply(for: letter) }
        if isFree {
            visit = CoastLetterMatch.visit(for: cup, catalog: catalog, answered: fulfilled, busy: state.inProgress)
        }
        if isTrial {
            // A freestyle glass is ready as soon as it contains liquid.
            // A trial is disposable only once it has an actual recipe link.
            draft.delivered = linkedRecipe != nil
        } else if ready && !isFree { draft.delivered = true }
        served = true
        notice = nil
        persist()
        guard animated else { return }
        animate(CoastMotion(before: cup, after: cup, move: .empty, start: Self.now, phase: .bloom, reduced: reduced))
        if ready { InkFeedback.saved() } else { InkFeedback.added() }
    }

    private func sendReply(for letter: CoastLetter) {
        let isNew = state.answer(letter, with: cup)
        book.keep(cup, for: letter)
        finishedSet = isNew && fulfilled.count == CoastLetter.all.count
    }

    /// The original letter's work in progress stays at its own table.
    /// Open the receipt on this glass without entering the letter challenge.
    func offerTaste() {
        guard served, isFree, let admirer, sheet == nil else { return }
        if state.reply(to: admirer) == nil {
            sendReply(for: admirer)
            persist()
            InkFeedback.saved()
        }
        present(.reply)
    }

    /// Not once it is a saved recipe, or a guest has already had it.
    var canLeaveAsPoured: Bool { served && completed != nil && draft.savedID == nil && postcard == nil }

    /// Take back the ice and garnish that serving added. The drink stays served, as the maker left it.
    func leaveAsPoured() {
        guard canLeaveAsPoured, let before = completed?.before else { return }
        settle()
        history.removeLast()
        completed = nil
        // Only the glass goes back; a name typed since then stays.
        draft.cup = before.cup
        refreshDiscovery()
        if isFree { visit = CoastLetterMatch.visit(for: cup, catalog: catalog, answered: fulfilled, busy: state.inProgress) }
        persist()
        InkFeedback.removed()
        animate(CoastMotion(before: cup, after: cup, move: .empty, start: Self.now, phase: .bloom, reduced: reduced))
    }

    func resume() {
        settle()
        if !draft.protectsVariation { draft.delivered = nil }
        resetStage()
        persist()
    }

    func goOn() {
        if letter != nil { nextLetter(); return }
        if let nextPractice { practice(nextPractice); return }
        if isTrial { freestyle(); return }
        if let order, let next = collection.after(order) { choose(next, restart: false); return }
        settle()
        remember()
        draft = Draft(cup: CoastCup(glass: cup.glass))
        resetStage()
        persist()
    }

    func present(_ sheet: Sheet) {
        guard !serveNext else { return }
        settle()
        if sheet == .save { enteredTitle = draft.pendingTitle ?? "" }
        self.sheet = sheet
    }

    func notify(_ message: String, seconds: Double = 2.7) {
        timer?.cancel()
        notice = message
        timer = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            if !Task.isCancelled { self?.notice = nil }
        }
    }

    func personalRecipe(id: String, name: String, in catalog: Catalog) -> Recipe? {
        guard linkedRecipe == nil else { return nil }
        let source = isTrial && (draft.trialSource == nil || draft.trialSource == exercise?.target) ? draft.template.flatMap(catalog.recipe) : nil
        guard var item = cup.recipe(id: id, name: name, catalog: catalog, served: source == nil ? nil : exercise?.served(cup)) else { return nil }
        if let source {
            item.cocktailID = source.cocktailID
            item.sourceRecipeID = source.sourceRecipeID ?? source.id
        }
        return item
    }

    /// A cancelled checkout must not cost someone a title. Keep it in the
    /// editor for this glass only, never in the collection or a guest reply.
    func keepTitle(_ title: String) {
        guard linkedRecipe == nil else { return }
        let pending = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let clipped = pending.isEmpty ? nil : String(pending.prefix(60))
        guard draft.pendingTitle != clipped else { return }
        draft.pendingTitle = clipped
        persist()
    }

    func didSave(_ recipe: Recipe) {
        draft.pendingTitle = nil
        draft.savedID = recipe.id
        draft.name = recipe.name
        if isTrial {
            draft.delivered = true
            if let pendingTrial { nextPractice = pendingTrial }
        }
        persist()
        InkFeedback.saved()
    }

    func clearGlass() {
        receive(.empty)
        if isTrial, cup.ingredientCount == 0, let pendingTrial { practice(pendingTrial) }
    }

    private func animate(_ motion: CoastMotion) {
        movie = motion
        if sound { audio.play(motion) }
        let remaining = max(0.02, motion.duration - (Self.now - motion.start))
        runner = Task { [weak self] in
            try? await Task.sleep(for: .seconds(remaining))
            guard !Task.isCancelled, let self, movie?.id == motion.id else { return }
            movie = nil
            audio.stop()
            if !sequence.isEmpty {
                let queued = sequence.removeFirst()
                animate(.init(before: queued.before, after: queued.after, move: queued.move,
                              start: Self.now, reduced: reduced, garnishOrigin: queued.garnishOrigin))
            } else if serveNext {
                serveNext = false
                serve()
            }
        }
    }

    private func resetStage() {
        served = false
        completed = nil
        visit = nil
        newMark = false
        nextPractice = nil
        refreshDiscovery()
        finishedSet = false
        award = []
        notice = nil
        selectShelf(.tray)
    }

    func settle() {
        reach.cancel()
        runner?.cancel()
        runner = nil
        shakerAtRest = false
        feedback?.cancel()
        sequence.removeAll(keepingCapacity: true)
        movie = nil
        audio.stop()
        if serveNext {
            serveNext = false
            finishOrder(animated: false)
        }
    }

    func leave() {
        settle()
        timer?.cancel()
        if !writing { book.freestyle = (state.own, undoStacks[.own, default: []]) }
        if served, isTrial {
            state.place = state.beforeTrial ?? .guest
            persist()
        } else if served, ready, let order, let next = collection.after(order) { choose(next, restart: false) }
        else if served, ready, letter != nil { nextLetter() }
        else if shouldPersist { persist() }
    }

    private func persist() {
        guard !writing else { return }
        shouldPersist = true
        if let data = try? JSONEncoder().encode(state), data.count <= Journal.byteLimit {
            defaults.set(data, forKey: Self.saveKey)
        }
    }

    static var now: TimeInterval { ProcessInfo.processInfo.systemUptime }
}
