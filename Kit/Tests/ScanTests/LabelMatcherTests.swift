import Catalog
import CoreGraphics
import Testing
@testable import Scan

@Suite struct LabelMatcherTests {
    let matcher = LabelMatcher(catalog: Fixture.catalog)

    private func products(_ lines: [String]) -> [String] {
        matcher.match(lines).compactMap(\.product?.id)
    }

    private func ingredients(_ lines: [String]) -> [IngredientID] {
        matcher.match(lines).map(\.ingredient)
    }

    /// Lines set one under another like a label, `x` along: 40 tall with 12 between.
    static func label(_ texts: [String], x: Double = 0) -> [LabelLine] {
        texts.enumerated().map { LabelLine($1, box: CGRect(x: x, y: -52 * Double($0), width: 300, height: 40)) }
    }

    // MARK: Reading

    @Test(arguments: ["BOMBAY SAPPHIRE", "Bombay·Sapphire", "bombay-sapphire", "BOMBAYSAPPHIRE", "Ｂｏｍｂａｙ　Ｓａｐｐｈｉｒｅ",
                      "«Bombay Sapphire»"])
    func punctuationCaseAndWidth(_ text: String) {
        #expect(products([text]) == ["bombay_sapphire"])
    }

    @Test(arguments: ["JACK DANIEL'S OLD No.7", "Jack Daniel’s Old No. 7", "JACKDANIELS OLD NO 7", "jack-daniels old no.7"])
    func apostrophesAndRunTogetherWords(_ text: String) {
        #expect(products([text]) == ["jack_daniels_old_no7"])
    }

    /// However the catalog splits a name into words, any spacing of it on the label reads the same.
    @Test(arguments: [("Jiang Xiaobai", "jiangxiaobai"), ("jiang xiao bai", "jiangxiaobai"), ("JIANGXIAOBAI", "jiangxiaobai"),
                      ("HENNESSY XO", "hennessy_xo"), ("Hennessy X.O", "hennessy_xo"), ("HENNESSY X. O.", "hennessy_xo")])
    func spacingNeverDecides(_ text: String, _ product: String) {
        #expect(products([text]) == [product])
    }

    @Test func singleLettersSpellOneAbbreviation() {
        #expect(products(["Hennessy V.S"]) == ["hennessy_vs"])
        // "V.S.O.P" is not "V.S" followed by more letters.
        #expect(products(["Hennessy V.S.O.P"]).isEmpty)
        #expect(ingredients(["Hennessy V.S.O.P"]) == ["cognac"])
    }

    @Test func accentsAreIgnored() {
        #expect(ingredients(["ANEJO TEQUILA"]) == ["anejo_tequila"])
        #expect(ingredients(["Añejo  Tequila"]) == ["anejo_tequila"])
    }

    @Test func traditionalChineseReadsAsSimplified() {
        #expect(ingredients(["龍舌蘭"]) == ["tequila"])
        #expect(ingredients(["白蘭地"]) == ["brandy"])
        #expect(ingredients(["蘭姆酒"]) == ["rum"])
        #expect(ingredients(["愛爾蘭威士忌"]) == ["irish_whiskey"])
        #expect(ingredients(["乾邑"]) == ["cognac"])
        #expect(products(["絕對伏特加"]) == ["absolut"])
    }

    @Test func folding() {
        let text = FoldedText("Ｂombay·Sapphire孟买蓝宝石 47%")
        #expect(text.words == ["bombay", "sapphire", "孟买蓝宝石", "47"])
        #expect(String(text.characters) == "bombaysapphire孟买蓝宝石47")
        #expect(text.offsets == [0, 6, 14, 19])
        #expect(text.units(in: 0..<text.length) == 8)
        #expect(FoldedText("V.S.O.P Cognac").boundaries == [0, 4, 10])
        #expect(FoldedText.fold(["龍舌蘭\n白蘭地", "GIN"]).map { String($0.characters) } == ["龙舌兰白兰地", "gin"])
    }

    // MARK: Brands

    @Test func chineseBrands() {
        #expect(products(["孟买蓝宝石"]) == ["bombay_sapphire"])
        #expect(products(["百加得白朗姆酒"]) == ["bacardi_carta_blanca"])
        #expect(products(["杰克丹尼蜂蜜"]) == ["jack_daniels_honey"])
        #expect(products(["孟买蓝宝石BOMBAY SAPPHIRE"]) == ["bombay_sapphire"])
    }

    @Test func multiWordKeywordsMatchInOrder() {
        #expect(products(["Carta Blanca"]) == ["bacardi_carta_blanca"])
        #expect(products(["Blanca Carta"]).isEmpty)
    }

