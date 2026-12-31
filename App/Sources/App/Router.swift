import Catalog
import Engine
import Foundation
import Observation
import Screens

enum AppTab: String, Hashable {
    case menu, counter, drinkMenus, journal
}

/// Every screen a tab can push. One enum in one path keeps back-navigation in order.
enum Route: Hashable {
    case collection(String, source: String? = nil)
    case colours
    case find
    case drinkMenu(UUID, ingredients: Bool? = nil, source: String? = nil)
    /// The printed menus, open at one of them; without one, those that were put away.
    case prints(UUID?, source: String? = nil)
    case month(Int, Int, source: String? = nil)
    case year
    case party
}

/// Full-screen detail routes never enter a tab's path or change its tab-bar safe area.
enum DetailRoute: Hashable {
    case recipe(String, source: String? = nil)
    case logEntry(UUID)

    var source: String? {
        if case .recipe(_, let source) = self { return source }
        return nil
    }
}

/// App-wide presentation state: which tab, each tab's stack, and which modal flow is showing.
@MainActor
@Observable
final class Router {
    var tab: AppTab = .menu
    var paths: [AppTab: [Route]] = [:]
    /// Ephemeral source supplied by a synchronous view action, then copied into its destination.
    @ObservationIgnored var navigationSource: String?

    /// Logging a drink (from a recipe, or a free-form entry when `recipeID` is nil).
    struct LogTarget: Identifiable {
        let id = UUID()
        var recipeID: String?
        var editing: UUID?
        var snapshot: RecipeSnapshot?
        /// The drink before 尝一口 adjusted it, so the log can offer to keep the new ratio.
        var beforeTasting: RecipeSnapshot?
        /// What 尝一口 was answered with last.
        var verdict: TasteFix.Verdict?
    }

    enum CounterEntry: Equatable {
        case letter(CoastLetter), freestyle
    }

    struct BarTarget: Identifiable {
        let id = UUID()
        let recipe: Recipe?
        let entry: CounterEntry?
    }

    var barTarget: BarTarget? {
        didSet { if barTarget != nil { coverOnScreen = true } }
    }

    struct FollowTarget: Identifiable {
        let id = UUID()
        var recipeID: String
        var servings: Int
        var snapshot: RecipeSnapshot?
        /// Used only by the screenshot launch route; ordinary flows begin at preparation.
        var initialStep: Int? = nil
        var source: String? = nil
        /// The round of an evening this pours. Finished, it goes to the table instead of the journal.
        var serving: UUID? = nil
    }

    struct DetailTarget: Identifiable {
        let id = UUID()
        let route: DetailRoute
        /// Beside the tabs rather than over them. Fixed while the detail is open, so folding or
        /// unfolding iPhone Duo resizes the detail in place instead of rebuilding it and its sheets.
        var inline = false
    }

    var detailTarget: DetailTarget? {
        didSet { if detailTarget != nil { detailOnScreen = true } }
    }
    var detailPath: [DetailRoute] = []
    /// The open recipe took its glass from the first page, which can have it back.
    @ObservationIgnored var tookTheGlass = false
    /// New details open beside the tabs instead of covering them: on iPad, and in a regular-width
    /// window such as iPhone Duo's inner display.
    var detailsInline = false
    private var detailOnScreen = false

    /// Only the visible level presents shared flows; tabs stay mounted underneath details.
    enum FlowOwner { case tabs, detail }
    var flowOwner: FlowOwner { detailOnScreen ? .detail : .tabs }

    /// A glass just written down, and the picture of its month without it and with it. Shown on a recipe once the sheet has gone;
    /// the first page has the picture anyway.
    struct Kept: Identifiable {
        let id = UUID()
        let title: String, before: MonthPage, after: MonthPage
    }
    private(set) var kept: Kept?
    @ObservationIgnored private var keeping: Kept?

    func keep(_ glass: Kept) { keeping = glass }
    func keptIsSeen() { kept = nil }

    var logTarget: LogTarget? {
        didSet { if logTarget != nil { logOnScreen = true } }
    }
    private var logOnScreen = false
    var followTarget: FollowTarget? {
        didSet { if followTarget != nil { coverOnScreen = true } }
    }
    /// Settings floats above the tabs without changing their navigation paths.
    var isShowingSettings = false {
        didSet { if isShowingSettings { coverOnScreen = true } }
    }
    /// The shelf stands open under the colour card.
    var isShelfOpen = false
    /// Drops on the card are being picked for a menu.
    var isPickingDrinks = false

    /// Follow-along or settings is up or still dismissing; both release this gate in `coverDismissed`.
    private var coverOnScreen = false
    /// A link that arrived while the user was in the middle of something; applied once they finish.
    private var deferred: (@MainActor () -> Void)?
    /// What to present once the full-screen cover on screen has finished going away.
    private var afterCover: (@MainActor () -> Void)?

    var isPresentingChildFlow: Bool { logOnScreen || coverOnScreen }
    var isPresentingFlow: Bool { detailOnScreen || isPresentingChildFlow }

    func openBar(_ recipe: Recipe? = nil, entry: CounterEntry? = nil) {
        guard !isPresentingChildFlow else { return }
        barTarget = BarTarget(recipe: recipe, entry: entry)
    }

    func visitRecipeFromBar(_ id: String) {
        afterCover = {
            if case let .recipe(current, _) = self.detailPath.last ?? self.detailTarget?.route, current == id { return }
            self.openDetail(.recipe(id))
        }
        barTarget = nil
    }

    func showSettings() {
        guard !isPresentingChildFlow, !detailOnScreen || detailTarget?.inline == true else { return }
        isShowingSettings = true
    }

