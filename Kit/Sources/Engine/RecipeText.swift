import Catalog
import enum Catalog.Method
import Foundation
import Scan

/// Offline, deliberately conservative recipe interchange. Unread lines and missing amounts remain review work;
/// no inventory, network request or persistent raw clipboard text is involved.
public enum RecipeText {
    public struct Line: Identifiable, Hashable, Sendable {
        public var id: Int
        public var text: String
        public var ingredientText: String
        public var ingredient: IngredientID?
        public var amount: Amount?
        public var unit: AmountUnit
        /// A per-serving ratio, waiting for the reader to say how many millilitres one part means.
        public var parts: Double?
        public var optional: Bool

        public func resolvedAmount(partMillilitres: Double?) -> Amount? {
            if let amount { return amount }
            guard let parts, let ml = partMillilitres, ml.isFinite, ml > 0, parts * ml <= 10000 else { return nil }
            return Amount(parts * ml, .ml)
        }
    }

    public struct Reading: Hashable, Sendable {
        public var name = ""
        public var lines: [Line] = []
        public var steps: [String] = []
        public var sourceURL: String?
        public var method: Method?
        public var glass: Glassware?
        public var ice: Ice?
        public var garnish: [Garnish] = []
        public var servings = 1.0
        /// Oversized input is rejected whole, never silently truncated into a partial recipe.
        public var tooLong = false
    }