    /// Short brand words are everyday words or numbers too: alone on a line they are not enough.
    @Test func shortBrandWordsNeedSupport() {
        #expect(products(["绝对"]).isEmpty)
        #expect(products(["绝对新鲜，绝对好喝"]).isEmpty)
        #expect(products(["孟买风味咖喱"]).isEmpty)
        #expect(products(["珍宝"]).isEmpty)
        #expect(products(["J&B"]).isEmpty)

        #expect(products(["绝对 VODKA"]) == ["absolut"])
        #expect(products(["绝对·伏特加"]) == ["absolut"])
        #expect(products(["孟买 金酒"]) == ["bombay_sapphire"])
        #expect(products(["珍宝 威士忌"]) == ["jb"])
        #expect(products(["J&B Blended Scotch Whisky"]) == ["jb"])
        #expect(products(["J&B RARE"]) == ["jb"])
    }

    @Test func supportFromTheLineAboveOrBelow() {
        #expect(matcher.match(Self.label(["绝对", "VODKA"])).compactMap(\.product?.id) == ["absolut"])
        #expect(matcher.match(Self.label(["孟买", "LONDON DRY GIN"])).compactMap(\.product?.id) == ["bombay_sapphire"])
        #expect(matcher.match(Self.label(["TEQUILA", "GOLD"])).map(\.ingredient) == ["gold_tequila"])
    }

    @Test func linesWithoutPositionsAreReadOnTheirOwn() {
        #expect(products(["绝对", "VODKA"]).isEmpty)
        #expect(ingredients(["TEQUILA", "GOLD"]) == ["tequila"])
    }

    @Test func neighboursShareALabel() {
        // Side by side: two bottles.
        let sideBySide = Self.label(["绝对"]) + Self.label(["VODKA"], x: 400)
        #expect(matcher.match(sideBySide).map(\.ingredient) == ["vodka"])
        // Far apart on the same column.
        let farApart = [LabelLine("绝对", box: CGRect(x: 0, y: 0, width: 300, height: 40)),
                        LabelLine("VODKA", box: CGRect(x: 0, y: -200, width: 300, height: 40))]
        #expect(matcher.match(farApart).compactMap(\.product).isEmpty)
        // A bottle lying on its side: baselines run up the photo, the next line sits to the right.
        let sideways = [LabelLine("绝对", bottomLeft: CGPoint(x: 0, y: 0), bottomRight: CGPoint(x: 0, y: 300), topLeft: CGPoint(x: -40, y: 0)),
                        LabelLine("VODKA", bottomLeft: CGPoint(x: 52, y: 0), bottomRight: CGPoint(x: 52, y: 300), topLeft: CGPoint(x: 12, y: 0))]
        #expect(matcher.match(sideways).compactMap(\.product?.id) == ["absolut"])
        // Lines at right angles belong to different bottles.
        let crossed = [sideways[0], LabelLine("VODKA", box: CGRect(x: 52, y: 0, width: 300, height: 40))]
        #expect(matcher.match(crossed).compactMap(\.product).isEmpty)
    }

    // MARK: Products sharing a brand word

    @Test func aWordOfTheirOwnPicksTheProduct() {
        #expect(products(["ABSOLUT CITRON"]) == ["absolut_citron"])
        #expect(products(["绝对伏特加柠檬味"]) == ["absolut_citron"])
        #expect(products(["HENNESSY XO"]) == ["hennessy_xo"])
        #expect(products(["Jameson Black Barrel"]) == ["jameson_black_barrel"])
        // On another line of the photo too: "BACARDÍ" is then that bottle, not a second one.
        #expect(matcher.match(["BACARDÍ", "Carta Negra"]).map(\.ingredient) == ["dark_rum"])
        #expect(matcher.match(["BACARDÍ", "Carta Negra"]).allSatisfy { $0.isConfident })
    }

    @Test func aCategoryOnTheLabelCanLeaveOne() throws {
        let absolut = try #require(matcher.match(Self.label(["ABSOLUT", "VODKA"])).first)
        #expect(absolut.product?.id == "absolut")
        #expect(absolut.isConfident)
        #expect(matcher.match(Self.label(["MONIN", "GRENADINE"])).compactMap(\.product?.id) == ["monin_grenadine"])
        #expect(products(["BACARDI WHITE RUM"]) == ["bacardi_carta_blanca"])
    }

