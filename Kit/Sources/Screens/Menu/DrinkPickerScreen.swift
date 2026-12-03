import Catalog
import Engine
import Ink
import SwiftUI

extension SearchScreen {
    /// Single-select callers omit this. Selection stays with the caller, so changing a filter never loses picks.
    public struct Selection {
        let selected: Set<String>
        let existing: Set<String>
        let scopes: [RecipePickerScope]
        let showsAvailability: Bool
        let toggleVisible: ((Set<String>) -> Void)?
        public init(selected: Set<String>, existing: Set<String> = [], scopes: [RecipePickerScope] = [],
                    showsAvailability: Bool = false, toggleVisible: ((Set<String>) -> Void)? = nil) {
            self.selected = selected; self.existing = existing; self.scopes = scopes
            self.showsAvailability = showsAvailability; self.toggleVisible = toggleVisible
        }
    }
}

/// The same browsing, filtering and bottom search for journal, party and menu picking. The optional confirmation
/// turns it into a multi-select sheet; it steps aside while the keyboard is up, keeping results and search usable.
public struct DrinkPickerScreen: View {
    let model: MenuScreen.Model
    @Binding var query: String
    let title: String?
    let selection: SearchScreen.Selection?
    let initialScope: RecipePickerScope
    let confirmTitle: String?
    let confirmEnabled: Bool
    let confirm: () -> Void
    let reportMissing: ((String) -> Void)?
    let open: (Recipe) -> Void
    @FocusState private var focused: Bool

    public init(model: MenuScreen.Model, query: Binding<String>, title: String? = nil,
                selection: SearchScreen.Selection? = nil, initialScope: RecipePickerScope = .all,
                confirmTitle: String? = nil, confirmEnabled: Bool = true, confirm: @escaping () -> Void = {},
                reportMissing: ((String) -> Void)? = nil, open: @escaping (Recipe) -> Void) {
        self.model = model; _query = query; self.title = title; self.selection = selection; self.initialScope = initialScope
        self.confirmTitle = confirmTitle; self.confirmEnabled = confirmEnabled; self.confirm = confirm
        self.reportMissing = reportMissing; self.open = open
    }

    public var body: some View {
        SearchScreen(model: model, query: $query, browse: .menu, isEditing: focused, reportMissing: reportMissing,
                     title: title, selection: selection, initialScope: initialScope,
                     endEditing: { focused = false }, open: open)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                VStack(spacing: 12) {
                    InkSearchBar(L10n.tr("酒名、材料或口味"), text: $query, focus: $focused)
                    if let confirmTitle, !focused {
                        Button(action: confirm) { Text(confirmTitle).frame(maxWidth: .infinity) }
                            .buttonStyle(.ink).disabled(!confirmEnabled)
                            // This fixed bar must leave room for results at the largest accessibility sizes.
                            // Recipe content still follows the user's full text size, with unpinned filters.
                            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                            .accessibilityIdentifier("menu.confirm-drinks")
                    }
                }
                .padding(.horizontal, 16).padding(.vertical, 10)
                .background { PaperFade(edge: .bottom) }
            }
    }
}
