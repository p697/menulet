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