    @Test func aBareBrandIsItsUsualBottleForTheUserToConfirm() throws {
        for lines in [["ABSOLUT"], ["尊美醇"], ["JAMESON IRISH WHISKEY"], ["占边 BOURBON"]] {
            let usual = try #require(matcher.match(lines).first, "\(lines)")
            #expect(["absolut", "jameson", "jim_beam_white"].contains(usual.product?.id ?? ""), "\(lines)")
            #expect(!usual.isConfident, "\(lines)")
        }
    }

    /// When the label does not say which product and none is the usual one, no product is picked, let alone the
    /// first by name.
    @Test func otherwiseTheBrandIsTheCategoryItsProductsShare() throws {
        for lines in [["BACARDÍ"], ["Hennessy"], ["轩尼诗"], ["Hennessy", "COGNAC"], ["JACK DANIEL'S TENNESSEE WHISKEY"]] {
            let matches = matcher.match(lines)
            #expect(matches.count == 1, "\(lines)")
            #expect(matches.allSatisfy { $0.product == nil && !$0.isConfident }, "\(lines)")
        }
        #expect(ingredients(["BACARDÍ"]) == ["rum"])
        #expect(ingredients(["Hennessy", "COGNAC"]) == ["cognac"])
        #expect(ingredients(["JACK DANIEL'S TENNESSEE WHISKEY"]) == ["tennessee_whiskey"])
        // Tennessee whiskey and a honey liqueur have nothing in common to fall back on.
        #expect(matcher.match(["JACK DANIEL'S"]).isEmpty)
    }

    @Test func aStyleTheBrandDoesNotListIsJustTheCategory() {
        #expect(matcher.match(["BACARDÍ SPICED RUM"]).map(\.ingredient) == ["spiced_rum"])
        #expect(products(["BACARDÍ SPICED RUM"]).isEmpty)
    }

    @Test func twoBottlesOfOneBrand() {
        #expect(Set(products(["MONIN GRENADINE", "MONIN PURE CANE SUGAR"])) == ["monin_grenadine", "monin_pure_cane"])
    }

    // MARK: Brands among aliases and categories in brand names

    @Test func brandNamesInAliasesAddNoCategory() {
        #expect(ingredients(["百加得黑朗姆"]) == ["dark_rum"])
        #expect(ingredients(["绝对伏特加"]) == ["vodka"])
        #expect(matcher.match(Self.label(["Jack Daniel's", "Tennessee Honey"])).map(\.ingredient) == ["honey_whiskey"])
        #expect(matcher.match(["JAMESON IRISH WHISKEY"]).map(\.product?.id) == ["jameson"])
    }

    @Test(arguments: [("莫林红石榴糖浆", "monin_grenadine"), ("安格斯特拉橙味苦精", "angostura_orange"),
                      ("元气森林气泡水", "genki_forest"), ("东方树叶乌龙茶", "dongfangshuye_oolong")])
    func brandNamesEndingInACategory(_ text: String, _ product: String) {
        #expect(matcher.match([text]).map(\.product?.id) == [product])
    }

    /// Citrus vodka is not filed under vodka, so "VODKA" stays a separate guess, but never at the brand's expense.
    @Test func aFlavourWithoutAParentKeepsItsBrand() throws {
        let matches = matcher.match(Self.label(["ABSOLUT CITRON", "VODKA"]))
        let first = try #require(matches.first)
        #expect(first.product?.id == "absolut_citron")
        #expect(first.isConfident)
        #expect(matches.dropFirst().allSatisfy { $0.product == nil && !$0.isConfident })
    }

    @Test func brandsAmongAliasesCountOnTheirOwnLine() {
        #expect(ingredients(["KAHLÚA"]) == ["coffee_liqueur"])
        #expect(ingredients(["COINTREAU"]) == ["triple_sec"])
        #expect(ingredients(["Baileys"]) == ["irish_cream"])
        #expect(ingredients(["雪碧"]) == ["lemon_lime_soda"])
        #expect(ingredients(["哥顿"]) == ["london_dry_gin"])
        #expect(ingredients(["Ask the bartender for Kahlua"]).isEmpty)
        #expect(ingredients(["SILVER MEDAL"]).isEmpty)
    }

    @Test(arguments: ["GOLD", "AGAVE", "100% AGAVE", "SCOTCH", "Gold Label Reserve"])
    func styleWordsNeedARelatedName(_ text: String) {
        #expect(matcher.match([text]).isEmpty)
    }

    // MARK: Photos of several bottles

