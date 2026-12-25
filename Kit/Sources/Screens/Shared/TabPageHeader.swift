import Catalog
import Ink
import SwiftUI

extension EnvironmentValues {
    /// The navigation bar carries this page's masthead beside its actions; the page itself starts under it.
    @Entry var compactTabHeader = false
}

/// A tab's subtitle stays in the page while the masthead shares the native toolbar with its actions. Without the
/// explicit root modifier (including gallery renders and reused search pickers), this is an ordinary page header.
struct TabPageHeader<Subtitle: View>: View {
    let title: String
    var english: String? = nil
    @ViewBuilder let subtitle: Subtitle
    @Environment(\.compactTabHeader) private var compact
    @Environment(\.inkTheme) private var theme

    init(_ title: String, english: String? = nil, @ViewBuilder subtitle: () -> Subtitle) {
        self.title = title
        self.english = english
        self.subtitle = subtitle()
    }

    var body: some View {
        if compact {
            subtitle
                .font(InkFont.isLatin ? InkFont.english(18) : InkFont.body(15))
                .foregroundStyle(theme.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            PageHeader(title, english: english) { subtitle }
        }
    }
}

extension View {
    /// Opt in only on a chapter whose actions stand in the navigation bar, before attaching sheets. Cabinet selection owns
    /// its own toolbar title without changing the page layout or safe area. All other pages retain their usual scrolling
    /// header.
    public func tabPageHeader(_ title: String, english: String, actionsOwnTitle: Bool = false) -> some View {
        modifier(TabNavigationHeader(title: title, english: english, actionsOwnTitle: actionsOwnTitle))
    }

    /// Names a page that has only its bar to say so. The system keeps the name for the back menu and VoiceOver; the reader
    /// sees it in the menu's own type.
    public func barName(_ title: String) -> some View { modifier(BarNamed(title: title)) }
}

/// A page's name as the bar shows it.
public struct BarName: View {
    private let title: String
    @Environment(\.inkTheme) private var theme

    public init(_ title: String) { self.title = title }

    public var body: some View {
        Text(verbatim: title).font(InkFont.headline(17)).foregroundStyle(theme.ink).lineLimit(1)
            .accessibilityAddTraits(.isHeader)
    }
}

private struct BarNamed: ViewModifier {
    let title: String

    func body(content: Content) -> some View {
        content
            .navigationTitle(title)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .inkToolbar { ToolbarItem(placement: .principal) { BarName(title) } }
    }
}

private struct TabNavigationHeader: ViewModifier {
    let title: String
    let english: String
    let actionsOwnTitle: Bool
    @State private var collapsed = false
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.isStaticRender) private var isStaticRender
    @Environment(\.inkTheme) private var theme

    func body(content: Content) -> some View {
        #if os(iOS)
        let name = ChapterName.spoken(english, title: title)
        if !isStaticRender && typeSize <= .xLarge {
            content
                .environment(\.compactTabHeader, true)
                .onScrollGeometryChange(for: Bool.self) {
                    $0.contentOffset.y + $0.contentInsets.top > 24
                } action: { _, scrolled in collapsed = scrolled }
                .navigationTitle(name)
                .navigationBarTitleDisplayMode(.inline)
                .inkToolbar {
                    if !actionsOwnTitle {
                        ToolbarItem(placement: .topBarLeading) {
                            if !collapsed {
                                ChapterName(english, title: name)
                                    .foregroundStyle(theme.ink)
                                    .lineLimit(1).fixedSize()
                                    // The serif's line is taller than the bar; its letters are not.
                                    .frame(height: 44)
                                    // The bar sits closer to the edge than the page under it.
                                    .padding(.leading, 5)
                                    .accessibilityIdentifier("tab-header-expanded")
                            }
                        }
                    }
                }
                .inkToolbar {
                    if !actionsOwnTitle {
                        ToolbarItem(placement: .principal) {
                            if collapsed {
                                BarName(name).accessibilityIdentifier("tab-header-collapsed")
                            } else {
                                Color.clear.frame(width: 0, height: 0).accessibilityHidden(true)
                            }
                        }
                    }
                }
        } else {
            content
        }
        #else
        content
        #endif
    }
}
