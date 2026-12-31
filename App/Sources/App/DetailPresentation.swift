import Catalog
import Ink
import Screens
import SwiftUI
import UIKit

/// Detail navigation is embedded on iPad and presented over the selected tab on iPhone.
struct DetailPresentation: View {
    let target: Router.DetailTarget
    var close: (() -> Void)? = nil
    @Environment(Router.self) private var router
    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var zoomNamespace

    private var zoom: InkZoom {
        InkZoom(namespace: zoomNamespace) { source, action in
            router.navigationSource = source
            defer { router.navigationSource = nil }
            action()
        }
    }

    /// The first page is laid out just as this one is, so it is simply there, and its glass moves back by itself.
    private func handBack() {
        var cut = Transaction()
        cut.disablesAnimations = true
        withTransaction(cut) { router.detailTarget = nil }
    }

    private func goBack() {
        if let close { close() } else if router.tookTheGlass, RecipeStand.isInSight { handBack() } else { dismiss() }
    }

    /// A page that grew out of a card is already pulled back into it by the system. Any other is pulled down by the page
    /// itself; beside its browser it has nowhere to go.
    private var foldBack: FoldBack? {
        close == nil && !router.isPresentingChildFlow && (target.route.source == nil || reduceMotion) ? FoldBack(action: goBack) : nil
    }

    var body: some View {
        @Bindable var router = router
        NavigationStack(path: $router.detailPath) {
            DetailDestination(route: target.route)
                .environment(\.foldBack, foldBack)
                .inkToolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button(action: goBack) {
                            Image("StudioBack").renderingMode(.template).resizable().flipsForRightToLeftLayoutDirection(true).frame(width: 22, height: 22).foregroundStyle(theme.ink)
                        }.accessibilityLabel(L10n.tr("返回")).accessibilityIdentifier("detail.close")
                    }
                }
                .navigationDestination(for: DetailRoute.self) { route in
                    DetailDestination(route: route).environment(\.foldBack, nil).paperBack().inkZoomDestination(route.source)
                }
        }
        .modifier(KeptGlass())
        .environment(\.closeEmbeddedDetail, close)
        .modifier(FlowPresentations(owner: .detail, zoom: zoom))
        .environment(\.inkZoom, zoom)
        .environment(\.openRecipe, OpenRecipeAction { router.openDetail(.recipe($0)) })
        .interactiveDismissDisabled(router.isPresentingChildFlow)
        .localizedInterface()
    }
}

private struct DetailDestination: View {
    let route: DetailRoute

    var body: some View {
        switch route {
        case .recipe(let id, _): RecipeContainer(recipeID: id)
        case .logEntry(let id): LogEntryContainer(entryID: id)
        }
    }
}

/// Logging, following and adding ingredients must be presented by the visible level, not by covered tabs.
struct FlowPresentations: ViewModifier {
    let owner: Router.FlowOwner
    let zoom: InkZoom
    @Environment(Router.self) private var router
    @Environment(\.inkTheme) private var theme

    func body(content: Content) -> some View {
        content
            .environment(\.openHomeBar, OpenHomeBarAction { router.openBar($0) })
            .fullScreenCover(item: binding(\.barTarget, inactive: nil), onDismiss: router.coverDismissed) { target in
                CoastRoom(recipe: target.recipe, entry: target.entry)
                    .environment(\.inkTheme, theme)
                    .localizedInterface()
            }
            .sheet(item: binding(\.logTarget, inactive: nil), onDismiss: router.logDismissed) { target in
                LogContainer(target: target)
                    .environment(\.inkTheme, theme)
                    .localizedInterface()
            }
            .sheet(item: followBinding(tablet: true), onDismiss: router.coverDismissed) { target in
                followContent(target)
                    .presentationSizing(.page)
            }
            .fullScreenCover(item: followBinding(tablet: false), onDismiss: router.coverDismissed) { target in
                followContent(target).inkZoomDestination(target.source)
            }
    }

    /// A page sheet respects iPad window controls when the app is resized; iPhone stays immersive.
    private func followBinding(tablet: Bool) -> Binding<Router.FollowTarget?> {
        guard (UIDevice.current.userInterfaceIdiom == .pad) == tablet else { return .constant(nil) }
        return binding(\.followTarget, inactive: nil)
    }

    private func followContent(_ target: Router.FollowTarget) -> some View {
        FollowAlongContainer(target: target)
            .environment(\.inkZoom, zoom)
            .environment(\.inkTheme, theme)
            .localizedInterface()
    }

    private func binding<Value>(_ keyPath: ReferenceWritableKeyPath<Router, Value>, inactive: Value) -> Binding<Value> {
        Binding(
            get: { router.flowOwner == owner ? router[keyPath: keyPath] : inactive },
            set: { if router.flowOwner == owner { router[keyPath: keyPath] = $0 } }
        )
    }
}

extension EnvironmentValues {
    @Entry var closeEmbeddedDetail: (() -> Void)? = nil
}

/// The first recipe page of a launch takes several times as long as the next one: everything on it is looked up and drawn for the
/// first time. So one stands behind the first page for a moment, where nobody sees it, once today's glass is still and no finger moves.
@MainActor enum RecipeRehearsal {
    private static var isDone = false

    static func run(model: AppModel, plus: PlusStore, router: Router, theme: InkTheme) async {
        repeat {
            guard !isDone, (try? await Task.sleep(for: .seconds(1))) != nil else { return }
            // Someone was quicker: that page was the first one.
            if router.detailTarget != nil { isDone = true }
        } while PaintStage.shared.isBusy || PaintStage.shared.drink == nil || router.tab != .menu || RunLoop.main.currentMode == .tracking
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard !isDone, let recipe = PaintStage.shared.drink?.id, let window = scenes.first(where: { $0.activationState == .foregroundActive })?.keyWindow else { return }
        isDone = true
        let page = UIHostingController(rootView: DetailPresentation(target: .init(route: .recipe(recipe)))
            .environment(\.isRehearsal, true).environment(\.inkTheme, theme).environment(model).environment(Router()).environment(plus)
            .environment(\.locale, L10n.locale).modelContainer(model.container))
        page.view.frame = window.bounds
        page.view.isUserInteractionEnabled = false
        page.view.accessibilityElementsHidden = true
        window.insertSubview(page.view, at: 0)
        page.view.layoutIfNeeded()
        // Its first picture is drawn at the end of this turn.
        try? await Task.sleep(for: .milliseconds(100))
        page.view.removeFromSuperview()
    }
}
