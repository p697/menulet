import Catalog
import Foundation

/// What a list holds: a cabinet read off another app's screenshots, or a list pasted in.
public struct ListReading: Sendable, Equatable {
    /// One per thing, in the order the list gives them. Not confident (`isConfident`) when only a category was read from
    /// a line that says more than its name ("Hometown Craft Vodka", "BACARDÍ"): for the user to check.
    public var matches: [LabelMatch]
    /// Lines that read like an item but name nothing in the catalog, as written, each once.
    public var unread: [String]

    public init(matches: [LabelMatch] = [], unread: [String] = []) {
        self.matches = matches
        self.unread = unread
    }
}

extension LabelMatcher {
    /// Recipe lines have already had amounts removed. Keep every line, including duplicates, and do not apply the
    /// cabinet importer’s headings, nearby-caption suppression or drink-name filter.
    public func matchRecipeIngredients(_ lines: [String]) -> [[LabelMatch]] {
        let words = ListWords(catalog: catalog)
        return lines.map { ingredientMatches($0, words: words) }
    }

    private func ingredientMatches(_ item: String, words: ListWords) -> [LabelMatch] {
        let text = FoldedText(item)
        let named = words.ingredient(named: text)
        let found = match([item])
        if found.isEmpty, let named {
            return [LabelMatch(ingredient: named, product: nil, evidence: item, score: 1)]
        }
        let isName = named != nil || words.isBrand(text)
        return found.map { isName ? LabelMatch(ingredient: $0.ingredient, product: $0.product, evidence: $0.evidence,
                                             score: max($0.score, 0.6)) : $0 }
    }

    /// Reads `lines` as a list, one thing to a line: another app's cabinet, screenshot after screenshot in screen order,
    /// or a pasted list.
    ///
    /// Unlike a label:
    /// - each line stands alone. Nothing opens a list of ingredients, and two lines naming one category are two readings
    ///   of one thing, not a bottle's front and back;
    /// - a line that is just a name counts whatever it names, fruit, herbs and pantry staples too ("Limes", "Fresh Mint");
    /// - the app's own words around the list are left out: titles and buttons ("My Bar", "Edit"), counts and the clock
    ///   ("43 items", "9:41"), sentences, and drink names (suggestions such as "Gin Basil Smash");
    /// - a line that is just a category, right above or below a bottle of it, is that bottle's caption or section heading
    ///   ("Hendrick's" over "Gin"), as is a broader category next to a narrower one ("Whiskey" over "Bourbon");
    /// - overlapping screenshots repeat lines: each product comes back once, and a category without a product once, and
    ///   only when no product of it was read.
    public func matchList(_ lines: [String]) -> ListReading {
        let words = ListWords(catalog: catalog)
        let items = lines.map(Self.itemText)
        var rows: [[LabelMatch]] = []
        var unread: [String] = []
        var unreadKeys = Set<String>()
        for (item, text) in zip(items, FoldedText.fold(items)) where !text.characters.isEmpty {
            if words.isNoise(text), !words.isOwnName(text) { continue }
            let found = ingredientMatches(item, words: words)
            if found.isEmpty {
                if unreadKeys.insert(String(text.characters)).inserted { unread.append(item) }
            } else {
                rows.append(found)
            }
        }
        return ListReading(matches: distinct(withoutCaptions(rows)), unread: unread)
    }

    /// The line without list marks: bullets, check boxes and numbers in front, a count behind ("• Limes ×3").
    static func itemText(_ line: String) -> String {
        var text = line.trimmingCharacters(in: .whitespacesAndNewlines)
        for pattern in [#"^(?:[•·\-–—*+○●◦▪☐☑☒✓✔✗✘›>]|\d{1,3}[.)、:]|\(\d{1,3}\))\s*"#, #"\s*(?:[x×]\s?\d{1,3}|\(\d{1,3}\))$"#] {
            text = text.replacingOccurrences(of: pattern, with: "", options: .regularExpression)
        }
        return text.trimmingCharacters(in: .whitespaces)
    }