    @Test func brandedAndUnbrandedBottlesTogether() {
        #expect(ingredients(["ABSOLUT VODKA", "LONDON DRY GIN"]) == ["vodka", "london_dry_gin"])
        let five = matcher.match(["ABSOLUT VODKA", "JAMESON", "IRISH WHISKEY", "KAHLUA", "COFFEE LIQUEUR"])
        #expect(Set(five.map(\.ingredient)) == ["vodka", "irish_whiskey", "coffee_liqueur"])
        #expect(five.first?.product?.id == "absolut")
    }

    /// A brand word read on its own does not cost the photo its other categories.
    @Test func aStrayBrandWordKeepsTheRest() {
        #expect(Set(ingredients(["SAPPHIRE", "VODKA", "TEQUILA"])) == ["london_dry_gin", "vodka", "tequila"])
    }

    @Test func categoriesSaidByAProductAreDropped() {
        let matches = matcher.match(["ABSOLUT", "VODKA", "BOMBAY SAPPHIRE", "GIN", "TEQUILA"])
        #expect(Set(matches.map(\.ingredient)) == ["vodka", "london_dry_gin", "tequila"])
        #expect(Set(matches.compactMap(\.product?.id)) == ["absolut", "bombay_sapphire"])
    }

    @Test func manyBottlesInOnePhoto() {
        let matches = matcher.match(Self.label([
            "ABSOLUT", "VODKA", "Country of Sweden",
        ]) + Self.label(["BOMBAY SAPPHIRE", "LONDON DRY GIN"], x: 400) + Self.label(["BACARDI", "Carta Blanca", "SUPERIOR"], x: 800))
        #expect(Set(matches.compactMap(\.product?.id)) == ["bombay_sapphire", "bacardi_carta_blanca", "absolut"])
        #expect(matches.count == 3)
        #expect(matches.allSatisfy { $0.isConfident })
        #expect(matches.map(\.score) == matches.map(\.score).sorted(by: >))
        #expect(matches.first?.evidence == "BOMBAY SAPPHIRE")
    }

    @Test func sameIngredientKeepsTheBestReading() {
        let matches = matcher.match(["SMIRNOFF", "ABSOLUT VODKA"])
        #expect(matches.map(\.product?.id) == ["absolut"])
        #expect(matches.first?.evidence == "ABSOLUT VODKA")
    }

    @Test func evidenceIsTheOriginalLine() {
        #expect(matcher.match(["  Jack Daniel's Old No.7 \n"]).first?.evidence == "Jack Daniel's Old No.7")
    }

    // MARK: Scores

    /// A product's own names add nothing to each other; its category on the label does.
    @Test func onlyACategoryCorroboratesAProduct() throws {
        let alone = try #require(matcher.match(["BOMBAY SAPPHIRE"]).first?.score)
        #expect(matcher.match(["孟买蓝宝石 BOMBAY SAPPHIRE"]).first?.score == alone)
        #expect(try #require(matcher.match(["BOMBAY SAPPHIRE LONDON DRY GIN"]).first?.score) > alone)
    }

    @Test func onlyProductsTheLabelSettlesAreConfident() {
        #expect(matcher.match(["BOMBAY SAPPHIRE"]).allSatisfy { $0.isConfident })
        #expect(matcher.match(["LONDON DRY GIN", "伦敦干金酒", "LONDON DRY GIN"]).allSatisfy { !$0.isConfident })
    }

    // MARK: Categories

    @Test func categoryFallback() {
        #expect(ingredients(["LONDON DRY GIN"]) == ["london_dry_gin"])
        #expect(ingredients(["VODKA"]) == ["vodka"])
        #expect(ingredients(["Whisky"]) == ["whiskey"])
        #expect(ingredients(["威士忌"]) == ["whiskey"])
        #expect(ingredients(["朗姆"]) == ["rum"])
        #expect(ingredients(["白兰地"]) == ["brandy"])
        #expect(ingredients(["琴酒"]) == ["gin"])
        #expect(ingredients(["GOLD TEQUILA"]) == ["gold_tequila"])
        #expect(ingredients(["Indian Tonic Water"]) == ["tonic_water"])
        #expect(ingredients(["咖啡利口酒"]) == ["coffee_liqueur"])
        #expect(matcher.match(["VODKA"]).first?.product == nil)
    }

    @Test func categoryKeepsTheMostSpecificReading() {
        #expect(ingredients(["WHITE RUM"]) == ["white_rum"])
        #expect(ingredients(["LONDON DRY", "GIN", "伦敦干金酒"]) == ["london_dry_gin"])
    }

    @Test func looseAliasesSupportEachOther() {
        #expect(ingredients(["COINTREAU 君度"]) == ["triple_sec"])
        #expect(ingredients(["甘露咖啡利口酒"]) == ["coffee_liqueur"])
    }

