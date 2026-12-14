import Catalog
import Foundation
import Testing
@testable import Screens

struct RecipeShelfTests {
    private let shelf = RecipeShelf.edition

    @Test func publishedVersions() {
        let all = shelf.select(.init(), family: nil, includingZero: true)
        #expect(all.count == Catalog.shared.drinks.count)
        #expect(shelf.select(.init(), family: nil, includingZero: false).allSatisfy { !$0.isNonAlcoholic })
        let zero = shelf.select(.init(band: .zero), family: nil, includingZero: false)
        #expect(!zero.isEmpty && zero.allSatisfy(\.isNonAlcoholic))
        let filtered = shelf.select(.init(flavor: .fizzy, method: .build, beginner: true), family: .gin, includingZero: true)
        #expect(filtered.contains { $0.id == "gin_tonic" })
        #expect(filtered.allSatisfy { $0.flavors.contains(.fizzy) && $0.method == .build && $0.difficulty == 1 })
    }

    @Test func matching() {
        #expect(shelf.match([]).near.isEmpty)
        let result = shelf.match(["gin", "tonic_water"])
        #expect(result.ready.contains { $0.id == "gin_tonic" })
        #expect(Set(result.ready.map(\.cocktailID)).isDisjoint(with: result.near.map(\.cocktailID)))
        #expect(!result.near.isEmpty)
        #expect(result.near.allSatisfy { result.missing[$0.id] != nil })
        #expect(Set(RecipeShelf.quick).isSubset(of: shelf.ingredients))
    }

    /// Export only native classifications. The web build reads names, artwork,
    /// method, difficulty and ingredient IDs directly from the published catalog.
    @Test func sharedEdition() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("../../../shared/edition.json").standardizedFileURL
        let values = Dictionary(uniqueKeysWithValues: shelf.rows.map {
            ($0.recipe.id, [$0.family.rawValue, $0.band?.rawValue ?? "unknown"])
        })
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        func json<T: Encodable>(_ input: T) throws -> String {
            String(decoding: try encoder.encode(input), as: UTF8.self)
        }
        let lines = try values.keys.sorted().map { "    \"\($0)\": \(try json(values[$0]))" }
        let expected = """
        {
          "prelude": \(try json(RecipeShelf.prelude)),
          "quick": \(try json(RecipeShelf.quick)),
          "light": \(try json(RecipeShelf.light)),
          "captions": \(try json(Recipe.studioCaptions)),
          "recipes": {
        \(lines.joined(separator: ",\n"))
          }
        }

        """
        if ProcessInfo.processInfo.environment["UPDATE_EDITION"] == "1" {
            try expected.write(to: url, atomically: true, encoding: .utf8)
        }
        #expect(try String(contentsOf: url, encoding: .utf8) == expected)
    }
}