    func push(_ route: Route, in tab: AppTab? = nil) {
        let destination: Route
        switch route {
        case .collection(let id, let source): destination = .collection(id, source: source ?? navigationSource)
        case .drinkMenu(let id, let ingredients, let source):
            destination = .drinkMenu(id, ingredients: ingredients, source: source ?? navigationSource)
        case .prints(let id, let source): destination = .prints(id, source: source ?? navigationSource)
        case .month(let year, let month, let source): destination = .month(year, month, source: source ?? navigationSource)
        default: destination = route
        }
        paths[tab ?? self.tab, default: []].append(destination)
    }

    /// First detail covers the current tab; subsequent recipes push inside that cover.
    func openDetail(_ route: DetailRoute) {
        guard !isPresentingChildFlow else { return }
        let destination: DetailRoute
        switch route {
        case .recipe(let id, let source): destination = .recipe(id, source: source ?? navigationSource)
        case .logEntry: destination = route
        }
        if let detailTarget {
            if destination != (detailPath.last ?? detailTarget.route) { detailPath.append(destination) }
        } else if !detailOnScreen {
            detailTarget = DetailTarget(route: destination, inline: detailsInline)
        }
    }

    /// From a list: beside it the next one takes the place of the last, over it it is opened.
    func browseDetail(_ route: DetailRoute) {
        if detailsInline { selectDetail(route) } else { openDetail(route) }
    }

    /// Browsing a different drink in a wide workspace replaces the inspector, not its history.
    func selectDetail(_ route: DetailRoute) {
        guard !isPresentingChildFlow else { return }
        detailPath = []
        detailTarget = DetailTarget(route: route, inline: true)
    }

    /// Tabs show their own browser, so leaving one closes the detail beside it.
    func selectTab(_ tab: AppTab) {
        if tab == .counter { openBar(); return }
        guard !isPresentingChildFlow else { return }
        if detailTarget?.inline == true { closeInlineDetail() }
        self.tab = tab
    }

    /// A chapter opened from a link has no card behind it yet.
    func backToColours() {
        if paths[.menu, default: []].last != .colours { paths[.menu] = [.colours] }
        selectTab(.menu)
    }

    /// 酒架, under the card in the light of what is at home.
    func openShelf() {
        perform {
            self.backToColours()
            self.isShelfOpen = true
        }
    }

    /// The card, to pick the drinks of a new menu from.
    func pickDrinks() {
        backToColours()
        isShelfOpen = false
        isPickingDrinks = true
    }

    /// Embedded details have no modal dismissal animation to wait for.
    func closeInlineDetail() {
        guard !isPresentingChildFlow else { return }
        detailTarget = nil
        detailDismissed()
    }

    /// Keep the cover's path and presentation ownership until its dismissal animation ends.
    func detailDismissed() {
        detailOnScreen = false
        tookTheGlass = false
        detailPath = []
        applyDeferredIfIdle()
    }

    func logDismissed() {
        logOnScreen = false
        kept = detailOnScreen ? keeping : nil
        keeping = nil
        applyDeferredIfIdle()
    }

    /// Shows a recipe from outside the app (widget, link) without discarding a half-written note.
    func open(recipeID: String, in tab: AppTab) {
        perform {
            self.tab = tab
            self.openDetail(.recipe(recipeID))
        }
    }

    func show(_ tab: AppTab, at route: Route? = nil) {
        perform {
            if tab == .counter { self.openBar(); return }
            self.tab = tab
            if let route { self.paths[tab] = [route] }
        }
    }

    /// Photos are optional inside the log sheet.
    func log(recipeID: String?, editing: UUID? = nil, snapshot: RecipeSnapshot? = nil, beforeTasting: RecipeSnapshot? = nil,
             verdict: TasteFix.Verdict? = nil) {
        logTarget = LogTarget(recipeID: recipeID, editing: editing, snapshot: snapshot, beforeTasting: beforeTasting, verdict: verdict)
    }

    /// The round that has just been finished, until the evening has taken note of it.
    var served: UUID?

    func follow(recipeID: String, servings: Int, snapshot: RecipeSnapshot? = nil, serving: UUID? = nil) {
        followTarget = FollowTarget(recipeID: recipeID, servings: servings, snapshot: snapshot, source: navigationSource, serving: serving)
    }

    func followFromLink(recipeID: String, initialStep: Int? = nil) {
        perform { self.followTarget = FollowTarget(recipeID: recipeID, servings: 1, initialStep: initialStep) }
    }

    /// The last step of following along: close it, then log the drink as it was made.
    func finishFollowing(recipeID: String, snapshot: RecipeSnapshot? = nil, beforeTasting: RecipeSnapshot? = nil, verdict: TasteFix.Verdict? = nil) {
        if let round = followTarget?.serving {
            afterCover = { self.served = round }
        } else {
            afterCover = { self.log(recipeID: recipeID, snapshot: snapshot, beforeTasting: beforeTasting, verdict: verdict) }
        }
        followTarget = nil
    }

    /// Called by every full-screen cover's `onDismiss`, once it has gone and presenting the next thing is safe.
    func coverDismissed() {
        coverOnScreen = false
        let next = afterCover
        afterCover = nil
        next?()
        applyDeferredIfIdle()
    }

    private func perform(_ action: @escaping @MainActor () -> Void) {
        if isPresentingFlow { deferred = action } else { action() }
    }

    private func applyDeferredIfIdle() {
        guard !isPresentingFlow, let action = deferred else { return }
        deferred = nil
        action()
    }
}