    /// Drops the category readings that caption or head a line next to them: a product of the same, a related or a
    /// like-named ingredient ("Rum" under Sailor Jerry, a spiced rum), or a category more specific than it.
    private func withoutCaptions(_ rows: [[LabelMatch]]) -> [LabelMatch] {
        rows.indices.flatMap { i in
            let neighbours = [i - 1, i + 1].filter(rows.indices.contains).flatMap { rows[$0] }
            return rows[i].filter { match in
                match.product != nil || !match.isConfident || !neighbours.contains { other in
                    other.product != nil ? related(other.ingredient, match.ingredient) || namedAlike(other.ingredient, match.ingredient)
                        : other.ingredient != match.ingredient && catalog.lineage(of: other.ingredient).contains(match.ingredient)
                }
            }
        }
    }

    /// Whether `ingredient`'s English name has every word of `category`'s: "Spiced Rum" and "Rum".
    private func namedAlike(_ ingredient: IngredientID, _ category: IngredientID) -> Bool {
        let words = { (id: IngredientID) in Set(FoldedText(catalog[id]?.nameEn ?? "").words) }
        let named = words(category)
        return !named.isEmpty && words(ingredient).isSuperset(of: named)
    }

    /// Each product once, and each category without a product once, unless a product of it was read.
    private func distinct(_ matches: [LabelMatch]) -> [LabelMatch] {
        let branded = Set(matches.filter { $0.product != nil }.map(\.ingredient))
        var products = Set<String>(), categories = Set<IngredientID>()
        return matches.filter { match in
            if let product = match.product { return products.insert(product.id).inserted }
            return !branded.contains(match.ingredient) && categories.insert(match.ingredient).inserted
        }
    }

    private func related(_ a: IngredientID, _ b: IngredientID) -> Bool {
        catalog.lineage(of: a).contains(b) || catalog.lineage(of: b).contains(a)
    }
}

/// The words a list is read with: every ingredient's names, and what around a list is not an item.
private struct ListWords {
    /// Ingredients by a name or alias, run together; a word shared by several is no name at all.
    private var names: [String: IngredientID?] = [:]
    /// Each ingredient's Chinese and English name: these count even where they sound like the app's own words ("Beer").
    /// A translated name may be a generic word ("Syrup") and does not.
    private let ownNames: Set<String>
    private let brands: Set<String>
    private let drinks: Set<String>
    /// Titles, buttons, tabs and section headings, whole ("My Bar") or word by word ("Home Cocktails My Bar Shopping").
    /// Chinese words are written as one string, so the app's copy checks never take them for its own words.
    private static let interface = [
        "my bar", "home bar", "my cabinet", "my shelf", "my ingredients", "ingredient", "inventory", "my bottles", "items",
        "my collection", "library", "edit", "done", "save", "search", "add", "add ingredients", "add bottle", "cancel",
        "back", "close", "settings", "home", "menu", "cocktails", "drinks", "recipes", "favorites", "favourites",
        "shopping list", "all", "filters", "sort", "select", "selected", "more", "browse", "explore", "discover", "profile",
        "account", "share", "import", "export", "today", "tonight", "for you", "new", "popular", "see all", "show all",
        "view all", "clear", "remove", "delete", "tap to add", "you can make", "missing", "in stock", "out of stock",
        "running low", "owned", "need", "buy", "next", "pro", "upgrade", "premium", "subscribe", "sign in",
        "spirits", "spirit", "liqueurs", "liqueur", "cordials", "mixers", "mixer", "bitters", "bitter", "juices", "juice",
        "syrups", "syrup", "garnishes", "garnish", "fresh", "produce", "dairy", "other", "others", "fruits", "fruit",
        "wines", "wine", "vermouth", "aperitif", "sodas", "pantry", "fridge", "essentials", "basics", "beer & wine",
        "tools", "glassware", "lte", "am", "pm",
    ] + """
        我的酒柜 酒柜 我的吧台 吧台 我的材料 材料 库存 编辑 完成 保存 搜索 添加 取消 返回 关闭 设置 首页 主页 酒单 鸡尾酒 配方 收藏
        购物清单 全部 筛选 排序 选择 更多 发现 我的 分享 导入 导出 今天 基酒 烈酒 利口酒 调和饮料 果汁 装饰 其他 其它 水果 葡萄酒
        汽水 厨房 冰箱 工具 杯具 能调 可调 缺少 快用完 已有
        """.split(whereSeparator: \.isWhitespace).map(String.init)
    private static let interfaceWords = Set(FoldedText.fold(interface).flatMap(\.words))
    /// Words that only say how many of something there are: "43 items", "共 41 样", "You can make 23 cocktails".
    private static let counting = keys([
        "item", "items", "ingredient", "ingredients", "bottle", "bottles", "cocktail", "cocktails", "drink", "drinks", "recipe",
        "recipes", "can", "make", "you", "available", "total", "in", "my", "bar", "of", "selected", "missing", "need", "owned",
        "result", "results", "found", "x",
    ] + "样 瓶 杯 款 种 个 项 共 能调 可调 已选 缺".split(separator: " ").map(String.init))
    /// Said of what is in a bottle or bowl, not which thing it is: "Fresh Mint", "Mint leaves".
    private static let describing: Set<String> = ["fresh", "organic", "homemade", "house", "whole", "bottled", "leaves", "leaf", "sprigs"]

