import SwiftUI

/// The top line of a printed menu entry: name, an optional tick, English name, a dotted leader, and the strength flush right.
///
/// Built to survive large Dynamic Type: the strength never wraps or truncates, the Chinese name wraps if it must
/// (the tick then moves in front of it, so it never lands mid-name), and the English name drops out whole rather than
/// trailing off in an ellipsis.
public struct MenuNameLine: View {
    let name: String
    let english: String
    /// A compact estimate, including an unconfirmed strength or trace amount.
    let strength: String
    /// A small pen tick written right after the name.
    let ticked: Bool
    @Environment(\.inkTheme) private var theme
    @ScaledMetric(relativeTo: .body) private var tick: CGFloat = 13

    public init(name: String, english: String, percent: Int, ticked: Bool = false) {
        self.init(name: name, english: english, strength: "\(percent)%", ticked: ticked)
    }

    public init(name: String, english: String, strength: String, ticked: Bool = false) {
        self.name = name
        self.english = english
        self.strength = strength
        self.ticked = ticked
    }

    public var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            Group {
                if ticked {
                    // After the name while it fits on one line; in front of a name that has to wrap.
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            nameText
                            // A little more air after than before, so the tick belongs to the name, not the English.
                            tickMark.padding(.trailing, 3)
                        }
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            tickMark
                            nameText
                        }
                    }
                } else {
                    nameText
                }
            }
            .layoutPriority(2)
            // Whole English name and the leader if they fit, otherwise the leader alone.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 7) {
                    if name.localizedCaseInsensitiveCompare(english) != .orderedSame {
                    Text(english)
                        .font(InkFont.english(15))
                        .foregroundStyle(theme.inkSoft)
                        .fixedSize()
                    }
                    leader
                }
                leader
            }
            Text(verbatim: strength)
                .font(InkFont.hand(20))
                .foregroundStyle(theme.ink)
                .monospacedDigit()
                .handRoom()
                .fixedSize()
                .layoutPriority(3)
        }
    }

    private var nameText: some View {
        Text(name)
            .font(InkFont.item())
            .foregroundStyle(theme.ink)
    }

    /// The stroke's low point sits just under the baseline, as a pen tick after a word would.
    private var tickMark: some View {
        HandCheck(color: theme.ink)
            .frame(width: tick, height: tick)
            .alignmentGuide(.firstTextBaseline) { d in d.height * 0.92 - 1 }
    }

    private var leader: some View {
        LeaderDots()
            .alignmentGuide(.firstTextBaseline) { d in d[.bottom] - 2 }
            .frame(minWidth: 12)
    }
}
