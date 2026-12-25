import Catalog
import SwiftUI

/// Primary and secondary buttons with a hand-inked edge.
public struct InkButtonStyle: ButtonStyle {
    public enum Kind: Sendable { case primary, secondary, quiet }
    let kind: Kind
    @Environment(\.inkTheme) private var theme
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(_ kind: Kind = .primary) { self.kind = kind }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(InkFont.item(kind == .quiet ? 16 : 18))
            .foregroundStyle(kind != .primary ? theme.ink : isEnabled ? theme.paper : theme.ink.opacity(0.4))
            .padding(.horizontal, kind == .quiet ? 12 : 22)
            .padding(.vertical, kind == .quiet ? 8 : 13)
            .frame(minHeight: 44)
            .background {
                if kind == .primary {
                    // Disabled, it stays solid (paper under a faded ink) so nothing behind it shows through.
                    InkBlob(seed: 31).fill(theme.paper)
                    InkBlob(seed: 31).fill(theme.ink.opacity(isEnabled ? 1 : 0.1))
                } else if kind == .secondary {
                    // Closed, so it neither starts nor ends thin.
                    InkLine(pen: Pen(width: 1.5, wobble: 0.6, wavelength: 60, taper: 0, overshoot: 0, pressure: 0.2), seed: 17) { rect in
                        Path(roundedRect: rect.insetBy(dx: 1.5, dy: 1.5), cornerRadius: min(rect.height / 2, 6))
                    }
                }
            }
            .opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1) : kind == .primary ? 1 : 0.35)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .animation(Animation.ink(.snappy(duration: 0.18), reduceMotion: reduceMotion), value: configuration.isPressed)
            .contentShape(.rect)
    }
}

/// A line that opens to show more. The system's own draws its arrow in black among plain buttons.
public struct InkDisclosureStyle: DisclosureGroupStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View { Row(configuration: configuration) }

    private struct Row: View {
        let configuration: Configuration
        @Environment(\.inkTheme) private var theme
        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        var body: some View {
            VStack(alignment: .leading, spacing: 0) {
                Button {
                    withAnimation(Animation.ink(.snappy, reduceMotion: reduceMotion)) { configuration.isExpanded.toggle() }
                } label: {
                    HStack(spacing: 12) {
                        configuration.label
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.forward")
                            .font(.system(size: 13, weight: .medium)).foregroundStyle(theme.inkSoft)
                            .rotationEffect(.degrees(configuration.isExpanded ? (L10n.isRTL ? -90 : 90) : 0))
                            .accessibilityHidden(true)
                    }
                    .frame(minHeight: 44)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityHint(configuration.isExpanded ? L10n.tr("收起") : L10n.tr("展开"))
                if configuration.isExpanded { configuration.content }
            }
        }
    }
}

/// A cut-paper button with a gently irregular inked edge.
struct InkBlob: Shape {
    let seed: UInt64

    func path(in rect: CGRect) -> Path {
        let base = Path(roundedRect: rect, cornerRadius: min(rect.height / 2, 6))
        guard let outline = InkGeometry.polylines(of: base, spacing: 2).first else { return base }
        let wobble = Wobble(seed: seed)
        var path = Path()
        let count = outline.points.count
        for (i, point) in outline.points.enumerated() {
            let t = CGFloat(i) / CGFloat(max(count, 1)) * 6
            let dx = (point.x - rect.midX), dy = (point.y - rect.midY)
            let length = max(hypot(dx, dy), 0.001)
            // The last of the edge comes round to where it began, so the two ends meet without a step.
            let last = max(0, t - 5), home = last * last * (3 - 2 * last)
            let shift = (wobble(t) * (1 - home) + wobble(0) * home) * 0.9
            let p = CGPoint(x: point.x + dx / length * shift, y: point.y + dy / length * shift)
            if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
        }
        path.closeSubpath()
        return path
    }
}

extension ButtonStyle where Self == InkButtonStyle {
    public static var ink: InkButtonStyle { InkButtonStyle(.primary) }
    public static var inkSecondary: InkButtonStyle { InkButtonStyle(.secondary) }
    public static var inkQuiet: InkButtonStyle { InkButtonStyle(.quiet) }
}

/// A word you can circle. Selection draws a pen circle around it.
public struct CircleChoice: View {
    let title: String
    let selected: Bool
    let action: () -> Void
    @Environment(\.inkTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(_ title: String, selected: Bool, action: @escaping () -> Void) {
        self.title = title
        self.selected = selected
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Text(title)
                .font(InkFont.item(17))
                .foregroundStyle(selected ? theme.ink : theme.inkSoft)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .frame(minHeight: 44)
                .background {
                    // Room around it for the pen's overrun, so it stays off the words above and below.
                    HandCircle(progress: selected ? 1 : 0, color: theme.accent, seed: InkRandom.hash(title))
                        .padding(.horizontal, 3)
                        .padding(.vertical, 4)
                        .animation(Animation.ink(.easeOut(duration: 0.35), reduceMotion: reduceMotion), value: selected)
                }
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: selected) { _, new in new }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// A line of words to circle that scrolls sideways: nothing circled until one is picked, and picking it again lets it
/// go. How the screens filter (moods, base spirits).
public struct CircleChoiceRow<Option: Hashable>: View {
    let options: [Option]
    let selected: Option?
    let name: (Option) -> String
    let verticalPadding: CGFloat
    let optionIdentifier: ((Option) -> String)?
    let pick: (Option?) -> Void

    public init(_ options: [Option], selected: Option?, name: @escaping (Option) -> String, verticalPadding: CGFloat = 0,
                optionIdentifier: ((Option) -> String)? = nil, pick: @escaping (Option?) -> Void) {
        self.options = options
        self.selected = selected
        self.name = name
        self.verticalPadding = verticalPadding
        self.optionIdentifier = optionIdentifier
        self.pick = pick
    }

    public var body: some View {
        InkScroll(.horizontal) {
            HStack(spacing: 2) {
                ForEach(options, id: \.self) { option in
                    let choice = CircleChoice(name(option), selected: selected == option) { pick(selected == option ? nil : option) }
                    if let optionIdentifier {
                        choice.accessibilityIdentifier(optionIdentifier(option))
                    } else {
                        choice
                    }
                }
            }
            .padding(.horizontal, 12)
            // Keep the pen's overrun inside the scroll viewport, rather than padding outside its clipping bounds.
            .padding(.vertical, verticalPadding)
        }
    }
}
