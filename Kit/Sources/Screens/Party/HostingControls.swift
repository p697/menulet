import Catalog
import Engine
import Ink
import SwiftUI

struct HostingNumberStepper: View {
    let title: String
    @Binding var value: Int
    let range: ClosedRange<Int>
    @Environment(\.inkTheme) private var theme

    var body: some View {
        HStack(spacing: 14) {
            Text(title).font(InkFont.item(18)).foregroundStyle(theme.ink).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            Button { value = max(range.lowerBound, value - 1) } label: { Image(systemName: "minus").frame(width: 44, height: 44) }
                .disabled(value <= range.lowerBound)
            Text(value, format: .number.locale(L10n.locale)).font(InkFont.hand(26)).monospacedDigit().handRoom()
            Button { value = min(range.upperBound, value + 1) } label: { Image(systemName: "plus").frame(width: 44, height: 44) }
                .disabled(value >= range.upperBound)
        }
        .buttonStyle(.plain)
        .foregroundStyle(theme.ink)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(value.formatted(.number.locale(L10n.locale)))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: value = min(range.upperBound, value + 1)
            case .decrement: value = max(range.lowerBound, value - 1)
            @unknown default: break
            }
        }
    }
}

public enum HostingText {
    /// The same quantity feeds the prep note and the persisted shopping reason.
    public static func quantity(_ line: PartyPrep.Line) -> ShoppingReason.PartyAmount {
        line.grams.map(ShoppingReason.PartyAmount.grams) ?? .ingredient(line.amount)
    }

    public static func amount(_ line: PartyPrep.Line) -> String { quantity(line).text }

    public static func ice(_ plan: PartyPrep.Plan) -> String {
        ShoppingReason.PartyAmount.ice(kilograms: plan.iceKG, pounds: plan.icePounds).text
    }
}
