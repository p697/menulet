import SwiftUI

/// A page with something to look at and something to do. iPhone Duo lying open puts them on facing pages; standing half
/// open, the first faces the reader and the second lies flat under the hands. Anywhere else the page is `flat`.
public struct FoldedPage<Look: View, Work: View, Flat: View>: View {
    private let look: Look
    private let work: Work
    private let flat: Flat
    @Environment(\.paperFold) private var fold
    @Environment(\.facingBar) private var bar

    public init(@ViewBuilder look: () -> Look, @ViewBuilder work: () -> Work, @ViewBuilder flat: () -> Flat) {
        self.look = look()
        self.work = work()
        self.flat = flat()
    }

    public var body: some View {
        if let span = fold.span {
            HStack(spacing: span.upperBound - span.lowerBound) {
                look.frame(width: span.lowerBound).frame(maxHeight: .infinity)
                work.padding(.bottom, bar).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        } else if let bend = fold.bend {
            VStack(spacing: bend.upperBound - bend.lowerBound) {
                look.frame(height: bend.lowerBound).frame(maxWidth: .infinity)
                work.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
        } else {
            flat
        }
    }
}

extension EnvironmentValues {
    /// The height of the buttons standing on the right page of an open spread; the left page runs on past them.
    @Entry public var facingBar: CGFloat = 0
}
