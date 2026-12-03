import Foundation
import Testing
@testable import Catalog

@Suite struct RecipeCodingTests {
    private static func json(nonAlcoholic: String?) -> Data {
        let flag = nonAlcoholic.map { #", "nonAlcoholic": \#($0)"# } ?? ""
        return Data(#"""
        {"id": "x", "name": "x", "nameEn": "x", "tagline": "", "items": [], "method": "build", "glass": "highball",
         "ice": "cubes", "steps": ["x"], "flavors": ["refreshing"], "look": {"colors": ["#FFFFFF"]}, "source": "classic"\#(flag)}
        """#.utf8)
    }

    @Test func alcoholFreeMarkRoundTripsAndIsWrittenOnlyWhenSet() throws {
        let marked = try JSONDecoder().decode(Recipe.self, from: Self.json(nonAlcoholic: "true"))
        #expect(marked.isNonAlcoholic)
        let reencoded = try JSONDecoder().decode(Recipe.self, from: JSONEncoder().encode(marked))
        #expect(reencoded.isNonAlcoholic)

        for flag in [nil, "false"] {
            let plain = try JSONDecoder().decode(Recipe.self, from: Self.json(nonAlcoholic: flag))
            #expect(!plain.isNonAlcoholic)
            // Recipes without the mark encode exactly as before it existed.
            let object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(plain)) as? [String: Any]
            #expect(object?["nonAlcoholic"] == nil)
        }
    }
}
