import AppIntents
import Catalog
import Engine
import Foundation
import Ink
import Screens
import SwiftUI

/// "嘿 Siri，小酒单今晚能调什么" — answers from the widget snapshot without opening the app.
struct TonightIntent: AppIntent {
    static let title: LocalizedStringResource = "今晚能调什么"
    static let description = IntentDescription("看看家里的酒今晚能调哪几杯。")

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog & ShowsSnippetView {
        let snapshot = TonightSnapshot.load()
        let swaps = min(max(snapshot.swapCount ?? 0, 0), snapshot.readyIDs.count)
        var ready = MenuBuilder.featuring(snapshot.readyIDs.dropLast(swaps).compactMap(Catalog.shared.recipe), on: .now)
        // Whoever has the day's drink without alcohol is not recommended another kind here.
        if snapshot.isAlcoholFree == true { ready.removeAll { !$0.isNonAlcoholic } }
        // The same drink the first page and the widget show, when it can be made.
        if let today = snapshot.picks?.first(where: { $0.day == Day() })?.recipe, let index = ready.firstIndex(where: { $0.id == today }) {
            ready.insert(ready.remove(at: index), at: 0)
        }
        guard let pick = ready.first else {
            let hint = snapshot.cabinetCount == 0 ? L10n.tr("先打开小酒单，告诉它你家有哪些酒。") : L10n.tr("家里的酒还差一点，打开小酒单看看只差一样的酒。")
            return .result(dialog: IntentDialog(stringLiteral: hint), view: snippet(nil))
        }
        let others = ready.dropFirst().prefix(2).map(\.name)
        var sentence = L10n.tr("今晚能调 {0} 杯。推荐{1}：{2}", ready.count, pick.name, pick.tagline)
        if !others.isEmpty { sentence += " " + L10n.tr("还可以试试：{0}", others.joined(separator: L10n.listSeparator)) }
        return .result(dialog: IntentDialog(stringLiteral: sentence), view: snippet(pick))
    }

    @MainActor private func snippet(_ pick: Recipe?) -> some View {
        DailyGlassContent(size: .medium, drink: pick, isPoured: true)
            .padding(18).frame(height: 184)
            .environment(\.inkTheme, .day)
            .background(PaperBackground())
    }
}

/// Opens the app on tonight's menu.
struct OpenTonightIntent: AppIntent {
    static let title: LocalizedStringResource = "打开今晚的酒单"
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult & OpensIntent {
        .result(opensIntent: OpenURLIntent(AppLink.tab("tonight")))
    }
}

struct XiaojiudanShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: TonightIntent(),
            phrases: ["\(.applicationName)今晚能调什么", "用\(.applicationName)看看今晚喝什么", "\(.applicationName)今晚喝什么"],
            shortTitle: "今晚能调什么",
            systemImageName: "wineglass"
        )
        AppShortcut(
            intent: OpenTonightIntent(),
            phrases: ["打开\(.applicationName)的酒单"],
            shortTitle: "今晚的酒单",
            systemImageName: "list.bullet.rectangle"
        )
        AppShortcut(
            intent: OpenRecipeIntent(),
            phrases: ["用\(.applicationName)查看\(\.$target)"],
            shortTitle: "查看配方",
            systemImageName: "wineglass"
        )
    }
}
