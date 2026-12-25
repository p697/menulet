import Catalog
import SwiftUI

// Pen marks and small round actions that grew out of the cabinet but suit any page.

/// A quick pen arrow pointing right: "this becomes that".
public struct HandArrow: View {
    @Environment(\.inkTheme) private var theme

    public init() {}

    public var body: some View {
        InkLine(pen: Pen(width: 1.3, wobble: 0.35, wavelength: 30, taper: 5, overshoot: 0.6, pressure: 0.2), seed: 71, color: theme.inkSoft) { rect in
            var path = Path()
            path.move(to: CGPoint(x: rect.minX, y: rect.midY + 1.5))
            path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.midY), control: CGPoint(x: rect.midX, y: rect.midY - 3.5))
            path.move(to: CGPoint(x: rect.maxX - 7, y: rect.midY - 5))
            path.addLine(to: CGPoint(x: rect.maxX + 0.5, y: rect.midY))
            path.addLine(to: CGPoint(x: rect.maxX - 6, y: rect.midY + 5.5))
            return path
        }
    }
}

/// A quick pen line through a word: crossed off a list. Draws one stroke across the middle,
/// so give the word `.lineLimit(1)`.
public struct HandStrike: View {
    var progress: CGFloat
    @Environment(\.inkTheme) private var theme

    public init(progress: CGFloat = 1) { self.progress = progress }

    public var body: some View {
        InkLine(pen: Pen(width: 1.7, wobble: 0.5, wavelength: 40, taper: 6, overshoot: 1.5, pressure: 0.25), seed: 23,
                color: theme.ink.opacity(0.85), progress: progress) { rect in
            var path = Path()
            path.move(to: CGPoint(x: rect.minX, y: rect.midY + 1.5))
            path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.midY - 0.5), control: CGPoint(x: rect.midX, y: rect.midY + 3))
            return path
        }
    }
}

/// A pen circle that gets ticked: a checkbox for "bought it", "running low" and the like.
public struct TickCircle: View {
    let isOn: Bool
    var tint: Color?
    @Environment(\.inkTheme) private var theme

    public static let size: CGFloat = 24

    /// - Parameter tint: colour of the ring and tick once on; ink by default.
    public init(isOn: Bool, tint: Color? = nil) {
        self.isOn = isOn
        self.tint = tint
    }

    public var body: some View {
        ZStack {
            HandRing(color: (isOn ? tint : nil) ?? theme.ink.opacity(0.6))
            HandCheck(color: tint ?? theme.ink, progress: isOn ? 1 : 0)
                .padding(5)
                .offset(x: 1, y: -1)
        }
        .frame(width: Self.size, height: Self.size)
        .accessibilityHidden(true)
    }
}

/// An SF Symbol inside a pen ring: the look of a small round action beside a row.
/// 36-point ring in a 44-point frame; use `RingIconButton` unless a larger button already wraps it.
public struct RingIcon: View {
    let systemImage: String
    @Environment(\.inkTheme) private var theme

    public init(_ systemImage: String) { self.systemImage = systemImage }

    public var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: 15, weight: .regular))
            .foregroundStyle(theme.ink)
            .frame(width: 36, height: 36)
            .background(HandRing(color: theme.ink.opacity(0.6)))
            .frame(width: 44, height: 44)
            .contentShape(.rect)
            .accessibilityHidden(true)
    }
}

/// A small round action beside a row: add, add to the list. The ring's edge sits 4 points inside the frame.
public struct RingIconButton: View {
    let label: String
    let systemImage: String
    let action: () -> Void

    public init(_ label: String, systemImage: String, action: @escaping () -> Void) {
        self.label = label
        self.systemImage = systemImage
        self.action = action
    }

    public var body: some View {
        Button(action: action) { RingIcon(systemImage) }
            .buttonStyle(.plain)
            .accessibilityLabel(label)
    }
}

/// Puts an ingredient on the shopping list: a cart in a pen ring, then "✓ 已在清单" once it is there.
public struct ShoppingListButton: View {
    let name: String
    let isOnList: Bool
    /// In a column of its own beside a list of amounts: the symbol alone, `column` wide in either state.
    let compact: Bool
    let add: () -> Void
    public static let column: CGFloat = 34
    @Environment(\.inkTheme) private var theme

    public init(name: String, isOnList: Bool, compact: Bool = false, add: @escaping () -> Void) {
        self.name = name
        self.isOnList = isOnList
        self.compact = compact
        self.add = add
    }

    public init(ingredient: Ingredient, isOnList: Bool, compact: Bool = false, add: @escaping (Ingredient) -> Void) {
        self.init(name: ingredient.name, isOnList: isOnList, compact: compact) { add(ingredient) }
    }

    public var body: some View {
        if compact, isOnList {
            // A cart rather than a tick: the row has its own mark for what is at home.
            Image(systemName: "cart.fill").font(.system(size: 14, weight: .light)).foregroundStyle(theme.inkSoft.opacity(0.75))
                .frame(width: Self.column, height: 44)
                .accessibilityElement(children: .ignore).accessibilityLabel(L10n.tr("已在清单"))
        } else if compact {
            Button(action: add) {
                Image(systemName: "cart.badge.plus").font(.system(size: 15, weight: .light)).foregroundStyle(theme.inkSoft.opacity(0.75))
                    .frame(width: Self.column, height: 44).contentShape(.rect.inset(by: -5))
            }
            .buttonStyle(.plain).accessibilityLabel(L10n.tr("把{0}加入购物清单", name))
        } else if isOnList {
            OnListMark()
        } else {
            RingIconButton(L10n.tr("把{0}加入购物清单", name), systemImage: "cart.badge.plus", action: add)
        }
    }
}

/// "✓ 已在清单": the quiet state of anything that adds to the shopping list.
public struct OnListMark: View {
    @Environment(\.inkTheme) private var theme

    public init() {}

    public var body: some View {
        HStack(spacing: 6) {
            HandCheck(color: theme.inkSoft).frame(width: 13, height: 13)
            Text(L10n.tr("已在清单"))
        }
        .font(InkFont.item(15))
        .foregroundStyle(theme.inkSoft)
        .frame(minHeight: 44)
        .accessibilityElement(children: .combine)
    }
}
