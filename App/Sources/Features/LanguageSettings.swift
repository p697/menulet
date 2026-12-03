import Catalog
import Ink
import Screens
import SwiftUI

struct LanguageSettings: View {
    @AppStorage(L10n.preferenceKey, store: L10n.defaults) private var selection = "system"
    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkTheme) private var theme

    var body: some View {
        NavigationStack {
            InkScroll {
                VStack(alignment: .leading, spacing: 12) {
                    PageHeader(L10n.tr("应用语言"), english: "Language")
                    Text(verbatim: L10n.tr("拍照识别结果会使用此语言。瓶身原文和你写的配方、笔记保持原样。"))
                        .font(InkFont.body(15)).foregroundStyle(theme.inkSoft)
                    row("system", L10n.tr("跟随系统"))
                    HandRule(seed: 45)
                    ForEach(L10n.languages) { language in row(language.id, language.name) }
                }
                .padding(22)
            }
            .background(PaperBackground())
            .sheetCloseButton { dismiss() }
            .toolbarBackground(.hidden, for: .navigationBar)
        }
        .localizedInterface()
        .presentationBackground { PaperBackground() }
    }

    private func row(_ id: String, _ name: String) -> some View {
        Button {
            selection = id
            dismiss()
        } label: {
            HStack {
                // System type supports every language's own script in this multilingual list.
                Text(verbatim: name).font(.body)
                Spacer()
                if selection == id { Image(systemName: "checkmark").foregroundStyle(theme.accent) }
            }
            .foregroundStyle(theme.ink)
            .padding(.vertical, 10)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("language." + id)
        .accessibilityAddTraits(selection == id ? .isSelected : [])
    }
}
