import Catalog
import Engine
import Ink
import Screens
import SwiftUI

struct BatchContainer: View {
    let recipe: Recipe
    let follow: (Recipe, Int) -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var container: Batch.Container

    init(recipe: Recipe, container: Batch.Container = .millilitres(750), follow: @escaping (Recipe, Int) -> Void) {
        self.recipe = recipe; self.follow = follow; _container = State(initialValue: container)
    }

    var body: some View {
        NavigationStack {
            BatchScreen(recipe: recipe, catalog: model.catalog, container: $container,
                        follow: { follow(recipe, $0) })
                .sheetCloseButton { dismiss() }
                .toolbarBackground(.hidden, for: .navigationBar)
        }
        .localizedInterface()
        .presentationBackground { PaperBackground() }
    }
}