    @Test func severalCategoriesAreAllReported() {
        #expect(Set(ingredients(["GIN", "VODKA", "TEQUILA"])) == ["gin", "vodka", "tequila"])
    }

    @Test func headingsOutrankPassingMentions() {
        let hendricks = matcher.match(["HENDRICK'S", "GIN", "Serve with tonic water and a slice of cucumber"])
        #expect(hendricks.map(\.ingredient) == ["gin", "tonic_water"])
        #expect(hendricks[0].score > hendricks[1].score)
        #expect(ingredients(["HENDRICK'S GIN", "Serve with tonic water and a slice of cucumber"]) == ["gin", "tonic_water"])
    }

    @Test func everydayNamesNeedAHeadingOrSupport() {
        #expect(ingredients(["糖浆"]) == ["simple_syrup"])
        #expect(ingredients(["淡奶油"]) == ["cream"])
        #expect(ingredients(["纯牛奶"]) == ["milk"])
        #expect(ingredients(["香槟"]) == ["champagne"])
        #expect(ingredients(["果葡糖浆"]).isEmpty)
        #expect(ingredients(["CREAM SHERRY"]).isEmpty)
        #expect(ingredients(["Made with Irish whiskey and fresh cream"]) == ["irish_whiskey"])
    }

    // MARK: Not what is in the bottle

    @Test(arguments: [
        "配料：水、果葡糖浆、白砂糖、食品添加剂（二氧化碳、柠檬酸）", "原料：水、谷物", "INGREDIENTS: water, sugar, cream",
        "Contains milk", "CONTAINS EGG WHITE", "Contains eggs", "May contain milk", "过敏原信息：含有牛奶",
    ])
    func listsOfIngredientsAreSkipped(_ text: String) {
        #expect(matcher.match([text]).isEmpty)
    }

    @Test func aListRunsOnWhileItsLineEndsMidList() {
        #expect(matcher.match(["配料：水、果葡糖浆、白砂糖、", "浓缩柠檬汁、柠檬酸、食用香料"]).isEmpty)
        #expect(matcher.match(Self.label(["INGREDIENTS: water, sugar, cream,", "lemon juice, natural flavours"])).isEmpty)
        #expect(ingredients(["原料：水、谷物", "伏特加"]) == ["vodka"])
        #expect(ingredients(["配料：水、果葡糖浆、", "白砂糖", "柠檬汁"]) == ["lemon_juice"])
    }

    @Test(arguments: [
        "Grande Champagne", "Matured in Irish whiskey casks", "朗姆桶陈酿", "PORT of Shanghai", "For the sake of",
        "GINS OF THE WORLD", "蛋白质 0g", "朗姆味葡萄干",
    ])
    func namesDescribingSomethingElse(_ text: String) {
        #expect(matcher.match([text]).isEmpty)
    }

    @Test func cognacCrusAreNotChampagne() {
        #expect(ingredients(["FINE CHAMPAGNE COGNAC"]) == ["cognac"])
        #expect(!ingredients(["优质香槟区干邑"]).contains("champagne"))
    }

    @Test func aCanOfSprite() {
        #expect(ingredients(["雪碧", "Sprite", "配料：水、果葡糖浆、白砂糖", "营养成分表", "蛋白质 0克"]) == ["lemon_lime_soda"])
    }

    @Test(arguments: [
        "LONDON", "DRY", "Extra Dry", "London Dry", "Ginger Beer", "Original Recipe", "Absolutely delicious",
        "RUMBA", "Laundry", "lemon", "咖啡", "GINS",
    ])
    func noFalsePositives(_ text: String) {
        #expect(matcher.match([text]).isEmpty)
    }

    @Test func emptyInput() {
        #expect(matcher.match([String]()).isEmpty)
        #expect(matcher.match(["", "   ", "…", "47% vol 700ml"]).isEmpty)
    }

    @Test func longBrandWordsSurviveOneMisreadLetter() {
        let matcher = LabelMatcher(catalog: .shared)
        #expect(matcher.match(["CAMPAR", "MILANO"]).map(\.ingredient) == ["campari"])
        #expect(matcher.match(["Bourbon Vanilla"]).allSatisfy { $0.product?.id != "absolut_vanilia" })
        #expect(LabelMatcher.oneEditApart(Array("campar"), Array("campari")))
        #expect(!LabelMatcher.oneEditApart(Array("campari"), Array("campari")))
        #expect(!LabelMatcher.oneEditApart(Array("camp"), Array("campari")))
    }
}
