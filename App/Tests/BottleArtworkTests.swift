import Catalog
import Testing

@Suite struct BottleArtworkTests {
    let catalog = Catalog.shared

    @Test func everyPortraitHasAProductAndIngredient() {
        #expect(BottleArtwork.allCases.count == 394)
        for artwork in BottleArtwork.allCases {
            let product = catalog.products.first { $0.id == artwork.rawValue }
            #expect(product != nil)
            #expect(product.flatMap { catalog[$0.ingredient] } != nil)
        }
    }

    @Test func legacyNamesResolveWithoutGuessingVariants() {
        #expect(catalog.product(brand: "孟买蓝宝石", ingredient: "gin")?.id == "bombay_sapphire")
        #expect(catalog.product(brand: "  Maker’s Mark  ", ingredient: "bourbon")?.id == "makers_mark")
        #expect(catalog.product(brand: "Bacardí Carta Blanca", ingredient: "white_rum")?.id == "bacardi_carta_blanca")
        #expect(catalog.product(brand: "Absolut Citron", ingredient: "citrus_vodka")?.artwork == .absolut_citron)
        #expect(catalog.product(brand: "Tanqueray No. Ten", ingredient: "gin")?.artwork == .tanqueray_no_ten)
        #expect(catalog.product(brand: "Bacardi Carta Negra", ingredient: "rum")?.artwork == .bacardi_carta_negra)
        #expect(catalog.product(brand: "Bacardi Carta Oro", ingredient: "rum")?.artwork == .bacardi_carta_oro)
        #expect(catalog.product(brand: "Absolut Citron", ingredient: "vodka") == nil)
        #expect(catalog.product(brand: "Absolut Raspberri", ingredient: "raspberry_vodka")?.artwork == nil)
        #expect(catalog.product(brand: "Bacardi", ingredient: "white_rum") == nil)
        #expect(catalog.product(brand: "My own gin", ingredient: "gin") == nil)
        #expect(catalog.product(brand: nil, ingredient: "gin") == nil)
        #expect(catalog.product(brand: "Bombay Sapphire", ingredient: "vodka") == nil)
    }

    @Test func stableProductIdentitySurvivesDisplayNameChanges() {
        #expect(catalog.product(brand: "任意名称", ingredient: "gin", productID: "bombay_sapphire")?.id == "bombay_sapphire")
        #expect(catalog.product(brand: "Bombay Sapphire", ingredient: "vodka", productID: "bombay_sapphire") == nil)
        #expect(catalog.product(brand: "Bombay Sapphire", ingredient: "gin", productID: "unknown") == nil)
    }

    @Test func globalBrandsKeepTheirIngredientIdentity() {
        #expect(catalog.product(brand: "Heineken Original", ingredient: "beer")?.artwork == .heineken_original)
        #expect(catalog.product(brand: "Red Bull Energy Drink", ingredient: "energy_drink")?.artwork == .red_bull_original)
        #expect(catalog.product(brand: "A&W Root Beer", ingredient: "root_beer")?.artwork == .aw_root_beer)
        #expect(catalog.product(brand: "A&W Root Beer", ingredient: "beer") == nil)
        #expect(catalog.product(brand: "Evian Natural Mineral Water", ingredient: "soda_water") == nil)
        #expect(catalog.product(brand: "Dr Pepper Original", ingredient: "cola") == nil)
        let softDrinkIDs: [IngredientID] = ["energy_drink", "spiced_soda", "root_beer", "electrolyte_drink", "bottled_water"]
        for id in softDrinkIDs {
            #expect(catalog[id] != nil)
            #expect(catalog[id]?.abv == nil)
            #expect(catalog[id]?.substitutes.isEmpty == true)
            #expect(catalog[id]?.provides.isEmpty == true)
        }
    }

    @Test func globalBrandNamesHaveEnglishTranslations() {
        let english = L10n.translations(for: "en")
        for product in catalog.products where product.artwork != nil {
            let hasChineseName = product.canonicalBrand.unicodeScalars.contains { (0x3400...0x9FFF).contains($0.value) }
            if hasChineseName { #expect(english[product.canonicalBrand] != nil) }
        }
        for name in ["能量饮料", "香料汽水", "沙士汽水", "电解质饮料", "瓶装饮用水"] {
            for language in L10n.languages where language.id != "zh-Hans" {
                #expect(L10n.translations(for: language.id)[name] != nil)
            }
        }
    }

}
