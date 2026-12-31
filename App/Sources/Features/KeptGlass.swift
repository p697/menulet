import Catalog
import Engine
import Ink
import Screens
import SwiftUI

/// A drink written down over its recipe: its month lies on the page for a moment and takes the glass in. No words, and nothing to
/// put away.
struct KeptGlass: ViewModifier {
    @Environment(AppModel.self) private var model
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                ZStack {
                    if let kept = router.kept {
                        Picture(kept: kept, catalog: model.catalog).id(kept.id).transition(.opacity)
                            .task {
                                AccessibilityNotification.Announcement(kept.title + L10n.listSeparator + L10n.tr("喝过")).post()
                                try? await Task.sleep(for: .milliseconds(2300))
                                router.keptIsSeen()
                            }
                    }
                }
                .animation(reduceMotion ? nil : .easeOut(duration: 0.28), value: router.kept?.id)
                // Between the two words at the foot of the page, where it covers nothing one reads.
                .padding(.bottom, 4)
                .allowsHitTesting(false).accessibilityHidden(true)
            }
    }

    private struct Picture: View {
        let kept: Router.Kept
        let catalog: Catalog
        @State private var isIn = false
        @State private var nods = 0
        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        var body: some View {
            SmallMonth(page: isIn ? kept.after : kept.before, catalog: catalog, nods: nods).frame(height: 54)
                .task {
                    try? await Task.sleep(for: .milliseconds(420))
                    isIn = true
                    if !reduceMotion { nods += 1 }
                }
        }
    }
}
