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
        DailyGlassWidget()
    }
}

struct DailyGlassEntry: TimelineEntry {
    let date: Date
    let drink: Recipe?
    let isPoured: Bool
}

struct DailyGlassProvider: TimelineProvider {
    func placeholder(in context: Context) -> DailyGlassEntry {
        DailyGlassEntry(date: .now, drink: Catalog.shared.recipe("negroni"), isPoured: true)
    }

    func getSnapshot(in context: Context, completion: @escaping (DailyGlassEntry) -> Void) {
        let entry = entry(for: .now, snapshot: TonightSnapshot.load())
        completion(context.isPreview && entry.drink == nil ? placeholder(in: context) : entry)
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<DailyGlassEntry>) -> Void) {
        let snapshot = TonightSnapshot.load()
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        // Today plus the next few midnights: a new empty glass every day, even if the app is not opened.
        let entries = (0..<6).map { offset in
            entry(for: offset == 0 ? .now : calendar.date(byAdding: .day, value: offset, to: today) ?? .now, snapshot: snapshot)
        }
        completion(Timeline(entries: entries, policy: .atEnd))
    }

    private func entry(for date: Date, snapshot: TonightSnapshot) -> DailyGlassEntry {
        let day = Day(date), catalog = Catalog.shared
        if day == Day(snapshot.updatedAt), let poured = snapshot.poured.flatMap(catalog.recipe) {
            return DailyGlassEntry(date: date, drink: poured, isPoured: true)
        }
        let drink = snapshot.picks?.first { $0.day == day }.flatMap { catalog.recipe($0.recipe) }
            ?? MenuBuilder.featuring(snapshot.readyIDs.compactMap(catalog.recipe), on: date).first
        return DailyGlassEntry(date: date, drink: drink, isPoured: false)
    }
}

struct DailyGlassWidget: Widget {
    var body: some WidgetConfiguration {
        // The kind is older than the name: a widget already on somebody's Home Screen has to stay there.
        StaticConfiguration(kind: "TonightWidget", provider: DailyGlassProvider()) { entry in
            DailyGlassWidgetView(entry: entry)
        }
        .configurationDisplayName(L10n.tr("今天这杯"))
        .description(L10n.tr("每天一只空杯，点开把它倒满。"))
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryInline])
    }
}

struct DailyGlassWidgetView: View {
    let entry: DailyGlassEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.widgetRenderingMode) private var renderingMode

    @AppStorage(AppAppearance.preferenceKey, store: L10n.defaults) private var appearance = AppAppearance.system
    private var theme: InkTheme {
        let scheme = appearance == .system ? colorScheme : appearance == .dark ? ColorScheme.dark : .light
        return InkTheme.resolve(scheme, contrast: contrast)
    }

    var body: some View {
        content
            .environment(\.inkTheme, theme)
            .environment(\.inkIllustrationOutline, renderingMode != .fullColor)
            .environment(\.locale, L10n.locale)
            .environment(\.layoutDirection, L10n.isRTL ? .rightToLeft : .leftToRight)
            .containerBackground(for: .widget) { PaperBackground().environment(\.inkTheme, theme) }
            .widgetURL(AppLink.tab("menu"))
    }

    @ViewBuilder private var content: some View {
        let name = entry.drink?.name ?? L10n.tr("今晚喝点什么？")
        switch family {
        case .accessoryInline:
            Text(verbatim: name)
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Text(L10n.tr("今天这杯")).font(.headline)
                Text(verbatim: name).font(.body)
            }
        case .systemMedium:
            DailyGlassContent(size: .medium, drink: entry.drink, isPoured: entry.isPoured)
        default:
            DailyGlassContent(size: .small, drink: entry.drink, isPoured: entry.isPoured)
        }
    }
}
