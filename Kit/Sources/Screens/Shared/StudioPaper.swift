import Catalog
import Ink
import SwiftUI

public struct StudioHeader: View {
    let title: String
    let actionTitle: String
    /// A system symbol in place of the drawn magnifier.
    let systemImage: String?
    let identifier: String
    let action: () -> Void
    @Environment(\.inkTheme) private var theme

    public init(_ title: String, search: @escaping () -> Void) {
        self.title = title
        self.actionTitle = L10n.tr("找酒")
        self.systemImage = nil
        self.identifier = "menu.search"
        self.action = search
    }

    /// The masthead with the chapter's own first action in place of search.
    public init(_ title: String, action actionTitle: String, systemImage: String, identifier: String, perform: @escaping () -> Void) {
        self.title = title
        self.actionTitle = actionTitle
        self.systemImage = systemImage
        self.identifier = identifier
        self.action = perform
    }

    public var body: some View {
        HStack(spacing: 4) {
            Text(verbatim: title).font(.custom(InkFont.serif, size: 44, relativeTo: .largeTitle))
                .tracking(-1).lineLimit(1).minimumScaleFactor(0.65).accessibilityAddTraits(.isHeader)
            FolioPlate("tool-mintLeaves").frame(width: 42, height: 42)
                .rotationEffect(.degrees(-16)).padding(.top, 7)
            Spacer()
            Button(action: action) {
                HStack(spacing: 7) {
                    glyph
                    Text(verbatim: actionTitle).font(InkFont.body(17))
                }.frame(minHeight: 44).padding(.horizontal, 4).contentShape(.rect)
            }.buttonStyle(.plain).accessibilityIdentifier(identifier)
        }.foregroundStyle(theme.ink).frame(minHeight: 60)
        FolioRule()
    }

    @ViewBuilder private var glyph: some View {
        if let systemImage {
            Image(systemName: systemImage).font(.system(size: 19, weight: .light)).frame(width: 22, height: 22)
        } else {
            Image("StudioFind").resizable().frame(width: 22, height: 22)
        }
    }
}

struct StudioHeading: View {
    let title: String
    let english: String
    var count: Int?
    @Environment(\.inkTheme) private var theme

    init(_ title: String, _ english: String, count: Int? = nil) {
        self.title = title
        self.english = english
        self.count = count
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(verbatim: title).font(InkFont.body(20)).foregroundStyle(theme.ink)
            if L10n.showsEnglishEcho(english, title: title) {
                Text(verbatim: english).font(InkFont.english(20)).foregroundStyle(theme.inkSoft)
            }
            Spacer(minLength: 0)
            if let count {
                Text(verbatim: L10n.isChinese ? "\(count) 款" : String(count))
                    .font(InkFont.body(14)).foregroundStyle(theme.inkSoft)
            }
        }
        .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
        .padding(.top, 18).padding(.bottom, 10)
    }
}

extension Recipe {
    /// Short tasting captions on the cover and the shelf. The recipe's full
    /// flavor tags still drive filtering and search.
    static let studioCaptions = [
        "negroni": ["微苦", "草本"], "mojito": ["清爽", "薄荷"], "spritz": ["柑橘", "气泡"],
        "espresso_martini": ["咖啡", "微甜"], "gin_tonic": ["清爽", "气泡"], "daiquiri": ["青柠", "酸甜"],
        "tequila_sunrise": ["果香", "甜"], "ramos_gin_fizz": ["奶香", "柑橘"]
    ]

    var studioCaption: String {
        let notes = Self.studioCaptions[id]?.map { L10n.tr($0) } ?? flavors.prefix(2).map(\.name)
        return notes.joined(separator: " · ")
    }
}

struct StudioPlay: View {
    let recipe: Recipe
    let catalog: Catalog
    let open: (Recipe) -> Void
    @State private var movie: ShelfFilm?
    @Environment(\.inkTheme) private var theme

    var body: some View {
        if !recipe.isPersonal && PreparationProgram.bundled[recipe.id] != nil {
            Button {
                if let film = ShelfFilm(recipe, catalog: catalog) { movie = film }
                else { open(recipe) }
            } label: {
                Image("StudioPlay").resizable().frame(width: 15, height: 15)
                    .foregroundStyle(theme.accent)
                    .frame(width: 27, height: 27).background(theme.paper, in: Circle())
                    .overlay(Circle().stroke(theme.accent.opacity(0.64), lineWidth: 0.8))
                    .frame(width: 44, height: 44).contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L10n.tr("看调酒") + " · " + recipe.name)
            .accessibilityIdentifier("shelf.watch." + recipe.id)
            .sheet(item: $movie) { $0.player { movie = nil } }
        }
    }
}

/// The native plain button fires when a horizontal drag ends inside its generous
/// bounds. A tap recognizer cancels on movement, leaving the swipe to turn the page.
struct FolioActivation: PrimitiveButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(.rect)
            .onTapGesture { configuration.trigger() }
    }
}
