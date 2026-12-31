import Catalog
import Foundation

public extension DrinkMenu.PosterStyle {
    /// Recommended drinks per page; explicit page counts and long images may exceed this.
    var capacity: Int {
        switch self {
        case .dusk, .swatch, .poem: 7
        case .group, .cut, .light, .window, .lily, .dots, .woodcut, .crayon, .memphis, .tower, .mobile, .impasto, .field, .shape, .curtain: 6
        case .signature: 5
        case .signatureList: 4
        case .handwritten: 8
        case .gilded, .engraving, .ledger, .night: 9
        case .cellar: 6
        case .list: 8
        }
    }

}

public extension DrinkMenu {
    /// Every output mode uses the same ordered partition for preview, editing and export.
    /// Pages balance estimated visual weight, not just count. No recipe can be lost, copied or reordered.
    func artworkPages(in catalog: Catalog) -> [[Drink]] {
        guard !drinks.isEmpty else { return [] }
        if designOptions.longImage || designOptions.month != nil { return [drinks] }
        let count = min(drinks.count, max(1, designOptions.pageCount ?? recommendedPageCount))
        guard count > 1 else { return [drinks] }
        let weights = drinks.map { artworkWeight($0, in: catalog) }
        let boundaries = MenuPagination.boundaries(weights: weights, pages: count)
        return zip(boundaries, boundaries.dropFirst()).map { Array(drinks[$0..<$1]) }
    }

    var recommendedPageCount: Int {
        designOptions.month != nil ? 1 : max(1, (drinks.count + selectedPosterStyle.capacity - 1) / selectedPosterStyle.capacity)
    }

    private func artworkWeight(_ drink: Drink, in catalog: Catalog) -> Double {
        let copy = designOptions.text[drink.id.uuidString]
        let name = copy?.name ?? drink.snapshot.recipe.name
        let note = showsDescriptions ? (copy?.note ?? drink.snapshot.recipe.tagline) : ""
        // Count line equivalents, allowing both wide CJK glyphs and narrower Latin letters.
        func lines(_ value: String, width: Double) -> Double {
            let units = value.unicodeScalars.reduce(0.0) { $0 + ($1.properties.isIdeographic ? 1 : 0.55) }
            return ceil(units / width)
        }
        let words = lines(note, width: 20) + (showsMeasures ? lines(drink.composition(in: catalog, measures: true), width: 25) : 0)
        return 8 + lines(name, width: 14) + words * designOptions.textScale
    }

    func artworkStickers(in catalog: Catalog) -> [MenuDesign.Sticker] {
        let pages = artworkPages(in: catalog)
        guard !pages.isEmpty else { return [] }
        if let manual = designOptions.stickers {
            // Changing template retains every manual sticker; overflow pages move to the final page.
            return manual.filter { MenuStickerAsset(rawValue: $0.asset) != nil }.map {
                var copy = $0; copy.page = min(copy.page, pages.count - 1); return copy
            }
        }
        return []

    }
}

public enum MenuStickerMatcher {
    /// Match actual ingredients (including snapshot-only custom ingredients), never recipe titles or substitutes.
    public static func ranked(for drinks: [DrinkMenu.Drink], catalog: Catalog) -> [MenuStickerAsset] {
        var scores: [MenuStickerAsset: Int] = [:]
        for drink in drinks {
            let resolved = drink.snapshot.catalog(merging: catalog)
            var matches = Set<MenuStickerAsset>()
            let garnishes = drink.snapshot.recipe.garnish.map { $0.rawValue.lowercased() }
            for (asset, terms) in terms where garnishes.contains(where: { garnish in terms.contains(where: { garnish.contains($0) }) }) {
                matches.insert(asset)
            }
            for item in drink.snapshot.recipe.items {
                for id in resolved.lineage(of: item.ingredient) {
                    let ingredient = resolved[id]
                    let words = ([id.rawValue] + (ingredient?.searchNames ?? [])).joined(separator: " ").lowercased()
                    for (asset, terms) in terms where terms.contains(where: { words.contains($0) }) {
                        // 青柠檬 should not accidentally match the generic Chinese 柠檬 rule.
                        if asset == .lemon && (words.contains("青柠") || words.contains("lime")) && !words.contains("lemon") { continue }
                        matches.insert(asset)
                    }
                }
            }
            for asset in matches { scores[asset, default: 0] += 1 }
        }
        return scores.keys.sorted {
            if scores[$0] != scores[$1] { return scores[$0, default: 0] > scores[$1, default: 0] }
            return $0.rawValue < $1.rawValue
        }
    }
    private static let terms: [(MenuStickerAsset, [String])] = [
        (.lime, ["lime", "青柠", "青檸"]), (.lemon, ["lemon", "柠檬", "檸檬"]),
        (.orange, ["orange", "橙", "triple_sec", "curacao"]), (.grapefruit, ["grapefruit", "西柚", "葡萄柚"]),
        (.mint, ["mint", "menthe", "薄荷"]), (.olive, ["olive", "橄榄", "橄欖"]),
        (.salt, ["salt", "saline", "盐", "鹽"]), (.cherry, ["cherry", "cherries", "樱桃", "櫻桃"]),
        (.pineapple, ["pineapple", "菠萝", "鳳梨", "凤梨"]), (.rosemary, ["rosemary", "迷迭香"]),
        (.cinnamon, ["cinnamon", "肉桂", "桂皮"]), (.coffee, ["coffee", "espresso", "咖啡"])
    ]
}
