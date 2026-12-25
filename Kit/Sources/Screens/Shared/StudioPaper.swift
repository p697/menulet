import Catalog
import Ink
import SwiftUI

/// A chapter's masthead, set as on the colour card: its English name large in the serif, and the reader's own word for it
/// small and grey underneath. A Latin interface, whose word is the same one again, shows it once. The chapter's own first
/// action stands at the far end.
struct StudioHeader<Action: View>: View {
    private let english: String
    private let title: String
    private let detail: String?
    private let isSentence: Bool
    private let identifier: String
    private let action: Action
    @Environment(\.compactTabHeader) private var compact
    @Environment(\.inkTheme) private var theme

    /// `detail` follows the word on the same line, as the number of drinks does on the card.
    init(_ english: String, title: String, detail: String? = nil, identifier: String = "chapter.title",
         @ViewBuilder action: () -> Action) {
        self.english = english
        self.title = ChapterName.spoken(english, title: title)
        self.detail = detail
        isSentence = false
        self.identifier = identifier
        self.action = action()
    }

    /// `sentence` says more than the chapter's name ("今晚能调 19 杯"), so an English interface keeps it over the name.
    init(_ english: String, sentence: String, identifier: String = "chapter.title", @ViewBuilder action: () -> Action) {
        self.english = english
        title = sentence
        detail = nil
        isSentence = true
        self.identifier = identifier
        self.action = action()
    }

    var body: some View {
        let echoes = L10n.showsEnglishEcho(english, title: title)
        let caption = [echoes ? title : nil, detail].compactMap { $0 }.joined(separator: " · ")
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                // The bar already carries the name beside the chapter's actions.
                if !compact {
                    Group {
                        if isSentence && !echoes {
                            // Standing alone, a sentence too long for one large line takes two even ones.
                            ViewThatFits(in: .horizontal) {
                                ChapterName(english, title: title).lineLimit(1)
                                BalancedText(title, evenLines: true) { $0.font(InkFont.display(34)) }
                                    .accessibilityAddTraits(.isHeader)
                            }
                        } else {
                            ChapterName(english, title: title).lineLimit(1).minimumScaleFactor(0.5)
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier(identifier)
                }
                if !caption.isEmpty {
                    Text(verbatim: caption).font(InkFont.body(16)).foregroundStyle(theme.inkSoft).monospacedDigit()
                        .fixedSize(horizontal: false, vertical: true)
                        // The name above is already read in the reader's language.
                        .accessibilityLabel(detail ?? "").accessibilityHidden(detail == nil)
                }
            }
            Spacer(minLength: 0)
            // As tall as the name, so an action centres on it rather than on both lines.
            action.frame(minHeight: 56)
        }
        .foregroundStyle(theme.ink)
        .padding(.top, 4)
    }
}

extension StudioHeader where Action == EmptyView {
    init(_ english: String, title: String, detail: String? = nil, identifier: String = "chapter.title") {
        self.init(english, title: title, detail: detail, identifier: identifier) { EmptyView() }
    }

    init(_ english: String, sentence: String, identifier: String = "chapter.title") {
        self.init(english, sentence: sentence, identifier: identifier) { EmptyView() }
    }
}

/// The large line of a masthead. VoiceOver hears it in the reader's language.
struct ChapterName: View {
    private let english: String
    private let title: String

    init(_ english: String, title: String) {
        self.english = english
        self.title = title
    }

    /// The name in the reader's language; in English, the masthead's own.
    static func spoken(_ english: String, title: String) -> String { L10n.language == "en" ? english : title }

    var body: some View {
        let echoes = L10n.showsEnglishEcho(english, title: title)
        Text(verbatim: echoes ? english : title)
            .font(echoes || InkFont.isLatin ? .custom(InkFont.serif, size: 44, relativeTo: .largeTitle) : InkFont.display(34))
            .tracking(-0.6)
            .accessibilityLabel(title)
            .accessibilityAddTraits(.isHeader)
    }
}

/// A page with nothing on it yet: an empty glass in pencil, and under it the way to fill it.
struct EmptyGlass<Actions: View>: View {
    let glass: Glassware
    var note: String?
    @ViewBuilder let actions: Actions
    @Environment(\.inkTheme) private var theme

    var body: some View {
        VStack(spacing: 0) {
            // Undrawn colour is what sets a drink still to come apart from one that is poured.
            JournalEmptyGlass(glass).saturation(0).opacity(theme.isNight ? 0.8 : 0.72).frame(height: 220)
                // Not every plate has its glass in the middle.
                .offset(x: glass == .coupe ? -10 : 0)
            if let note {
                BalancedText(note, alignment: .center) { $0.font(InkFont.body(16)).foregroundStyle(theme.inkSoft).lineSpacing(3) }
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 300).padding(.top, 10)
            }
            VStack(spacing: 6) { actions }.padding(.top, 24)
        }
        .frame(maxWidth: .infinity)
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
