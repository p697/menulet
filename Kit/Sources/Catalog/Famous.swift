import Foundation

extension Catalog {
    /// About forty classics most American drinkers order by name, best known first (`famous.json`). Lets a menu lead
    /// with a drink people recognise; it says nothing about the recipes, and personal drinks are never in it.
    public static let famous: [String] = {
        guard let url = Bundle.module.url(forResource: "famous", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([String].self, from: data)) ?? []
    }()

    private static let famousRanks = Dictionary(famous.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })

    /// Where a drink stands in `famous` (0 is the best known), or nil for the rest of the menu.
    public static func famousRank(of cocktailID: String) -> Int? { famousRanks[cocktailID] }
}