    public static func parse(_ text: String, catalog: Catalog) -> Reading {
        var result = Reading()
        guard text.utf8.count <= 50_000, text.components(separatedBy: .newlines).count <= 250 else {
            result.tooLong = true
            return result
        }
        var candidates: [Line] = []
        var inSteps = false
        for raw in text.components(separatedBy: .newlines) {
            var line = clean(raw)
            guard !line.isEmpty else { continue }
            if let link = captures(#"https?://[^\s<>\)）]+"#, line).first {
                if result.sourceURL == nil { result.sourceURL = link }
                line = line.replacingOccurrences(of: link, with: "").trimmingCharacters(in: .whitespacesAndNewlines)
                if line.isEmpty || matches(#"^(?:source|来源|出处)\s*[:：]?$"#, line) { continue }
            }
            if let count = servings(line) {
                result.servings = count
                continue
            }
            if matches(#"^(?:ingredients?|材料|配料)\s*[:：]?$"#, line) { inSteps = false; continue }
            if matches(#"^(?:instructions?|directions?|steps?|method|technique|做法|步骤|调法)\s*[:：]?$"#, line) { inSteps = true; continue }
            let metadata = matches(#"^(?:method|technique|glass(?:ware)?|ice|garnish|调法|杯型|杯具|冰|杯饰|装饰)\s*[:：]"#, line)
            let top = matches(#"^(?:top\s*(?:up\s*)?(?:with\s+)?|fill to top|加满|补满)"#, line)
            // Once a directions heading is present, top-up instructions are steps too.
            if metadata || inSteps || (!top && isInstruction(line)) {
                readStyle(line, into: &result)
                if !metadata { result.steps.append(line) }
                continue
            }
            candidates.append(readAmount(line, id: candidates.count))
        }
        let ingredientMatches = LabelMatcher(catalog: catalog).matchRecipeIngredients(candidates.map(\.ingredientText))
        for (index, found) in ingredientMatches.enumerated() {
            // Several possible materials, or an unfamiliar qualifier around a broad category, need a manual choice.
            if found.count == 1, found[0].isConfident { candidates[index].ingredient = found[0].ingredient }
        }
        if let first = candidates.first, first.ingredient == nil, first.amount == nil, first.parts == nil,
           first.unit != .topUp, !matches(#"^[\d+\-]"#, first.text), !isInstruction(first.text) {
            result.name = first.text
            candidates.removeFirst()
        }
        result.lines = candidates.map { line in
            var scaled = line
            if let amount = line.amount { scaled.amount = Amount(amount.value / result.servings, amount.unit) }
            if let parts = line.parts { scaled.parts = parts / result.servings }
            return scaled
        }
        return result
    }

    /// Plain text in the current interface language, with amounts formatted exactly like the recipe page.
    /// English and Chinese output can be pasted back into the composer; other languages remain readable/shareable.
    public static func format(_ recipe: Recipe, catalog: Catalog, servings: Int = 1,
                              ounces: Bool = VolumeUnit.showsOunces) -> String {
        let count = max(1, servings)
        var lines = [recipe.name, L10n.count("{0} 杯", count), "", L10n.tr("材料") + ":"]
        lines += recipe.items.map { item in
            let name = catalog[item.ingredient]?.name ?? item.ingredient.rawValue
            return Serving.text(for: item.amount, servings: count, ounces: ounces) + " " + name
                + (item.optional ? " (" + L10n.tr("可选") + ")" : "")
        }
        lines += ["", L10n.tr("调法") + ": " + recipe.method.name,
                  L10n.tr("杯型") + ": " + recipe.glass.name, L10n.tr("冰") + ": " + recipe.ice.name]
        if !recipe.garnish.isEmpty { lines.append(L10n.tr("装饰") + ": " + recipe.garnish.map(\.name).joined(separator: L10n.listSeparator)) }
        if !recipe.steps.isEmpty { lines += ["", L10n.tr("做法") + ":"] + recipe.steps }
        if let url = recipe.sourceURL { lines += ["", url] }
        return lines.joined(separator: "\n")
    }

    private static func clean(_ raw: String) -> String {
        var expanded = raw
        for (glyph, fraction) in [("¼", "1/4"), ("½", "1/2"), ("¾", "3/4"), ("⅓", "1/3"), ("⅔", "2/3"),
                                  ("⅛", "1/8"), ("⅜", "3/8"), ("⅝", "5/8"), ("⅞", "7/8")] {
            expanded = expanded.replacingOccurrences(of: glyph, with: " " + fraction)
        }
        return expanded.precomposedStringWithCompatibilityMapping
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: #"^(?:[•·*○●◦▪☐☑✓✔›>#]+\s*|[\-–—]\s+|\d{1,3}[.)、]\s+)"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static let number = #"(?:\d+\s+\d+[/⁄]\d+|\d+[/⁄]\d+|\d+(?:[.,]\d+)?|半)"#
    private static let units = #"(?:fluid\s+ounces?|fl\.?\s*oz|ounces?|oz|millilit(?:er|re)s?|ml|cl|centilit(?:er|re)s?|tablespoons?|tbsp|teaspoons?|tsp|bar\s*spoons?|dashes|dash|drops?|parts?|pieces?|items?|slices?|wedges?|leaves|leaf|sprigs?|pinches|pinch|cubes?|scoops?|cm|毫升|盎司|厘升|大匙|汤匙|茶匙|小匙|吧勺|抖|滴|份|个|片|角|叶|枝|撮|块|球|厘米)"#

    private static func readAmount(_ line: String, id: Int) -> Line {
        var value = Line(id: id, text: line, ingredientText: line, ingredient: nil, amount: nil, unit: .ml, parts: nil,
                         optional: matches(#"\boptional\b|可选"#, line))
        let pattern = "(" + number + ")\\s*(" + units + ")(?![A-Za-z])"
        let quantities = captures(pattern, line)
        let top = matches(#"(?:\btop\s*(?:up\s*)?(?:with)?\b|fill to top|加满|补满)"#, line)
        if top { value.unit = .topUp }
        let expression = try! NSRegularExpression(pattern: pattern, options: [.caseInsensitive])
        let ranges = expression.matches(in: line, range: NSRange(line.startIndex..., in: line))
        if ranges.count == 1, let first = ranges.first, quantities.count >= 3 {
            let amountText = quantities[1], unitText = quantities[2].lowercased()
            let before = (line as NSString).substring(to: first.range.location)
            let after = (line as NSString).substring(from: NSMaxRange(first.range))
            value.ingredientText = (before + " " + after).trimmingCharacters(in: .whitespacesAndNewlines)
            let (unit, multiplier, isParts) = unit(unitText)
            value.unit = top ? .topUp : unit
            // Ranges, signed amounts and decimals without a recognised unit remain blank for review.
            if !matches(#"[\d.\-–—]\s*$|\d\s*(?:to|至|到)\s*$"#, before), let n = numeric(amountText), n > 0, n * multiplier <= 10000 {
                if isParts { value.parts = n } else { value.amount = Amount(n * multiplier, value.unit) }
            }
        }
        value.ingredientText = value.ingredientText
            .replacingOccurrences(of: #"(?i)\bfill to top\b|\btop\s*(?:up\s*)?(?:with)?\b|加满|补满|[()（）]|\babout\b|约|\boptional\b|可选"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: ":：-–—")))
        return value
    }

    private static func unit(_ raw: String) -> (AmountUnit, Double, Bool) {
        let word = raw.replacingOccurrences(of: " ", with: "")
        if word == "份" || word.hasPrefix("part") { return (.ml, 1, true) }
        if word.contains("oz") || word.contains("ounce") || word == "盎司" { return (.ml, Serving.millilitresPerOunce, false) }
        if word == "cl" || word.hasPrefix("centilit") || word == "厘升" { return (.ml, 10, false) }
        if word.hasPrefix("tablespoon") || word == "tbsp" || ["大匙", "汤匙"].contains(word) { return (.tsp, 3, false) }
        if word.hasPrefix("teaspoon") || word == "tsp" || ["茶匙", "小匙"].contains(word) { return (.tsp, 1, false) }
        let names: [(AmountUnit, [String])] = [
            (.barspoon, ["barspoon", "吧勺"]), (.dash, ["dash", "抖"]), (.drop, ["drop", "滴"]),
            (.piece, ["piece", "item", "个"]), (.slice, ["slice", "片"]), (.wedge, ["wedge", "角"]),
            (.leaf, ["leaf", "leaves", "叶"]), (.sprig, ["sprig", "枝"]), (.pinch, ["pinch", "撮"]),
            (.cube, ["cube", "块"]), (.scoop, ["scoop", "球"]), (.cm, ["cm", "厘米"]),
        ]
        for (unit, aliases) in names where aliases.contains(where: word.hasPrefix) { return (unit, 1, false) }
        return (.ml, 1, false)
    }

    private static func numeric(_ text: String) -> Double? {
        if text == "半" { return 0.5 }
        let pieces = text.replacingOccurrences(of: "⁄", with: "/").split(whereSeparator: \.isWhitespace)
        guard !pieces.isEmpty else { return nil }
        func number(_ value: Substring) -> Double? {
            let fraction = value.split(separator: "/")
            if fraction.count == 2, let n = Double(fraction[0]), let d = Double(fraction[1]), d > 0 { return n / d }
            return Double(value.replacingOccurrences(of: ",", with: "."))
        }
        if pieces.count == 2, let whole = number(pieces[0]), let fraction = number(pieces[1]) { return whole + fraction }
        return pieces.count == 1 ? number(pieces[0]) : nil
    }

    private static func servings(_ line: String) -> Double? {
        let a = captures(#"^(?:serves?|servings?|份数|杯数)\s*[:：]?\s*(\d+)\s*(?:杯|份)?$"#, line)
        let b = captures(#"^(\d+)\s*(?:servings?|drinks?|杯|份)$"#, line)
        guard let raw = (a.count > 1 ? a : b).dropFirst().first, let count = Double(raw), count > 0, count <= 100 else { return nil }
        return count
    }

    private static func isInstruction(_ line: String) -> Bool {
        matches(#"^(?:shake|stir|build|blend|muddle|strain|pour|add|garnish|serve|chill|dry.shake)\b|^(?:摇匀|摇和|搅拌|倒入|滤入|加冰|放入|将|把|捣压|装饰)"#, line)
    }

    private static func readStyle(_ line: String, into result: inout Reading) {
        let methods: [(Method, String)] = [(.whipShake, #"dry.shake|无冰摇"#), (.shake, #"\bshak(?:e|en|ing)\b|摇和|摇匀"#),
            (.muddle, #"\bmuddl\w*\b|捣压"#), (.blend, #"\bblend\w*\b|搅打"#), (.layer, #"\blayer\w*\b|分层"#),
            (.build, #"\bbuild\b|直调"#), (.stir, #"\bstir\w*\b|搅拌"#)]
        if result.method == nil || matches(#"^(?:method|technique|调法)\s*[:：]"#, line) {
            if let method = methods.first(where: { matches($0.1, line) })?.0 { result.method = method }
        }
        let glasses: [(Glassware, String)] = [(.nickAndNora, "nick.*nora|尼克诺拉杯"), (.coupe, "coupe|碟形杯"),
            (.martini, "martini|马天尼杯"), (.collins, "collins|柯林杯"), (.highball, "highball|海波杯"),
            (.rocks, "rocks|old.fashioned glass|古典杯"), (.copperMug, "copper mug|铜杯"), (.wine, "wine glass|葡萄酒杯"),
            (.flute, "flute|香槟杯"), (.hurricane, "hurricane|飓风杯"), (.tiki, "tiki|提基杯"), (.shot, "shot glass|子弹杯"),
            (.margarita, "margarita|玛格丽特杯"), (.snifter, "snifter|白兰地杯"), (.irishCoffee, "irish coffee|爱尔兰咖啡杯"),
            (.julep, "julep|朱利普杯"), (.teacup, "teacup|茶杯")]
        if result.glass == nil || matches(#"^(?:glass(?:ware)?|杯型|杯具)\s*[:：]"#, line),
           let glass = glasses.first(where: { matches($0.1, line) })?.0 { result.glass = glass }
        if result.ice == nil || matches(#"^(?:ice|冰)\s*[:：]"#, line) {
            if matches(#"crushed|碎冰"#, line) { result.ice = .crushed }
            else if matches(#"ice (?:ball|sphere)|球冰|冰球"#, line) { result.ice = .sphere }
            else if matches(#"large (?:ice )?cube|big cube|大冰块"#, line) { result.ice = .bigCube }
            else if matches(#"no ice|without ice|served up|^ice:\s*none|不加冰"#, line) { result.ice = Ice.none }
            else if matches(#"^ice:\s*hot|热饮"#, line) { result.ice = .hot }
            else if matches(#"ice cubes|on (?:the )?rocks|冰块"#, line) { result.ice = .cubes }
        }
        if matches(#"garnish|杯饰|装饰"#, line) {
            let garnishes: [(Garnish, String)] = [(.lemonTwist, "lemon (?:twist|peel)|柠檬皮"), (.limeTwist, "lime (?:twist|peel)|青柠皮"),
                (.orangeTwist, "orange (?:twist|peel)|橙皮"), (.lemonWheel, "lemon (?:wheel|slice)|柠檬片"),
                (.limeWheel, "lime (?:wheel|slice)|青柠片"), (.lemonWedge, "lemon wedge|柠檬角"), (.limeWedge, "lime wedge|青柠角"),
                // Both orange shapes currently export as “Orange slice” in English; use the slice in that case.
                (.orangeWheel, "orange wheel|橙片"), (.orangeSlice, "orange slice|橙子片"),
                (.grapefruitSlice, "grapefruit slice|西柚片"), (.candiedGinger, "candied ginger|糖渍姜"),
                (.cherry, "cherr|樱桃"), (.olive, "olive|橄榄"), (.mint, "mint|薄荷"),
                (.cucumber, "cucumber|黄瓜片"), (.pineapple, "pineapple|菠萝角"), (.strawberry, "strawberr|草莓"),
                (.berries, #"\bberr(?:y|ies)\b|莓果"#), (.coffeeBeans, "coffee beans?|咖啡豆"), (.nutmeg, "nutmeg|肉豆蔻粉"),
                (.saltRim, "salt rim|盐边"), (.sugarRim, "sugar rim|糖边"), (.umbrella, "umbrella|小纸伞"),
                (.rosemary, "rosemary|迷迭香"), (.cinnamon, "cinnamon|肉桂棒"), (.appleSlice, #"\bapple slice|苹果片"#),
                (.celery, "celery|西芹"), (.flower, "edible flower|食用花"), (.lychee, "lychee|荔枝"),
                (.jasmine, "jasmine|茉莉花"), (.basil, "basil|罗勒"), (.coriander, "cilantro|coriander|香菜"),
                (.grapefruitTwist, "grapefruit (?:twist|peel)|西柚皮"), (.chili, "chill?i|辣椒"),
                (.onion, "cocktail onion|鸡尾酒洋葱"), (.passionFruit, "passion fruit|百香果"), (.grapes, #"\bgrapes?\b|葡萄"#)]
            for (garnish, pattern) in garnishes where matches(pattern, line) && !result.garnish.contains(garnish) { result.garnish.append(garnish) }
        }
    }

    private static func matches(_ pattern: String, _ text: String) -> Bool {
        text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
    }

    private static func captures(_ pattern: String, _ text: String) -> [String] {
        let expression = try! NSRegularExpression(pattern: pattern, options: [.caseInsensitive])
        guard let match = expression.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return [] }
        return (0..<match.numberOfRanges).map { (text as NSString).substring(with: match.range(at: $0)) }
    }
}