    init(catalog: Catalog) {
        let ingredients = catalog.ingredients.values.sorted { $0.id < $1.id }
        let sources = ingredients.flatMap { ingredient in ingredient.searchNames.map { ($0, ingredient.id) } }
        for (text, (_, id)) in zip(FoldedText.fold(sources.map(\.0)), sources) where text.length >= 2 {
            let key = String(text.characters)
            if let existing = names[key] {
                if existing != id { names[key] = .some(nil) }
            } else {
                names[key] = id
            }
        }
        ownNames = Set(FoldedText.fold(ingredients.flatMap { [$0.canonicalName, $0.nameEn] }).map { String($0.characters) })
        brands = Set(FoldedText.fold(catalog.products.flatMap { [$0.brand, $0.canonicalBrand, $0.brandEn] }).map { String($0.characters) })
        let recipes = catalog.recipes.filter { !$0.isPersonal }
        drinks = Set(FoldedText.fold(recipes.flatMap { [$0.name, $0.canonicalName, $0.nameEn] }).map { String($0.characters) })
    }

    /// The ingredient `text` is the name of, allowing a plural and words such as "fresh" ("Limes", "Fresh Mint").
    func ingredient(named text: FoldedText) -> IngredientID? {
        var words = text.words.filter { !Self.describing.contains($0) }
        if words.isEmpty { words = text.words }
        let joined = words.joined()
        var keys = [String(text.characters), joined]
        if let last = words.last, !FoldedText.isCJK(last.first ?? " ") {
            let stem = words.dropLast().joined()
            for (ending, replacement) in [("ies", "y"), ("es", ""), ("s", "")] where last.count > ending.count + 2 && last.hasSuffix(ending) {
                keys.append(stem + last.dropLast(ending.count) + replacement)
            }
        }
        for key in keys { if let found = names[key] { return found } }
        return nil
    }

    func isOwnName(_ text: FoldedText) -> Bool { ownNames.contains(String(text.characters)) }

    func isBrand(_ text: FoldedText) -> Bool { brands.contains(String(text.characters)) }

    /// The app's own words, counts, the clock, sentences and drink names.
    func isNoise(_ text: FoldedText) -> Bool {
        let key = String(text.characters)
        if !key.contains(where: \.isLetter) || drinks.contains(key) || text.words.allSatisfy(Self.interfaceWords.contains) { return true }
        let latin = text.words.filter { !FoldedText.isCJK($0.first ?? " ") }
        if latin.count > 7 || key.count(where: FoldedText.isCJK) > 16 { return true }
        // Status bar ("5G") and counts: a number, and nothing but counting words around it.
        if text.words.count == 1, key.count <= 3, key.contains(where: \.isNumber) { return true }
        let isNumber = { (word: String) in word.allSatisfy(\.isNumber) }
        return text.words.contains(where: isNumber) && text.words.allSatisfy { isNumber($0) || Self.counting.contains($0) }
    }

    private static func keys(_ phrases: [String]) -> Set<String> {
        Set(FoldedText.fold(phrases).map { String($0.characters) })
    }
}
