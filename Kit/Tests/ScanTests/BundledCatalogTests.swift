import Catalog
import CoreGraphics
import Testing
@testable import Scan

/// The matcher against the catalog that ships: every name in it, then labels as printed on real bottles.
@Suite struct BundledCatalogTests {
    let catalog = Catalog.shared
    let matcher = LabelMatcher(catalog: .shared)

    private var labelled: [Ingredient] {
        catalog.ingredients.values.filter { LabelMatcher.labelledKinds.contains($0.kind) }.sorted { $0.id < $1.id }
    }

    private func related(_ a: IngredientID, _ b: IngredientID) -> Bool {
        catalog.lineage(of: a).contains(b) || catalog.lineage(of: b).contains(a)
    }

    // MARK: The vocabulary itself

    @Test func everyNameOnItsOwnLineFindsItsIngredient() {
        for ingredient in labelled {
            for name in [ingredient.name, ingredient.nameEn] {
                #expect(matcher.match([name]).first?.ingredient == ingredient.id, "\(name)")
            }
        }
    }

    /// Aliases mix nicknames with style words that need a related name ("Gold") and with brands, which read as their
    /// products. None may point anywhere unrelated.
    @Test func aliasesNeverFindAnotherIngredient() {
        for ingredient in labelled {
            for alias in ingredient.aliases {
                let found = matcher.match([alias]).map(\.ingredient)
                #expect(found.allSatisfy { related($0, ingredient.id) }, "\(alias) → \(found)")
            }
        }
    }

    /// A name of a product's own finds it; a name it shares with other products never claims one of them for sure.
    @Test func everyProductNameFindsItsProduct() {
        var owners: [String: Set<String>] = [:]
        for product in catalog.products {
            for text in FoldedText.fold(product.keywords + [product.brand, product.brandEn]) {
                owners[String(text.characters), default: []].insert(product.id)
            }
        }
        for product in catalog.products {
            let names = [product.brand, product.brandEn]
            for (name, folded) in zip(names, FoldedText.fold(names)) {
                let ownedBy = owners[String(folded.characters)] ?? []
                if ownedBy == [product.id] {
                    // Short names need their category beside them, as on a label.
                    let line = folded.isDistinctive ? name : "\(name) \(catalog[product.ingredient]?.nameEn ?? "")"
                    #expect(matcher.match([line]).first?.product == product, "\(line)")
                } else {
                    let found = matcher.match([name])
                    #expect(found.allSatisfy { $0.product == nil || ownedBy.contains($0.product?.id ?? "") }, "\(name)")
                    #expect(found.allSatisfy { $0.product == nil || !$0.isConfident }, "\(name)")
                }
            }
        }
    }
}

/// Labels as printed on real bottles, read against the full catalog.
@Suite(.enabled(if: Catalog.shared.products.count >= 100, "Needs the full catalog"))
struct RealLabelTests {
    let matcher = LabelMatcher(catalog: .shared)

    /// Lines set one under another like a label.
    private func label(_ texts: [String]) -> [LabelMatch] {
        matcher.match(texts.enumerated().map { LabelLine($1, box: CGRect(x: 0, y: -52 * Double($0), width: 300, height: 40)) })
    }

    private func read(_ matches: [LabelMatch]) -> [String] {
        matches.map { match in match.product.map { "\(match.ingredient)/\($0.id)" } ?? match.ingredient.rawValue }
    }

    // MARK: Front labels

    @Test func absolut() {
        let matches = label(["ABSOLUT", "VODKA", "Country of Sweden", "PRODUCED AND BOTTLED IN ÅHUS, SWEDEN", "40% ALC./VOL. 700ML"])
        #expect(read(matches) == ["vodka/absolut"])
        #expect(matches.allSatisfy { $0.isConfident })
    }

    @Test func absolutCitron() {
        #expect(read(matcher.match(["绝对伏特加柠檬味"])) == ["citrus_vodka/absolut_citron"])
        let matches = label(["ABSOLUT CITRON", "VODKA"])
        #expect(matches.first?.product?.id == "absolut_citron")
        #expect(matches.filter(\.isConfident).count == 1)
    }

    @Test func bombaySapphire() {
        #expect(read(label(["BOMBAY", "SAPPHIRE", "DISTILLED LONDON DRY GIN", "47% vol"])) == ["london_dry_gin/bombay_sapphire"])
    }

    @Test func bacardi() {
        #expect(read(matcher.match(["百加得黑朗姆"])) == ["dark_rum/bacardi_carta_negra"])
        #expect(read(label(["BACARDÍ", "CARTA BLANCA", "SUPERIOR"])) == ["white_rum/bacardi_carta_blanca"])
        #expect(read(label(["BACARDÍ"])) == ["rum"])
    }

    @Test func monin() {
        #expect(read(label(["MONIN", "GRENADINE", "SIROP"])) == ["grenadine/monin_grenadine"])
        #expect(read(matcher.match(["莫林红石榴糖浆"])) == ["grenadine/monin_grenadine"])
        #expect(read(label(["MONIN"])).isEmpty)
    }

