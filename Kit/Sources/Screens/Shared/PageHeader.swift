import Catalog
import Ink
import SwiftUI

/// A full page header: its name in display type with an English echo beside it, and a line under it.
/// Sheets, pushed pages and tab roots at larger text sizes use it;
/// primary page actions belong in the navigation bar above it. A secondary selection control can sit beside it.
///
/// The echo only stands beside a script it differs from (`L10n.showsEnglishEcho`); a Latin interface instead sets the
/// line under the title in Instrument Serif italic, the menu's second voice.
///
/// The title in words is handed to the `InkScroll` around it (`pageTitle`), which names the page to the system and
/// fades the name into the navigation bar once the title has scrolled halfway under it.
public struct PageHeader<Title: View, Subtitle: View>: View {
    let title: Title
    /// The title in words, when it is one string.
    let name: String?
    let english: String?
    let subtitle: Subtitle
    @State private var titleHeight: CGFloat = 0
    @Environment(\.inkTheme) private var theme

    /// `name` is the title in words, when a custom title has them; without it the bar stays empty.
    public init(name: String? = nil, english: String? = nil, @ViewBuilder title: () -> Title, @ViewBuilder subtitle: () -> Subtitle) {
        self.title = title()
        self.name = name
        self.english = english
        self.subtitle = subtitle()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            titleLine
                .foregroundStyle(theme.ink)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { titleHeight = $0 }
            subtitle
                .font(InkFont.isLatin ? InkFont.english(18) : InkFont.body(15))
                .foregroundStyle(theme.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 4)
        .pageTitle(name.map { PageTitle($0, threshold: titleHeight / 2) })
    }

    /// The English sits on the title's baseline, or under it when the two don't fit one line. It is decoration, so
    /// VoiceOver reads the title alone.
    @ViewBuilder private var titleLine: some View {
        if let english, L10n.showsEnglishEcho(english, title: name) {
            let echo = Text(english).font(InkFont.english(22)).foregroundStyle(theme.inkSoft).accessibilityHidden(true)
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 10) { title; echo }
                VStack(alignment: .leading, spacing: 2) { title; echo }
            }
        } else {
            title
        }
    }
}

extension PageHeader where Title == Text {
    public init(_ title: String, english: String? = nil, @ViewBuilder subtitle: () -> Subtitle) {
        self.init(name: title, english: english, title: { Text(title).font(InkFont.display()) }, subtitle: subtitle)
    }
}

extension PageHeader where Title == Text, Subtitle == Text {
    public init(_ title: String, english: String? = nil, subtitle: String) {
        self.init(title, english: english) { Text(subtitle) }
    }
}

extension PageHeader where Title == Text, Subtitle == EmptyView {
    public init(_ title: String, english: String? = nil) {
        self.init(title, english: english) { EmptyView() }
    }
}

/// Fills the screen like a poster, and scrolls instead when it cannot fit (short phones, large text).
struct FillOrScroll<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        ViewThatFits(in: .vertical) {
            content
            InkScroll { content }
        }
    }
}

/// A page with nothing on it yet: the header at the top and the empty state in the middle of the room left,
/// a little above centre where the eye expects it.
struct EmptyPage<Header: View, Content: View>: View {
    @ViewBuilder let header: Header
    @ViewBuilder let content: Content

    var body: some View {
        FillOrScroll {
            VStack(spacing: 0) {
                header
                Spacer(minLength: 32)
                content
                Spacer(minLength: 32)
                Spacer(minLength: 0).frame(maxHeight: 56)
            }
            .padding(.horizontal, 22)
        }
        .background(PaperBackground())
    }
}
