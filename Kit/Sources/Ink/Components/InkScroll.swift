import SwiftUI

extension EnvironmentValues {
    /// Set by the design gallery: ImageRenderer cannot draw scroll views, so containers render flat.
    @Entry public var isStaticRender = false
}

/// A vertical scroll view that renders as a plain stack in static snapshots.
public struct InkScroll<Content: View>: View {
    let axes: Axis.Set
    @ViewBuilder let content: Content
    @Environment(\.isStaticRender) private var isStatic

    public init(_ axes: Axis.Set = .vertical, @ViewBuilder content: () -> Content) {
        self.axes = axes
        self.content = content()
    }

    public var body: some View {
        if isStatic {
            if axes == .horizontal {
                content.fixedSize(horizontal: true, vertical: false)
                    .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
                    .clipped()
            } else {
                content
            }
        } else {
            ScrollView(axes) { content }
                .scrollIndicators(.hidden)
                .modifier(PaperScrollEdge(clipsTop: axes.contains(.vertical)))
                .modifier(BarTitle(enabled: axes == .vertical))
                // A row of choices ends at the page, not under iPhone Duo's vertical bar.
                .modifier(RowEdge(enabled: axes == .horizontal))
        }
    }
}

private struct RowEdge: ViewModifier {
    let enabled: Bool

    func body(content: Content) -> some View {
        if enabled { content.clipped() } else { content }
    }
}

extension View {
    /// Uses the page's own paper behind the navigation bar, also for native lists outside `InkScroll`.
    public func paperScrollEdge() -> some View { modifier(PaperScrollEdge(clipsTop: true)) }
}

private extension View {
    @ViewBuilder func withoutTopBlur() -> some View {
        if #available(iOS 26, macOS 26, *) {
            scrollEdgeEffectHidden(true, for: .top)
        } else {
            self
        }
    }
}

private struct PaperScrollEdge: ViewModifier {
    var clipsTop: Bool

    func body(content: Content) -> some View {
        if clipsTop {
            content
                // The system blur washes out the grain even with a transparent navigation bar.
                .withoutTopBlur()
                // Keep scrolling text below the bar; the page's full-bleed paper remains visible behind it.
                // Other edges retain their existing overflow and bottom-bar behavior.
                .mask { Rectangle().ignoresSafeArea(.container, edges: [.horizontal, .bottom]) }
        } else {
            content
                // A horizontal picker in a top safe-area inset can supply its own navigation-bar blur on iOS 27.
                // Suppress that effect too, without clipping the hand-drawn circles or horizontal scrolling.
                .withoutTopBlur()
        }
    }
}

/// A page's name, handed up by its header: the `InkScroll` around it names the page to the system (the back button's
/// menu, VoiceOver) and shows the name in the navigation bar once the page has scrolled `threshold` points. The scroll
/// view keeps the name, since a lazy stack lets go of a header far off screen.
public struct PageTitle: Equatable, Sendable {
    let name: String
    let threshold: CGFloat

    public init(_ name: String, threshold: CGFloat) {
        self.name = name
        self.threshold = threshold
    }
}

extension View {
    /// Hands the page's name to the scroll view around it; see `PageTitle`.
    public func pageTitle(_ title: PageTitle?) -> some View { preference(key: PageTitleKey.self, value: title) }
}

private struct PageTitleKey: PreferenceKey {
    static let defaultValue: PageTitle? = nil
    static func reduce(value: inout PageTitle?, nextValue: () -> PageTitle?) { value = value ?? nextValue() }
}

/// The name in the bar's centre, faded in while the page is scrolled past its title. A fade, which Reduce Motion keeps:
/// nothing moves. Pages that hand up no name keep an empty bar.
private struct BarTitle: ViewModifier {
    let enabled: Bool
    @State private var title: PageTitle?
    @State private var shown = false
    @Environment(\.inkTheme) private var theme

    func body(content: Content) -> some View {
        if enabled {
            content
                .onPreferenceChange(PageTitleKey.self) { if let new = $0 { title = new } }
                .onScrollGeometryChange(for: Bool.self) { [threshold = title?.threshold ?? .infinity] geometry in
                    geometry.contentOffset.y + geometry.contentInsets.top > threshold
                } action: { _, scrolled in shown = scrolled }
                .modifier(NamedBar(name: title?.name, shown: shown, ink: theme.ink))
        } else {
            content
        }
    }
}

private struct NamedBar: ViewModifier {
    let name: String?
    let shown: Bool
    let ink: Color

    func body(content: Content) -> some View {
        if let name {
            content
                .navigationTitle(name)
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
                .inkToolbar {
                    ToolbarItem(placement: .principal) {
                        Text(name)
                            .font(InkFont.headline(17))
                            .foregroundStyle(ink)
                            .lineLimit(1)
                            .opacity(shown ? 1 : 0)
                            .animation(.easeOut(duration: 0.2), value: shown)
                            .accessibilityHidden(!shown)
                    }
                }
        } else {
            content
        }
    }
}
