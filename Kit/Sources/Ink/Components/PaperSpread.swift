import SwiftUI

extension EnvironmentValues {
    /// This page is the left half of an open spread, whether its facing page or a detail lies beside it. What the
    /// facing page shows is left out here, so the drink of the day never appears twice.
    @Entry public var isOpenSpread = false
    /// This page lies beside another, its leading edge against the fold or the divider.
    @Entry public var isFacingPane = false
    /// The welcome still lies over the page, so nothing on it should start by itself.
    @Entry public var isPageCovered = false
}

/// An open book on iPhone Duo's inner display: `page` up to the fold, `facing` after it. Everywhere else, only `page`,
/// which keeps its identity as the device opens and closes.
public struct PaperSpread<Page: View, Facing: View>: View {
    private let page: Page
    private let facing: Facing
    @Environment(\.layoutDirection) private var direction
    @Environment(\.foldReading) private var foldReading

    public init(@ViewBuilder page: () -> Page, @ViewBuilder facing: () -> Facing) {
        self.page = page()
        self.facing = facing()
    }

    public var body: some View {
        GeometryReader { geometry in
            let _ = foldReading
            let fold = Fold.span(in: geometry, leaving: Self.side, direction: direction)
            HStack(spacing: 0) {
                page.frame(width: fold?.lowerBound)
                if let fold {
                    PaperGutter(width: fold.upperBound - fold.lowerBound)
                    facing.frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
        .background(PaperBackground())
    }

    /// The narrowest page worth opening.
    private static var side: CGFloat { 320 }
}

/// The shade where two pages meet, as in the drinks album.
public struct PaperGutter: View {
    private let width: CGFloat
    @Environment(\.inkTheme) private var theme

    public init(width: CGFloat = 0) { self.width = width }

    public var body: some View {
        Color.clear.frame(width: max(width, 0))
            .overlay {
                LinearGradient(stops: [.init(color: .clear, location: 0),
                                       .init(color: theme.ink.opacity(0.075), location: 0.5),
                                       .init(color: .clear, location: 1)],
                               startPoint: .leading, endPoint: .trailing)
                    .frame(width: max(width, 0) + 20)
                    .ignoresSafeArea()
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .zIndex(1)
    }
}

extension View {
    /// Shades the gutter, bars included, on a page that lays itself out around `paperFold`'s span.
    public func paperGutter() -> some View { modifier(GutterShade()) }
}

private struct GutterShade: ViewModifier {
    @Environment(\.paperFold) private var fold

    func body(content: Content) -> some View {
        content.overlay(alignment: .leading) {
            if let span = fold.span {
                PaperGutter(width: span.upperBound - span.lowerBound).padding(.leading, span.lowerBound)
            }
        }
    }
}
