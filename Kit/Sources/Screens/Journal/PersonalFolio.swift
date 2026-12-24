import Catalog
import Ink
import SwiftUI

/// Only the active chapter mounts thumbnails.
public struct PersonalFolio: View {
    private enum Chapter: String, CaseIterable {
        case favorites, creations, journal

        var name: String {
            switch self {
            case .favorites: L10n.tr("喜欢的酒")
            case .creations: CoastOrder.tr("我的创作")
            case .journal: L10n.tr("酒记")
            }
        }
    }

    private let catalog: Catalog
    private let favorites: [Recipe]
    private let creations: [Recipe]
    private let revisions: [String: Date]
    private let entries: [LogEntry]
    private let open: (Recipe) -> Void
    private let browse: () -> Void
    private let write: () -> Void
    private let log: () -> Void
    private let read: (UUID) -> Void
    private let settings: () -> Void
    @State private var chapter: Chapter = .favorites
    @Environment(\.inkTheme) private var theme
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.openHomeBar) private var bar
    @Environment(\.isOpenSpread) private var isOpenSpread

    public init(catalog: Catalog, favorites: [Recipe], creations: [Recipe], revisions: [String: Date],
                entries: [LogEntry], open: @escaping (Recipe) -> Void, browse: @escaping () -> Void,
                write: @escaping () -> Void, log: @escaping () -> Void, read: @escaping (UUID) -> Void,
                settings: @escaping () -> Void) {
        self.catalog = catalog
        self.favorites = favorites
        self.creations = creations
        self.revisions = revisions
        self.entries = entries
        self.open = open
        self.browse = browse
        self.write = write
        self.log = log
        self.read = read
        self.settings = settings
    }

    public var body: some View {
        PaperSpread { page } facing: { facing }
    }

    /// The open chapter's latest drink, printed on the facing page.
    @ViewBuilder private var facing: some View {
        let recent = entries.first
        switch chapter {
        case .favorites where !favorites.isEmpty:
            FacingPlate(eyebrow: chapter.name, recipe: favorites[0], catalog: catalog) { open(favorites[0]) }
        case .creations where !creations.isEmpty:
            FacingPlate(eyebrow: chapter.name, recipe: creations[0], catalog: catalog) { open(creations[0]) }
        case .journal:
            if let recent, let recipe = recent.recordedRecipe(in: catalog) {
                FacingPlate(eyebrow: L10n.date(recent.date, template: "MMMd"), recipe: recipe, catalog: catalog, watches: false) {
                    read(recent.id)
                }
            } else { frontispiece }
        default: frontispiece
        }
    }

    /// Nothing kept yet: the folio's own cover.
    private var frontispiece: some View {
        prints(of: ["clover_club", "mojito", "negroni"].compactMap { catalog.recipe($0) }).scaleEffect(2.4).padding(.leading, 6)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(PaperBackground())
    }

    private var page: some View {
        InkScroll {
            MenuColumn {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(verbatim: "My Folio").font(InkFont.english(45)).lineLimit(1).minimumScaleFactor(0.7)
                        if L10n.language != "en" {
                            Text(L10n.tr("私人画册")).font(InkFont.body(19))
                        }
                    }
                    Spacer()
                    if !type.isAccessibilitySize && !isOpenSpread { prints(of: Array((favorites + creations).prefix(3))) }
                    Button(action: settings) {
                        Image(systemName: "gearshape").foregroundStyle(theme.inkSoft).frame(width: 44, height: 44)
                    }.accessibilityLabel(L10n.tr("设置")).accessibilityIdentifier("menu.settings")
                }.padding(.vertical, 16)
                FolioRule()
                Section {
                    switch chapter {
                    case .favorites:
                        if favorites.isEmpty {
                            Button(L10n.tr("找一杯"), action: browse).buttonStyle(.inkSecondary)
                                .frame(maxWidth: .infinity).padding(.top, 40)
                        } else { ShelfGrid(recipes: favorites, catalog: catalog, open: open) }
                    case .creations:
                        HStack {
                            Text(verbatim: "House specials").font(InkFont.english(23)).foregroundStyle(theme.inkSoft)
                            Spacer()
                            Button(L10n.tr("写配方"), systemImage: "plus", action: write)
                                .foregroundStyle(theme.accent).frame(minHeight: 44)
                        }.padding(.vertical, 10)
                        ForEach(creations.indices.lazy.map { ($0, creations[$0]) }, id: \.1.id) { index, recipe in
                            Button { open(recipe) } label: {
                                HStack(spacing: 16) {
                                    FolioDrink(recipe: recipe).frame(width: 96, height: 120)
                                    VStack(alignment: .leading, spacing: 6) {
                                        let stamp = revisions[recipe.id].map { "  ·  " + L10n.date($0, template: "MMMd") } ?? ""
                                        Text(verbatim: "No. " + String(creations.count - index) + stamp)
                                            .font(InkFont.hand(17)).foregroundStyle(theme.accent)
                                        Text(verbatim: recipe.name).font(InkFont.headline())
                                        Text(verbatim: recipe.tagline).font(InkFont.caption()).foregroundStyle(theme.inkSoft).lineLimit(3)
                                    }.multilineTextAlignment(.leading)
                                    Spacer()
                                }.padding(.vertical, 9).contentShape(.rect)
                            }.accessibilityIdentifier("folio.creation." + recipe.id)
                            Divider()
                        }
                        if bar.isAvailable {
                            Button(CoastOrder.tr("随心调")) { bar() }.buttonStyle(.inkSecondary)
                                .frame(maxWidth: .infinity).padding(.vertical, 24)
                        }
                    case .journal:
                        Button(L10n.tr("记一杯"), systemImage: "square.and.pencil", action: log)
                            .foregroundStyle(theme.accent).frame(maxWidth: .infinity, minHeight: 54, alignment: .trailing)
                        ForEach(entries) { entry in
                            Button { read(entry.id) } label: {
                                JournalRow(entry: entry, recipe: entry.recordedRecipe(in: catalog))
                            }
                            Divider()
                        }
                    }
                } header: { tabs.background(PaperBackground()) }
            }.padding(.horizontal, 18).frame(maxWidth: 900).frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain).foregroundStyle(theme.ink).background(PaperBackground())
    }

    /// What is kept here, fanned out beside the title.
    private func prints(of samples: [Recipe]) -> some View {
        HStack(spacing: -37) {
            ForEach(Array(samples.enumerated()), id: \.element.id) { index, recipe in
                FolioDrink(recipe: recipe).frame(width: 64, height: 84).padding(5)
                    .background(theme.paper).overlay(Rectangle().stroke(theme.inkFaint.opacity(0.4), lineWidth: 0.5))
                    .shadow(color: .black.opacity(0.12), radius: 4, y: 3)
                    .rotationEffect(.degrees(Double(index - 1) * 12))
            }
        }.padding(.trailing, 6).accessibilityHidden(true)
    }

    private var tabs: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) { choices }
            InkScroll(.horizontal) { HStack(spacing: 20) { choices } }
        }.frame(maxWidth: .infinity).overlay(alignment: .bottom) { Divider() }
    }

    @ViewBuilder private var choices: some View {
        ForEach(Chapter.allCases, id: \.self) { section in
            let count = section == .journal ? entries.count : section == .creations ? creations.count : favorites.count
            Button { chapter = section } label: {
                HStack(spacing: 5) {
                    Text(verbatim: section.name).font(InkFont.item(16))
                    Text(String(count)).font(InkFont.hand(17)).handRoom()
                }.fixedSize().frame(maxWidth: .infinity, minHeight: 48).contentShape(.rect)
                    .foregroundStyle(chapter == section ? theme.accent : theme.ink)
                    .overlay(alignment: .bottom) { if chapter == section { theme.accent.frame(height: 2) } }
            }
            .buttonStyle(.plain).accessibilityAddTraits(chapter == section ? .isSelected : [])
            .accessibilityIdentifier("folio." + section.rawValue)
        }
    }
}
