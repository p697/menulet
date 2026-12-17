import Catalog
import Ink
import SwiftUI

private extension EnvironmentValues {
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
    /// Opt in only on the four tab roots, before attaching sheets. Cabinet selection owns its own toolbar title
    /// without changing the page layout or safe area. All other pages retain their usual scrolling header.
    public func tabPageHeader(_ title: String, actionsOwnTitle: Bool = false) -> some View {
        modifier(TabNavigationHeader(title: title, actionsOwnTitle: actionsOwnTitle))
    }
}

private struct TabNavigationHeader: ViewModifier {
    let title: String
    let actionsOwnTitle: Bool
    @State private var collapsed = false
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.isStaticRender) private var isStaticRender
    @Environment(\.inkTheme) private var theme

    /// The front cover carries the wordmark. Its spoken title and the scrolled title stay
    /// in the reader's language, just like the other tabs.
    @ViewBuilder private var expandedTitle: some View {
        if title == L10n.tr("配方") {
            Text(verbatim: Brand.wordmark).font(.custom(InkFont.serif, size: 35, relativeTo: .title2))
        } else {
            Text(title).font(InkFont.display())
        }
    }

    func body(content: Content) -> some View {
        #if os(iOS)
        if !isStaticRender && typeSize <= .xLarge {
            content
                .environment(\.compactTabHeader, true)
                .onScrollGeometryChange(for: Bool.self) {
                    $0.contentOffset.y + $0.contentInsets.top > 24
                } action: { _, scrolled in collapsed = scrolled }
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .inkToolbar(.hidden) {
                    if !actionsOwnTitle {
                        ToolbarItem(placement: .topBarLeading) {
                            if !collapsed {
                                expandedTitle
                                    .foregroundStyle(theme.ink)
                                    .fixedSize()
                                    .accessibilityLabel(title)
                                    .accessibilityAddTraits(.isHeader)
                                    .accessibilityIdentifier("tab-header-expanded")
                            }
                        }
                    }
                }
                .toolbar {
                    if !actionsOwnTitle {
                        ToolbarItem(placement: .principal) {
                            if collapsed {
                                Text(title)
                                    .font(InkFont.headline(17))
                                    .foregroundStyle(theme.ink)
                                    .accessibilityAddTraits(.isHeader)
                                    .accessibilityIdentifier("tab-header-collapsed")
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
