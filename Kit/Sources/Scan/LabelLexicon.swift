import Foundation

/// Label wording that says a drink's name, though printed, is not what is in the bottle.
enum LabelLexicon {
    /// Openers of lines listing what went into the drink or what it may contain: "配料：水、果葡糖浆…", "Contains milk".
    private static let listOpeners = folded([
        "配料", "原料", "原辅料", "含有", "过敏", "致敏",
        "ingredients", "ingredient", "contains", "may contain", "allergens", "allergen",
    ])

    /// Marks at the end of a line whose list runs on to the next one: "配料：水、果葡糖浆、".
    private static let listSeparators: Set<Character> = ["、", ",", "，", ";", "；"]

    /// Phrases that use a drink's name for something else: cognac crus, a nutrient.
    private static let phrases = folded(["fine champagne", "grande champagne", "petite champagne", "香槟区", "蛋白质"])

    /// Words that, right after a drink's name, turn it into a description of a cask, a flavour or something else:
    /// "BOURBON CASK", "Bourbon Vanilla", "PORT of Shanghai", "雪莉桶", "可乐味".
    private static let describingFollowers = folded([
        "cask", "casks", "barrel", "barrels", "wood", "finish", "vanilla", "of", "桶", "味", "风味",
    ])

    static func opensList(_ line: FoldedText) -> Bool {
        listOpeners.contains { line.ranges(of: $0).first?.lowerBound == 0 }
    }

    /// Whether a list on `line`, as read, carries on to the line after it.
    static func runsOn(_ line: String) -> Bool {
        line.trimmingCharacters(in: .whitespaces).last.map(listSeparators.contains) ?? false
    }

    /// Whether the name read at `range` describes something other than the drink.
    static func describesSomethingElse(_ range: Range<Int>, in line: FoldedText) -> Bool {
        phrases.contains { line.ranges(of: $0).contains { $0.covers(range) } }
            || describingFollowers.contains { line.ranges(of: $0).contains { $0.lowerBound == range.upperBound } }
    }

    private static func folded(_ phrases: [String]) -> [FoldedText] { phrases.map(FoldedText.init) }
}