    @Test func feverTree() {
        #expect(read(label(["FEVER-TREE", "INDIAN TONIC WATER"])) == ["tonic_water"])
        #expect(read(matcher.match(["FEVER-TREE PREMIUM INDIAN TONIC WATER"])) == ["tonic_water/fever_tree_indian_tonic"])
    }

    @Test func hennessy() {
        #expect(read(label(["Hennessy", "V.S.O.P", "COGNAC"])) == ["cognac"])
        #expect(read(matcher.match(["HENNESSY XO"])) == ["cognac/hennessy_xo"])
        #expect(read(matcher.match(["人头马"])) == ["cognac"])
    }

    @Test func jackDaniels() {
        #expect(read(label(["Jack Daniel's", "Old No. 7", "BRAND", "TENNESSEE SOUR MASH WHISKEY"]))
            == ["tennessee_whiskey/jack_daniels_old_no7"])
        let honey = label(["Jack Daniel's", "Tennessee Honey", "LIQUEUR BLENDED WITH JACK DANIEL'S TENNESSEE WHISKEY"])
        #expect(honey.first?.product?.id == "jack_daniels_honey")
        #expect(honey.filter(\.isConfident).count == 1)
        #expect(label(["杰克丹尼"]).compactMap(\.product).isEmpty)
    }

    @Test func usualBottlesAreForTheUserToConfirm() {
        for (text, product) in [("尊美醇", "jameson"), ("泸州老窖", "luzhou_laojiao"), ("ABSOLUT", "absolut")] {
            let matches = matcher.match([text])
            #expect(matches.map(\.product?.id) == [product], "\(text)")
            #expect(matches.allSatisfy { !$0.isConfident }, "\(text)")
        }
    }

    @Test func chineseBrandNamesEndingInACategory() {
        #expect(read(matcher.match(["安格斯特拉橙味苦精"])) == ["orange_bitters/angostura_orange"])
        #expect(read(matcher.match(["元气森林气泡水"])) == ["flavored_sparkling_water/genki_forest"])
        #expect(read(matcher.match(["东方树叶乌龙茶"])) == ["oolong_tea/dongfangshuye_oolong"])
    }

    @Test func spellings() {
        #expect(read(matcher.match(["jiang xiao bai"])) == ["light_aroma_baijiu/jiangxiaobai"])
        #expect(read(matcher.match(["ITO EN"])).first == "green_tea/itoen_green_tea")
        #expect(read(matcher.match(["PLANTATION O.F.T.D."])) == ["overproof_rum/plantation_oftd"])
    }

    @Test func bottlesWithAndWithoutAProductTogether() {
        #expect(read(matcher.match(["ABSOLUT VODKA", "LONDON DRY GIN"])) == ["vodka/absolut", "london_dry_gin"])
    }

    @Test func traditionalChinese() {
        #expect(read(matcher.match(["龍舌蘭"])) == ["tequila"])
        #expect(read(matcher.match(["湯力水"])) == ["tonic_water"])
        #expect(read(matcher.match(["蘇格蘭威士忌"])) == ["scotch"])
        #expect(read(matcher.match(["絕對伏特加"])) == ["vodka/absolut"])
    }

    // MARK: Back labels and fine print

    @Test func importedSpiritBackLabel() {
        #expect(read(matcher.match(["产品名称：绝对伏特加", "原料：水、谷物", "酒精度：40%vol", "原产国：瑞典"])) == ["vodka/absolut"])
    }

    @Test func softDrinkBackLabel() {
        #expect(label([
            "配料：水、果葡糖浆、白砂糖、",
            "食品添加剂（二氧化碳、柠檬酸、柠檬酸钠、苯甲酸钠）、食用香料",
            "营养成分表", "项目 每100毫升", "能量 180千焦", "蛋白质 0克", "碳水化合物 10.6克",
        ]).isEmpty)
        #expect(label(["配料：水、果葡糖浆、白砂糖、", "浓缩柠檬汁、柠檬酸、食用香料"]).isEmpty)
    }

    @Test(arguments: [
        "Bourbon Vanilla", "Matured in ex-bourbon casks",  "PORT of Shanghai", "For the sake of",
        "GINS OF THE WORLD", "CONTAINS MILK", "Contains eggs", "INGREDIENTS: WATER, SUGAR, CREAM",
    ])
    func notWhatIsInTheBottle(_ text: String) {
        #expect(matcher.match([text]).isEmpty)
    }

    @Test(arguments: ["FINE CHAMPAGNE COGNAC", "优质香槟区干邑", "Grande Champagne Premier Cru du Cognac"])
    func cognacCrusAreNotChampagne(_ text: String) {
        #expect(read(matcher.match([text])).allSatisfy { $0 == "cognac" })
    }
}

@Suite struct SherryRecognitionTests {
    @Test func creamSherryDoesNotMeanDairyOrDrySherry() {
        let found = LabelMatcher(catalog: .shared).match(["CREAM SHERRY"])
        #expect(found.contains { $0.ingredient == "sherry" })
        #expect(!found.contains { $0.ingredient == "cream" || $0.ingredient == "dry_sherry" })
    }
}
