import SwiftUI

/// `LazyVStack` on device, so a long list only builds the rows on screen; a plain stack in gallery renders,
/// where ImageRenderer skips lazy content.
public struct InkLazyStack<Content: View>: View {
    let alignment: HorizontalAlignment
    let spacing: CGFloat
    @ViewBuilder let content: Content
    @Environment(\.isStaticRender) private var isStatic

    public init(alignment: HorizontalAlignment = .leading, spacing: CGFloat = 0, @ViewBuilder content: () -> Content) {
        self.alignment = alignment
        self.spacing = spacing
        self.content = content()
    }

    public var body: some View {
        if isStatic {
            VStack(alignment: alignment, spacing: spacing) { content }
        } else {
            LazyVStack(alignment: alignment, spacing: spacing) { content }
        }
    }
}

/// Facts set like the spec line on a menu: small label over value, equal columns split by pen strokes,
/// between two hand rules. At accessibility text sizes the facts stack one per line, so no value is cut.
public struct FactStrip: View {
    public struct Fact: Hashable, Sendable {
        public var label: String
        public var value: String

        public init(_ label: String, _ value: String) {
            self.label = label
            self.value = value
        }
    }

    let facts: [Fact]
    let seed: UInt64
    @Environment(\.inkTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize

    public init(_ facts: [Fact], seed: UInt64 = 53) {
        self.facts = facts
        self.seed = seed
    }

    public var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(Array(facts.enumerated()), id: \.offset) { _, fact in
                        VStack(alignment: .leading, spacing: 2) {
                            label(fact)
                            value(fact)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                HStack(alignment: .top, spacing: 0) {
                    ForEach(Array(facts.enumerated()), id: \.offset) { index, fact in
                        if index > 0 { divider }
                        VStack(spacing: 4) {
                            label(fact)
                            value(fact).multilineTextAlignment(.center)
                        }
                        .padding(.horizontal, 6)
                        .frame(maxWidth: .infinity)
                    }
                }
            }
        }
        .padding(.vertical, 12)
        .overlay(alignment: .top) { HandRule(seed: seed, color: theme.inkFaint) }
        .overlay(alignment: .bottom) { HandRule(seed: seed &+ 1, color: theme.inkFaint) }
        .accessibilityElement(children: .combine)
    }

    private func label(_ fact: Fact) -> some View {
        Text(fact.label).font(InkFont.caption(12.5)).foregroundStyle(theme.inkSoft)
    }

    private func value(_ fact: Fact) -> some View {
        Text(fact.value)
            .font(InkFont.item(16))
            .foregroundStyle(theme.ink)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var divider: some View {
        InkLine(pen: Pen(width: 1, wobble: 0.4, taper: 4, overshoot: 0, pressure: 0.2), seed: 7, color: theme.inkFaint) { rect in
            var path = Path()
            path.move(to: CGPoint(x: rect.midX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
            return path
        }
        .frame(width: 2, height: 30)
        .padding(.top, 4)
    }
}
