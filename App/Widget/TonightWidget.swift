import Catalog
import Engine
import Ink
import Screens
import SwiftUI
import WidgetKit

@main
struct XiaojiudanWidgets: WidgetBundle {
    init() { InkFonts.register() }

    var body: some Widget {
        TonightWidget()
    }
}

struct TonightEntry: TimelineEntry {
    let date: Date
    let pick: Recipe?
    /// Drinks ready with no swap, and those ready only with one.
    let readyCount: Int
    let swapCount: Int
    let cabinetCount: Int
}

struct TonightProvider: TimelineProvider {
    func placeholder(in context: Context) -> TonightEntry {
        TonightEntry(date: .now, pick: Catalog.shared.recipe("negroni"), readyCount: 12, swapCount: 0, cabinetCount: 10)
    }

    func getSnapshot(in context: Context, completion: @escaping (TonightEntry) -> Void) {
        let entry = entry(for: .now, snapshot: TonightSnapshot.load())
        completion(context.isPreview && entry.pick == nil ? placeholder(in: context) : entry)
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TonightEntry>) -> Void) {
        let snapshot = TonightSnapshot.load()
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        // Today plus the next few midnights, so the pick changes even if the app is not opened.
        let entries = (0..<4).map { offset -> TonightEntry in
            let day = offset == 0 ? Date.now : calendar.date(byAdding: .day, value: offset, to: today) ?? .now
            return entry(for: day, snapshot: snapshot)
        }
        completion(Timeline(entries: entries, policy: .atEnd))
    }

    private func entry(for date: Date, snapshot: TonightSnapshot) -> TonightEntry {
        let catalog = Catalog.shared
        let ready = snapshot.readyIDs.compactMap(catalog.recipe)
        let pick = MenuBuilder.featuring(ready, on: date).first
        // Swaps come last in natural order. Ids this catalog lacks (the user's own recipes) count as neither.
        let swaps = snapshot.readyIDs.suffix(snapshot.swapCount ?? 0).compactMap(catalog.recipe).count
        return TonightEntry(date: date, pick: pick, readyCount: ready.count - swaps, swapCount: swaps, cabinetCount: snapshot.cabinetCount)
    }
}

struct TonightWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "TonightWidget", provider: TonightProvider()) { entry in
            TonightWidgetView(entry: entry)
        }
        .configurationDisplayName(L10n.tr("今晚这一杯"))
        .description(L10n.tr("每天从你家酒柜里挑一杯能调的酒。"))
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryInline])
    }
}

struct TonightWidgetView: View {
    let entry: TonightEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.widgetRenderingMode) private var renderingMode

    @AppStorage(ArtStyle.preferenceKey, store: L10n.defaults) private var artStyle = ArtStyle.riso
    @AppStorage(AppAppearance.preferenceKey, store: L10n.defaults) private var appearance = AppAppearance.system
    private var theme: InkTheme {
        let scheme = appearance == .system ? colorScheme : appearance == .dark ? ColorScheme.dark : .light
        var value = InkTheme.resolve(scheme, contrast: contrast); value.artStyle = artStyle; return value
    }

    var body: some View {
        content
            .environment(\.inkTheme, theme)
            .environment(\.inkIllustrationOutline, renderingMode != .fullColor)
            .environment(\.locale, L10n.locale)
            .environment(\.layoutDirection, L10n.isRTL ? .rightToLeft : .leftToRight)
            .containerBackground(for: .widget) { PaperBackground().environment(\.inkTheme, theme) }
            .widgetURL(entry.pick.map { AppLink.recipe($0.id) } ?? AppLink.tab("cabinet"))
    }

    @ViewBuilder private var content: some View {
        switch family {
        case .accessoryInline:
            Text(entry.pick.map { L10n.tr("今晚：{0}", $0.name) } ?? L10n.tr("今晚喝点什么？"))
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                TonightCount(ready: entry.readyCount, swaps: entry.swapCount).font(.headline)
                Text(entry.pick?.name ?? L10n.tr("先整理一下酒柜")).font(.body)
            }
        case .systemMedium:
            TonightWidgetContent(size: .medium, pick: entry.pick, readyCount: entry.readyCount, swapCount: entry.swapCount,
                                 cabinetCount: entry.cabinetCount)
        default:
            TonightWidgetContent(size: .small, pick: entry.pick, readyCount: entry.readyCount, swapCount: entry.swapCount,
                                 cabinetCount: entry.cabinetCount)
        }
    }
}
