import Catalog
import Engine
import Foundation
import Observation

/// An album of recipes made on screen. A variant shares its primary drink's
/// stamp. There are no consumption counts, dates, streaks or user-entered names.
@MainActor @Observable final class CoastPassport {
    struct Mark: Codable, Equatable, Identifiable {
        let id: String
        let recipe: String
        let byHand: Bool
    }

    nonisolated static let key = "coast.practice.v1"
    private static let edition = Catalog.shared.drinks.sorted(by: MenuBuilder.familiarFirst)
    static var size: Int { edition.count }
    private let defaults: UserDefaults
    private(set) var marks: [Mark] = []
    private(set) var seen: Set<String> = []

    /// Six postcards at most. The journal is the only persisted copy. Project
    /// it once on launch and after a catalog edit, never while paging at home.
    private(set) var replies: [String: CoastCup] = [:]
    var nextLetter: CoastLetter? { CoastLetter.all.first { replies[$0.id] == nil } }

    /// The maker's own glass and the way back through it, until the app is closed. Only the glass itself is written down.
    @ObservationIgnored var freestyle: (draft: CoastSession.Draft, history: [CoastSession.Draft])?

    func readLetters(in catalog: Catalog) {
        replies = CoastSession.Journal.read(from: defaults).validReplies(in: catalog)
    }

    func keep(_ cup: CoastCup, for letter: CoastLetter) {
        replies[letter.id] = cup
    }

    init(defaults: UserDefaults = L10n.defaults) {
        self.defaults = defaults
        guard let data = defaults.data(forKey: Self.key), data.count <= 65_536,
              let read = try? PropertyListDecoder().decode([Mark].self, from: data) else { return }
        for mark in read.prefix(Self.size) {
            guard Catalog.shared.recipe(mark.recipe)?.cocktailID == mark.id,
                  seen.insert(mark.id).inserted else { continue }
            marks.append(mark)
        }
    }

    func clear() {
        marks = []
        seen = []
        replies = [:]
        freestyle = nil
        defaults.removeObject(forKey: Self.key)
    }

    @discardableResult
    func record(_ recipeID: String, byHand: Bool) -> Bool {
        guard let recipe = Catalog.shared.recipe(recipeID) else { return false }
        let id = recipe.cocktailID
        var hand = byHand
        if let index = marks.firstIndex(where: { $0.id == id }) {
            let previous = marks.remove(at: index)
            hand = hand || previous.byHand
        }
        let isNew = seen.insert(id).inserted
        marks.insert(Mark(id: id, recipe: recipeID, byHand: hand), at: 0)
        if let data = try? PropertyListEncoder().encode(marks) { defaults.set(data, forKey: Self.key) }
        return isNew
    }

    /// One bounded scan when a serving earns a stamp. The user's own catalog,
    /// cabinet and journal never enter this list. Prefer close cousins using
    /// ingredients and techniques that are already on the counter.
    func suggestion(after recipeID: String?) -> Recipe? {
        let previous = recipeID.flatMap(Catalog.shared.recipe)
        let ids = Set(previous?.items.map(\.ingredient) ?? [])
        var best: Recipe?
        var high = Int.min
        for recipe in Self.edition {
            guard !seen.contains(recipe.cocktailID), recipe.cocktailID != previous?.cocktailID,
                  previous?.isNonAlcoholic != true || recipe.isNonAlcoholic else { continue }
            let common = recipe.items.count { ids.contains($0.ingredient) }
            let score = 5 * common - 2 * (recipe.items.count - common)
                + (previous?.base == recipe.base && recipe.base != nil ? 4 : 0)
                + (previous?.method == recipe.method ? 2 : 0)
                + (Catalog.famousRank(of: recipe.cocktailID) == nil ? 0 : 4) - recipe.difficulty
            if score > high {
                high = score
                best = recipe
            }
        }
        return best
    }
}
