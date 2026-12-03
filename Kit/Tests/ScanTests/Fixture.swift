import Catalog

/// A small hand-built catalog, independent of the bundled content but written the way it is:
/// - products sharing a brand word, with and without a plain bottle (Absolut, Bacardi, Hennessy, Jameson, Monin…);
/// - flavoured variants without a parent (`citrus_vodka`, `honey_whiskey`);
/// - brands among ingredient aliases ("百加得", "Jameson", "绝对伏特加");
/// - Chinese brand names ending in a category ("莫林红石榴糖浆", "安格斯特拉橙味苦精", "元气森林气泡水").
enum Fixture {
    static let catalog = Catalog(
        ingredients: [
            spirit("gin", "金酒", "Gin", aliases: ["琴酒"]),
            spirit("london_dry_gin", "伦敦干金酒", "London Dry Gin", parent: "gin", aliases: ["哥顿"]),
            spirit("vodka", "伏特加", "Vodka", aliases: ["绝对伏特加", "斯米诺"]),
            spirit("citrus_vodka", "柠檬味伏特加", "Citrus Vodka", aliases: ["绝对柠檬", "Citron"]),
            spirit("rum", "朗姆酒", "Rum", aliases: ["朗姆", "兰姆酒"]),
            spirit("white_rum", "白朗姆", "White Rum", parent: "rum", aliases: ["百加得"]),
            spirit("gold_rum", "金朗姆", "Gold Rum", parent: "rum"),
            spirit("dark_rum", "黑朗姆", "Dark Rum", parent: "rum"),
            spirit("spiced_rum", "香料朗姆", "Spiced Rum"),
            spirit("whiskey", "威士忌", "Whiskey", aliases: ["Whisky"]),
            spirit("bourbon", "波本威士忌", "Bourbon", parent: "whiskey"),
            spirit("tennessee_whiskey", "田纳西威士忌", "Tennessee Whiskey", parent: "whiskey",
                   aliases: ["杰克丹尼", "Jack Daniel's"]),
            spirit("irish_whiskey", "爱尔兰威士忌", "Irish Whiskey", parent: "whiskey", aliases: ["尊美醇", "Jameson"]),
            spirit("scotch", "苏格兰威士忌", "Scotch Whisky", parent: "whiskey", aliases: ["Scotch"]),
            spirit("blended_scotch", "调和苏格兰威士忌", "Blended Scotch", parent: "scotch", aliases: ["芝华士"]),
            spirit("tequila", "龙舌兰", "Tequila"),
            spirit("gold_tequila", "金色龙舌兰", "Gold Tequila", parent: "tequila", aliases: ["Gold"]),
            spirit("blanco_tequila", "银龙舌兰", "Blanco Tequila", parent: "tequila", aliases: ["Silver", "Blanco"]),
            spirit("anejo_tequila", "陈年龙舌兰", "Añejo Tequila", parent: "tequila"),
            spirit("brandy", "白兰地", "Brandy"),
            spirit("cognac", "干邑", "Cognac", parent: "brandy", aliases: ["干邑白兰地", "轩尼诗", "VSOP"]),
            spirit("baijiu", "白酒", "Baijiu"),
            spirit("light_aroma_baijiu", "清香型白酒", "Light Aroma Baijiu", parent: "baijiu", aliases: ["江小白"]),
            item("honey_whiskey", "蜂蜜威士忌", "Honey Whiskey Liqueur", .liqueur, aliases: ["Tennessee Honey"]),
            item("triple_sec", "橙味利口酒", "Triple Sec", .liqueur, aliases: ["君度", "Cointreau"]),
            item("coffee_liqueur", "咖啡利口酒", "Coffee Liqueur", .liqueur, aliases: ["甘露", "Kahlua"]),
            item("irish_cream", "爱尔兰奶油利口酒", "Irish Cream", .liqueur, aliases: ["百利甜", "Baileys"]),
            item("campari", "金巴利", "Campari", .liqueur),
            item("champagne", "香槟", "Champagne", .wine),
            item("port", "波特酒", "Port", .wine),
            item("sake", "清酒", "Sake", .wine),
            item("angostura_bitters", "安格斯特拉苦精", "Angostura Bitters", .bitters, aliases: ["苦精"]),
            item("orange_bitters", "橙味苦精", "Orange Bitters", .bitters),
            item("tonic_water", "汤力水", "Tonic Water", .soda),
            item("soda_water", "苏打水", "Soda Water", .soda, aliases: ["气泡水"]),
            item("flavored_sparkling_water", "果味气泡水", "Flavored Sparkling Water", .soda, aliases: ["元气森林"]),
            item("lemon_lime_soda", "柠檬汽水", "Lemon-Lime Soda", .soda, aliases: ["雪碧", "Sprite"]),
            item("lemon_juice", "柠檬汁", "Lemon Juice", .juice),
            item("simple_syrup", "糖浆", "Simple Syrup", .syrup, aliases: ["糖水"]),
            item("grenadine", "红石榴糖浆", "Grenadine", .syrup),
            item("agave_syrup", "龙舌兰糖浆", "Agave Syrup", .syrup, aliases: ["Agave"]),
            item("cream", "淡奶油", "Cream", .dairy),
            item("milk", "牛奶", "Milk", .dairy),
            item("egg_white", "蛋清", "Egg White", .dairy, aliases: ["蛋白"]),
            item("oolong_tea", "无糖乌龙茶", "Oolong Tea", .tea, aliases: ["乌龙茶"]),
            item("espresso", "浓缩咖啡", "Espresso", .pantry, aliases: ["咖啡"]),
            item("lemon", "柠檬", "Lemon", .fruit),
        ],
        products: [
            Product(id: "bombay_sapphire", ingredient: "london_dry_gin", brand: "孟买蓝宝石", brandEn: "Bombay Sapphire",
                    keywords: ["bombay", "sapphire", "孟买"]),
            Product(id: "absolut", ingredient: "vodka", brand: "绝对伏特加", brandEn: "Absolut", keywords: ["absolut", "绝对"]),
            Product(id: "absolut_citron", ingredient: "citrus_vodka", brand: "绝对伏特加柠檬味", brandEn: "Absolut Citron",
                    keywords: ["absolut", "绝对", "absolut citron", "绝对柠檬"]),
            Product(id: "smirnoff", ingredient: "vodka", brand: "斯米诺", brandEn: "Smirnoff", keywords: ["smirnoff"]),
            Product(id: "bacardi_carta_blanca", ingredient: "white_rum", brand: "百加得白朗姆", brandEn: "Bacardi Carta Blanca",
                    keywords: ["bacardi", "百加得", "carta blanca", "百加得白"]),
            Product(id: "bacardi_carta_negra", ingredient: "dark_rum", brand: "百加得黑朗姆", brandEn: "Bacardi Carta Negra",
                    keywords: ["bacardi", "百加得", "carta negra", "百加得黑"]),
            Product(id: "jack_daniels_old_no7", ingredient: "tennessee_whiskey", brand: "杰克丹尼", brandEn: "Jack Daniel's Old No. 7",
                    keywords: ["jack daniel", "杰克丹尼", "old no. 7"]),
            Product(id: "gentleman_jack", ingredient: "tennessee_whiskey", brand: "绅士杰克", brandEn: "Gentleman Jack",
                    keywords: ["jack daniel", "杰克丹尼", "gentleman jack"]),
            Product(id: "jack_daniels_honey", ingredient: "honey_whiskey", brand: "杰克丹尼蜂蜜", brandEn: "Jack Daniel's Tennessee Honey",
                    keywords: ["jack daniel", "杰克丹尼", "tennessee honey"]),
            Product(id: "jameson", ingredient: "irish_whiskey", brand: "尊美醇", brandEn: "Jameson", keywords: ["jameson", "尊美醇"]),
            Product(id: "jameson_black_barrel", ingredient: "irish_whiskey", brand: "尊美醇黑桶", brandEn: "Jameson Black Barrel",
                    keywords: ["jameson", "尊美醇", "black barrel"]),
            Product(id: "jim_beam_white", ingredient: "bourbon", brand: "占边", brandEn: "Jim Beam White Label",
                    keywords: ["jim beam", "占边"]),
            Product(id: "jim_beam_black", ingredient: "bourbon", brand: "占边黑牌", brandEn: "Jim Beam Black",
                    keywords: ["jim beam", "占边", "jim beam black"]),
            Product(id: "hennessy_vs", ingredient: "cognac", brand: "轩尼诗新点", brandEn: "Hennessy V.S",
                    keywords: ["hennessy", "轩尼诗", "新点"]),
            Product(id: "hennessy_xo", ingredient: "cognac", brand: "轩尼诗XO", brandEn: "Hennessy X.O",
                    keywords: ["hennessy", "轩尼诗", "hennessy x.o", "轩尼诗xo"]),
            Product(id: "johnnie_walker", ingredient: "blended_scotch", brand: "尊尼获加", brandEn: "Johnnie Walker",
                    keywords: ["johnnie walker"]),
            Product(id: "jb", ingredient: "blended_scotch", brand: "珍宝", brandEn: "J&B Rare", keywords: ["j&b"]),
            Product(id: "campari", ingredient: "campari", brand: "金巴利", brandEn: "Campari", keywords: ["campari"]),
            Product(id: "jiangxiaobai", ingredient: "light_aroma_baijiu", brand: "江小白", brandEn: "Jiang Xiaobai",
                    keywords: ["jiangxiaobai", "江小白"]),
            Product(id: "monin_grenadine", ingredient: "grenadine", brand: "莫林红石榴糖浆", brandEn: "Monin Grenadine",
                    keywords: ["monin", "莫林", "monin grenadine", "莫林红石榴"]),
            Product(id: "monin_pure_cane", ingredient: "simple_syrup", brand: "莫林纯蔗糖糖浆", brandEn: "Monin Pure Cane Sugar",
                    keywords: ["monin", "莫林", "monin pure cane", "莫林纯蔗糖"]),
            Product(id: "angostura_aromatic", ingredient: "angostura_bitters", brand: "安格斯特拉苦精",
                    brandEn: "Angostura Aromatic Bitters", keywords: ["angostura", "安格斯特拉"]),
            Product(id: "angostura_orange", ingredient: "orange_bitters", brand: "安格斯特拉橙味苦精",
                    brandEn: "Angostura Orange Bitters", keywords: ["angostura", "安格斯特拉", "angostura orange", "安格斯特拉橙"]),
            Product(id: "genki_forest", ingredient: "flavored_sparkling_water", brand: "元气森林气泡水",
                    brandEn: "Genki Forest Sparkling Water", keywords: ["元气森林"]),
            Product(id: "dongfangshuye_oolong", ingredient: "oolong_tea", brand: "东方树叶乌龙茶", brandEn: "Oriental Leaf Oolong Tea",
                    keywords: ["东方树叶乌龙"]),
        ],
        recipes: []
    )

    private static func spirit(
        _ id: IngredientID, _ name: String, _ nameEn: String, parent: IngredientID? = nil, aliases: [String] = []
    ) -> Ingredient {
        Ingredient(id: id, name: name, nameEn: nameEn, kind: .spirit, parent: parent, abv: 0.4, aliases: aliases,
                   vessel: .tallBottle, color: "#FFFFFF")
    }

    private static func item(
        _ id: IngredientID, _ name: String, _ nameEn: String, _ kind: IngredientKind, aliases: [String] = []
    ) -> Ingredient {
        Ingredient(id: id, name: name, nameEn: nameEn, kind: kind, aliases: aliases, vessel: .smallBottle, color: "#FFFFFF")
    }
}
