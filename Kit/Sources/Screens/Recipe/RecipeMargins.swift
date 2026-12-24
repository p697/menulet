import Catalog
import Engine
import Ink
import SwiftUI

/// Ingredient studies in the spare paper either side of the glass.
/// They follow the same serving count and scroll targets as the ingredient list.
struct RecipeMargins: View {
    let lines: [LineMatch]
    let catalog: Catalog
    let servings: Int
    let point: (Int) -> Void
    @Environment(\.inkTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.layoutDirection) private var direction

    struct Note: Identifiable, Sendable {
        let id: Int
        let ingredient: Ingredient
        let key: String
        let amount: Amount
    }

    nonisolated static func notes(_ lines: [LineMatch], in catalog: Catalog) -> [Note] {
        var result = [Note]()
        let limit = lines.count == 3 ? 3 : 2
        for (index, line) in lines.prefix(12).enumerated() {
            let item = line.item
            guard !item.optional,
                  let ingredient = catalog[item.ingredient],
                  let key = CoastArt.ingredient(item.ingredient, in: catalog),
                  !result.contains(where: { $0.key == key }) else { continue }
            result.append(Note(id: index, ingredient: ingredient, key: key, amount: item.amount))
            if result.count == limit { break }
        }
        return result
    }

    var body: some View {
        let notes = Self.notes(lines, in: catalog)
        GeometryReader { proxy in
            let width = min(proxy.size.width, 510)
            let height = proxy.size.height
            let side = min(98, (width - min(height * 0.65, width * 0.54)) * 0.45)
            if side >= 63, height >= 178 {
                HStack {
                    let paired = notes.count == 3 && height >= 185 && typeSize <= .large
                    if let first = notes.first {
                        study(first, width: side, upper: true, small: false).offset(y: paired ? 0 : -24)
                    }
                    Spacer(minLength: 0)
                    if paired {
                        VStack(spacing: 4) {
                            study(notes[1], width: side, upper: false, small: true)
                            study(notes[2], width: side, upper: false, small: true)
                        }
                    } else if notes.count >= 2 {
                        study(notes[1], width: side, upper: false, small: false).offset(y: 24)
                    }
                }
                .frame(width: width, height: height)
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func study(_ note: Note, width: CGFloat, upper: Bool, small: Bool) -> some View {
        let written = note.amount.unit == .topUp
            ? "≈ " + Serving.volume(note.amount.value * Double(servings))
            : Serving.text(for: note.amount, servings: servings)
        let latin = written.hasSuffix(" ml") || written.hasSuffix(" oz")
        let leading = upper == (direction == .leftToRight)
        return Button { point(note.id) } label: {
            VStack(spacing: 1) {
                FolioPlate(note.key)
                    .frame(width: small ? 38 : 47, height: small ? 39 : 52)
                    .rotationEffect(.degrees(leading ? -8 : 7))
                Text(verbatim: note.ingredient.name)
                    .font(InkFont.item(13.5))
                    .foregroundStyle(theme.inkSoft)
                    .lineLimit(small ? 1 : 2).minimumScaleFactor(0.78)
                // The handwriting leans past its own width, which would cut off its last stroke: a space gives it room.
                Text(verbatim: latin ? " \(Text.readableVolumes(in: written)) " : Text.readableVolumes(in: written))
                    .font(latin ? InkFont.hand(small ? 18 : 20) : InkFont.item(14))
                    .foregroundStyle(theme.accent)
                    .lineLimit(1).minimumScaleFactor(0.8)
                    .rotationEffect(.degrees(leading ? -4 : 3))
            }
            .frame(width: width)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: note.ingredient.name))
        .accessibilityValue(Text(verbatim: Serving.text(for: note.amount, servings: servings, spoken: true)))
        .accessibilityIdentifier("recipe.margin.\(note.id)")
    }
}
