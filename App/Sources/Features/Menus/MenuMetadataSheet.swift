import Catalog
import Ink
import SwiftUI

/// Both title taps and the management menu edit the same automatically saved metadata.
struct MenuMetadataSheet: View {
    let focusName: Bool
    let save: (DrinkMenu) -> Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkTheme) private var theme
    @State private var draft: DrinkMenu
    @State private var hasDate: Bool
    @State private var date: Date
    @State private var saved = true
    @State private var error: String?

    init(menu: DrinkMenu, focusName: Bool = false, save: @escaping (DrinkMenu) -> Bool) {
        self.focusName = focusName; self.save = save
        _draft = State(initialValue: menu)
        _hasDate = State(initialValue: menu.date != nil)
        _date = State(initialValue: menu.date ?? .now)
    }

    var body: some View {
        NavigationStack {
            InkScroll {
                VStack(alignment: .leading, spacing: 32) {
                    VStack(alignment: .leading, spacing: 12) {
                        fieldLabel(L10n.tr("酒单名称"))
                        UnderlineField(L10n.tr("未命名酒单"), text: $draft.title, label: L10n.tr("酒单名称"),
                                       font: InkFont.title(28), focusOnAppear: focusName, axis: .vertical, lines: 1...4)
                            .submitLabel(.done).onSubmit(finish)
                            .accessibilityIdentifier("menu.title")
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        fieldLabel(L10n.tr("一句话介绍（选填）"))
                        UnderlineField("", text: $draft.subtitle, label: L10n.tr("一句话介绍（选填）"),
                                       font: InkFont.body(17), axis: .vertical, lines: 2...5)
                            .accessibilityIdentifier("menu.subtitle")
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        InkToggle(L10n.tr("显示日期"), isOn: $hasDate)
                        if hasDate {
                            DatePicker(L10n.tr("日期"), selection: $date, displayedComponents: .date)
                                .datePickerStyle(.compact).font(InkFont.body(17))
                                .accessibilityIdentifier("menu.date")
                        }
                    }
                }
                .padding(.horizontal, 24).padding(.top, 24).padding(.bottom, 32)
            }
            .scrollDismissesKeyboard(.interactively)
            .foregroundStyle(theme.ink).tint(theme.accent).background(PaperBackground())
            .navigationTitle(L10n.tr("编辑酒单")).navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(role: .confirm, action: finish)
                        .accessibilityLabel(L10n.tr("保存修改")).accessibilityIdentifier("menu.metadata-done")
                }
            }
            .onChange(of: hasDate) { draft.date = hasDate ? date : nil }
            .onChange(of: date) { if hasDate { draft.date = date } }
            .onChange(of: draft) { _, new in
                if new.title.count > 120 { draft.title = String(new.title.prefix(120)); return }
                if new.subtitle.count > 500 { draft.subtitle = String(new.subtitle.prefix(500)); return }
                persist()
            }
            .interactiveDismissDisabled(!saved).menuSaveError($error)
        }
        .localizedInterface().presentationDetents([.large]).presentationBackground { PaperBackground() }
    }

    private func fieldLabel(_ title: String) -> some View {
        Text(title).font(InkFont.caption(14)).foregroundStyle(theme.inkSoft).accessibilityHidden(true)
    }

    private func persist() {
        saved = save(draft)
        if !saved { error = L10n.tr("这次没能保存，请重试。刚才填写的内容还在。") }
    }

    private func finish() {
        persist()
        if saved { dismiss() }
    }
}
