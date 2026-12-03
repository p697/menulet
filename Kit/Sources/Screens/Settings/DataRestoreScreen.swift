import Catalog
import Ink
import SwiftUI

/// A readable inventory of the chosen backup; the store only changes after its one primary action.
public struct DataRestoreScreen: View {
    public struct Row: Identifiable, Sendable {
        public let id: String
        public let title: String
        public let count: Int
        public init(id: String, title: String, count: Int) { self.id = id; self.title = title; self.count = count }
    }
    public let date: Date
    public let rows: [Row]
    public let missingPhotos: Bool
    public let keepsDefaultDeletions: Bool
    public let restoring: Bool
    public let restore: () -> Void
    @Environment(\.inkTheme) private var theme

    public init(date: Date, rows: [Row], missingPhotos: Bool, keepsDefaultDeletions: Bool = false, restoring: Bool, restore: @escaping () -> Void) {
        self.date = date; self.rows = rows; self.missingPhotos = missingPhotos; self.restoring = restoring; self.restore = restore
        self.keepsDefaultDeletions = keepsDefaultDeletions
    }

    public var body: some View {
        InkScroll {
            VStack(alignment: .leading, spacing: 24) {
                PageHeader(L10n.tr("恢复我的数据"), english: "Restore your data", subtitle: date.formatted(.dateTime.year().month().day().hour().minute().locale(L10n.locale)))
                VStack(spacing: 0) {
                    ForEach(rows) { row in
                        SettingsValueRow(title: row.title, value: row.count.formatted(.number.locale(L10n.locale)))
                            .padding(.vertical, 8)
                            .accessibilityElement(children: .combine)
                    }
                }
                HandRule(seed: 89, color: theme.inkFaint)
                VStack(alignment: .leading, spacing: 12) {
                    Text(verbatim: keepsDefaultDeletions
                         ? L10n.tr("缺少的内容会补回来。已删除的默认酒单不会恢复，当前修改过的酒单会保留。")
                         : L10n.tr("缺少的内容会补回来，现有内容不会被删除。"))
                        .font(InkFont.item(17)).foregroundStyle(theme.ink)
                    Text(verbatim: L10n.tr("同一配方和默认版本只采用修改时间较新的一份。酒柜、酒记等已有记录保留本机内容。"))
                        .font(InkFont.body(15)).foregroundStyle(theme.inkSoft)
                    if missingPhotos {
                        Text(verbatim: L10n.tr("单独的 data.json 不含照片。要一起恢复照片，请选择完整的 zip 备份。"))
                            .font(InkFont.body(15)).foregroundStyle(theme.accent)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 28)
        }
        .background(PaperBackground())
        .safeAreaInset(edge: .bottom) {
            Button(action: restore) {
                HStack(spacing: 10) {
                    if restoring { ProgressView().controlSize(.small) }
                    Text(restoring ? L10n.tr("正在恢复…") : L10n.tr("合并恢复"))
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.ink)
            .disabled(restoring)
            .accessibilityIdentifier("settings.restore.confirm")
            .padding(.horizontal, 22)
            .padding(.vertical, 12)
            .background(PaperBackground())
        }
    }
}
