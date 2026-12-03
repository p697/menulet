import Catalog
import Ink
import SwiftUI

/// Quiet paper controls shared by all four inspectors.
struct StudioChoice: View {
    let title: String
    let selected: Bool
    var icon: String? = nil
    var swatch: Color? = nil
    let action: () -> Void
    @Environment(\.inkTheme) private var theme
    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                if let swatch { Circle().fill(swatch).overlay(Circle().strokeBorder(theme.inkSoft.opacity(0.45), lineWidth: 0.6)).frame(width: 13, height: 13) }
                if let icon { Image(systemName: icon).font(.system(size: 15, weight: .light)) }
                Text(title).font(InkFont.caption(14)).fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(selected ? theme.accent : theme.inkSoft)
            .frame(maxWidth: .infinity, minHeight: 42)
            .padding(.horizontal, 8)
            .background(selected ? theme.accent.opacity(0.065) : theme.paper.opacity(0.4), in: RoundedRectangle(cornerRadius: 5))
            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(selected ? theme.accent.opacity(0.65) : theme.inkFaint.opacity(0.35), lineWidth: 0.7))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct StudioRoundButton: View {
    let icon: String
    let title: String
    let action: () -> Void
    @Environment(\.inkTheme) private var theme
    @Environment(\.isEnabled) private var enabled
    var body: some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 14, weight: .regular))
                .frame(width: 30, height: 30)
                .background(theme.paper, in: Circle())
                .overlay(Circle().strokeBorder(theme.inkFaint.opacity(0.5), lineWidth: 0.7))
                .frame(width: 44, height: 44).contentShape(.rect)
        }.buttonStyle(.plain).foregroundStyle(theme.ink).opacity(enabled ? 1 : 0.3).accessibilityLabel(title)
    }
}

/// A fine ruled scale, with a generous touch area and explicit current value.
struct StudioSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    var suffix = "%"
    var multiplier = 100.0
    @Environment(\.inkTheme) private var theme
    @Environment(\.layoutDirection) private var direction
    @Environment(\.isEnabled) private var enabled
    private var progress: Double { min(1, max(0, (value - range.lowerBound) / (range.upperBound - range.lowerBound))) }
    private var text: String { "\(Int((value * multiplier).rounded()))\(suffix)" }
    private func set(_ newValue: Double) { guard enabled else { return }; value = min(range.upperBound, max(range.lowerBound, range.lowerBound + ((newValue - range.lowerBound) / step).rounded() * step)) }
    var body: some View {
        HStack(spacing: 14) {
            Text(title).font(InkFont.caption(14)).foregroundStyle(theme.inkSoft).frame(minWidth: 36, alignment: .leading)
            GeometryReader { geometry in
                let width = max(1, geometry.size.width - 18)
                let fraction = direction == .rightToLeft ? 1 - progress : progress
                ZStack(alignment: .leading) {
                    Capsule().fill(theme.inkFaint.opacity(0.45)).frame(height: 1)
                    HStack(spacing: 0) {
                        ForEach(0...Int(((range.upperBound - range.lowerBound) / step).rounded()), id: \.self) { index in
                            if index > 0 { Spacer(minLength: 0) }
                            Rectangle().fill(theme.inkFaint.opacity(0.6)).frame(width: 0.7, height: 4)
                        }
                    }.padding(.horizontal, 9)
                    Circle().fill(theme.paper).overlay(Circle().strokeBorder(theme.accent, lineWidth: 1.3))
                        .overlay(Circle().fill(theme.accent).frame(width: 4, height: 4))
                        .frame(width: 18, height: 18).offset(x: width * fraction)
                }
                .environment(\.layoutDirection, .leftToRight)
                .frame(height: 44).contentShape(.rect)
                .gesture(DragGesture(minimumDistance: 0).onChanged { gesture in
                    let position = min(1, max(0, (gesture.location.x - 9) / width))
                    set(range.lowerBound + (direction == .rightToLeft ? 1 - position : position) * (range.upperBound - range.lowerBound))
                })
            }.frame(height: 44)
            Text(verbatim: text).font(InkFont.hand(18)).monospacedDigit().foregroundStyle(theme.ink).frame(width: 48, alignment: .trailing)
        }
        .accessibilityElement(children: .ignore).accessibilityLabel(title).accessibilityValue(text)
        .accessibilityAdjustableAction { change in
            switch change { case .increment: set(value + step); case .decrement: set(value - step); @unknown default: break }
        }
    }
}
