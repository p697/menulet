import Foundation

/// Bundled bottle portraits produced in reviewed contact sheets. Identity is independent of display language.
public enum BottleArtwork: String, CaseIterable, Sendable {
    case bombay_sapphire, tanqueray_london_dry, hendricks, absolut, bacardi_carta_blanca
    case jack_daniels_old_no7, makers_mark, cointreau, campari, angostura_aromatic

    case beefeater, gordons_london_dry, roku, monkey_47, grey_goose, belvedere
    case havana_club_3, captain_morgan_spiced, appleton_signature, patron_silver, jose_cuervo_especial_gold, olmeca_blanco
    case jameson, johnnie_walker_black, jim_beam_white, bulleit_bourbon, glenfiddich_12, macallan_12_double_cask
    case aperol, baileys, kahlua, jagermeister, malibu, chambord
    case tanqueray_no_ten, ki_no_bi, the_botanist, gin_mare, plymouth, sipsmith
    case smirnoff, ketel_one, ciroc, stolichnaya, skyy, titos
    case bacardi_carta_negra, bacardi_carta_oro, havana_club_7, diplomatico_reserva, zacapa_23, kraken
    case jose_cuervo_especial_silver, patron_reposado, don_julio_blanco, don_julio_reposado, espolon_blanco, del_maguey_vida
    case wild_turkey_101, buffalo_trace, woodford_reserve, four_roses, bulleit_rye, sazerac_rye
    case johnnie_walker_red, chivas_12, monkey_shoulder, glenlivet_12, laphroaig_10, ardbeg_10
    case suntory_kakubin, suntory_toki, hibiki_harmony, yamazaki_12, nikka_from_the_barrel, kavalan_classic
    case hennessy_vs, hennessy_vsop, hennessy_xo, martell_vsop, remy_martin_vsop, remy_martin_xo
    case grand_marnier, bols_blue_curacao, luxardo_maraschino, cherry_heering, st_germain, midori
    case fernet_branca, averna, amaro_montenegro, amaro_nonino, cynar, green_chartreuse
    case benedictine, drambuie, galliano, disaronno, frangelico, pimms_no1_cup
    case martini_rosso, martini_extra_dry, dolin_dry, carpano_antica, cocchi_americano, lillet

    case dassai, hakutsuru, gekkeikan, kubota, juyondai, hakkaisan
    case choya_umeshu, meijian, bingqing, jinro_chamisul, jinro_green_grape, chum_churum
    case hongxing_erguotou, niulanshan_erguotou, jiangxiaobai, fenjiu, kinmen_kaoliang, moutai
    case moet_imperial, veuve_clicquot, dom_perignon, mumm, mionetto_prosecco, freixenet
    case schweppes_tonic, schweppes_ginger_ale, schweppes_soda_water, watsons_soda_water, watsons_tonic, watsons_ginger_ale
    case fever_tree_indian_tonic, fever_tree_mediterranean_tonic, fever_tree_ginger_beer, fever_tree_ginger_ale, fever_tree_soda_water, fever_tree_pink_grapefruit
    case coca_cola, coca_cola_zero, pepsi, sprite, seven_up, fanta_orange
    case perrier, san_pellegrino, canada_dry_ginger_ale, sanpellegrino_aranciata, sanpellegrino_limonata, schweppes_bitter_lemon
    case monin_pure_cane, monin_grenadine, monin_vanilla, monin_passion_fruit, monin_elderflower, monin_ginger
    case monin_raspberry, monin_orgeat, monin_green_mint, angostura_orange, peychauds, regans_orange
    case bitter_truth_peach, fee_brothers_peach, fee_brothers_old_fashion, fee_brothers_aztec, ocean_spray, tropicana
    case minute_maid_pulpy, vita_coco, yeshu_coconut, dongfangshuye_jasmine, suntory_oolong, yakult
    case gordons_pink, haymans_old_tom, malfy, nikka_coffey_gin, aviation_gin, seagrams_extra_dry_gin
    case absolut_citron, absolut_mandrin, absolut_vanilia, grey_goose_le_citron, russian_standard, beluga
    case bacardi_8, havana_club_especial, plantation_3_stars, plantation_oftd, sailor_jerry, casamigos_blanco
    case jim_beam_black, gentleman_jack, jack_daniels_honey, johnnie_walker_blue, johnnie_walker_green, chivas_18

    case johnnie_walker_double_black, johnnie_walker_gold, ballantines_finest, dewars_white_label, famous_grouse, royal_salute_21
    case glenmorangie_original, balvenie_12, highland_park_12, talisker_10, singleton_12, lagavulin_16
    case bowmore_12, bruichladdich_classic_laddie, jameson_black_barrel, bushmills_original, tullamore_dew, redbreast_12
    case hakushu_12, chita, nikka_yoichi, nikka_taketsuru, canadian_club, crown_royal
    case pierre_ferrand_dry_curacao, bols_triple_sec, bols_creme_de_cacao_white, bols_creme_de_menthe_green, bols_apricot_brandy, giffard_lichi_li
    case giffard_creme_de_cassis, giffard_creme_de_peche, kwai_feh, villa_massa, passoa, yellow_chartreuse
    case tia_maria, patron_xo_cafe, martini_bianco, martini_asti, cinzano_rosso, cinzano_extra_dry
    case cinzano_bianco, noilly_prat_dry, dolin_rouge, dolin_blanc, tio_pepe, angostura_cocoa
    case schweppes_plus_c, fever_tree_elderflower_tonic, mirinda, beibingyang, dayao, bingfeng
    case genki_forest_peach, genki_forest_calamansi, genki_forest_cucumber, genki_forest_grape, nongfu_c100, dongfangshuye_oolong
    case dongfangshuye_green, itoen_green_tea, vita_lemon_tea, master_kong_iced_tea, uni_president_iced_tea, calpis
    case freenow_coconut, kagome_tomato, xinyuanzhai, nescafe_silky_latte, telunsu, kara_coconut_cream

    case evan_williams, knob_creek, knob_creek_rye, elijah_craig, rittenhouse_rye, old_overholt
    case seagrams_7_crown, black_velvet, canadian_mist, fireball, southern_comfort, crown_royal_regal_apple
    case jb_rare, buchanans_12, old_parr_12, bells_original, grants_triple_wood, white_horse
    case oban_14, cardhu_12, glenfarclas_12, aberlour_12, dalmore_12, glendronach_12
    case martell_noblige, martell_cordon_bleu, remy_martin_club, remy_martin_1738, courvoisier_vsop, camus_vsop
    case finlandia, new_amsterdam_vodka, svedka, patron_anejo, olmeca_gold, hornitos_plata
    case hornitos_reposado, ej_brandy, christian_brothers, mekhong, sangsom, molinari_sambuca
    case mount_gay_eclipse, flor_de_cana_7, brugal_anejo, don_papa_7, ricard_pastis, capel_pisco
    case perrier_jouet, penfolds, lafite, yellow_tail, casillero_del_diablo, changyu_cabernet
    case great_wall_red, chandon_brut, ruinart_blanc_de_blancs, krug_grande_cuvee, roederer_collection, taittinger_brut_reserve
    case bollinger_special_cuvee, laurent_perrier_la_cuvee, cloudy_bay_sauvignon_blanc, oyster_bay_sauvignon_blanc, jacobs_creek_chardonnay, barefoot_moscato
    case torres_sangre_de_toro, yellow_tail_chardonnay, whispering_angel_rose, cote_des_roses, mateus_rose, nineteen_crimes_red
    case heineken_original, corona_extra, budweiser_original, stella_artois, guinness_draught, carlsberg_pilsner
    case asahi_super_dry, kirin_ichiban, sapporo_premium, tsingtao_premium, modelo_especial, singha_lager
    case tiger_lager, san_miguel_pale, hoegaarden_white, leffe_blonde, paulaner_weissbier, erdinger_weissbier
    case pilsner_urquell, becks_original, peroni_nastro_azzurro, kronenbourg_1664_blanc, angry_orchard, strongbow
    case red_bull_original, monster_original, dr_pepper_original, aw_root_beer, mountain_dew_original, diet_coke
    case pepsi_zero_sugar, bundaberg_ginger_beer, fentimans_tonic, q_tonic, topo_chico, fresca_grapefruit
    case squirt_grapefruit, orangina, hatakosen_ramune, pocari_sweat, gatorade_lemon_lime, lipton_lemon_iced_tea
    case snapple_peach_tea, arizona_green_tea, evian_water, fiji_water, welchs_grape, simply_lemonade

    /// Relative height on a shelf; a bitters bottle must not become a full-size spirit bottle.
    public var height: Double {
        switch self {
        case .hendricks, .cointreau, .roku, .monkey_47, .woodford_reserve, .midori, .amaro_nonino: 0.82
        case .makers_mark, .ki_no_bi, .gordons_london_dry, .appleton_signature, .bulleit_bourbon, .bulleit_rye, .hibiki_harmony, .chivas_12, .diplomatico_reserva, .amaro_montenegro, .grand_marnier, .drambuie: 0.92
        case .patron_silver, .patron_reposado, .don_julio_blanco, .don_julio_reposado, .hennessy_xo, .remy_martin_xo, .disaronno: 0.8
        case .chambord, .nikka_from_the_barrel: 0.7
        case .angostura_aromatic: 0.67
        case .yakult: 0.45
        case .yeshu_coconut: 0.56
        case .coca_cola, .coca_cola_zero, .pepsi, .sprite, .seven_up, .fanta_orange, .canada_dry_ginger_ale, .sanpellegrino_aranciata, .sanpellegrino_limonata: 0.58
        case .schweppes_tonic, .schweppes_ginger_ale, .schweppes_soda_water, .watsons_soda_water, .watsons_tonic, .watsons_ginger_ale, .angostura_orange, .peychauds, .regans_orange, .bitter_truth_peach, .fee_brothers_peach, .fee_brothers_old_fashion, .fee_brothers_aztec: 0.66
        case .fever_tree_indian_tonic, .fever_tree_mediterranean_tonic, .fever_tree_ginger_beer, .fever_tree_ginger_ale, .fever_tree_soda_water, .fever_tree_pink_grapefruit, .perrier, .schweppes_bitter_lemon, .jinro_chamisul, .jinro_green_grape, .chum_churum, .jiangxiaobai, .vita_coco: 0.72
        case .meijian, .choya_umeshu, .malfy, .aviation_gin: 0.82
        case .ocean_spray, .tropicana, .minute_maid_pulpy, .dongfangshuye_jasmine, .suntory_oolong, .moutai, .gentleman_jack, .chivas_18: 0.9
        case .mirinda: 0.58
        case .vita_lemon_tea, .kara_coconut_cream: 0.6
        case .angostura_cocoa, .schweppes_plus_c: 0.66
        case .beibingyang, .bingfeng, .xinyuanzhai, .telunsu: 0.7
        case .fever_tree_elderflower_tonic, .nescafe_silky_latte: 0.72
        case .patron_xo_cafe, .freenow_coconut: 0.8
        case .crown_royal, .bruichladdich_classic_laddie, .kwai_feh: 0.82
        case .royal_salute_21, .genki_forest_peach, .genki_forest_calamansi, .genki_forest_cucumber, .genki_forest_grape, .kagome_tomato: 0.85
        case .singleton_12, .tullamore_dew, .chita, .nikka_yoichi, .nikka_taketsuru, .pierre_ferrand_dry_curacao, .nongfu_c100, .dongfangshuye_oolong, .dongfangshuye_green, .itoen_green_tea, .master_kong_iced_tea, .uni_president_iced_tea, .calpis: 0.9
        case .dr_pepper_original, .aw_root_beer, .mountain_dew_original, .diet_coke, .pepsi_zero_sugar, .fresca_grapefruit, .squirt_grapefruit, .strongbow: 0.58
        case .asahi_super_dry, .kirin_ichiban, .sapporo_premium: 0.65
        case .red_bull_original: 0.68
        case .guinness_draught, .monster_original, .arizona_green_tea, .bundaberg_ginger_beer, .fentimans_tonic, .q_tonic, .topo_chico, .orangina, .hatakosen_ramune: 0.72
        case .knob_creek, .knob_creek_rye, .crown_royal_regal_apple, .old_parr_12, .cardhu_12, .patron_anejo, .don_papa_7, .mateus_rose: 0.8
        case .buchanans_12, .aberlour_12, .remy_martin_club, .camus_vsop, .ruinart_blanc_de_blancs, .pocari_sweat, .gatorade_lemon_lime, .lipton_lemon_iced_tea, .snapple_peach_tea, .evian_water, .fiji_water: 0.9
        case .heineken_original, .corona_extra, .budweiser_original, .stella_artois, .carlsberg_pilsner, .tsingtao_premium, .modelo_especial, .singha_lager, .tiger_lager, .san_miguel_pale, .hoegaarden_white, .leffe_blonde, .pilsner_urquell, .becks_original, .peroni_nastro_azzurro, .kronenbourg_1664_blanc, .angry_orchard: 0.78
        case .paulaner_weissbier, .erdinger_weissbier: 0.95
        default: 1
        }
    }
}

extension Product {
    public var artwork: BottleArtwork? { BottleArtwork(rawValue: id) }
}

extension Catalog {
    /// Whether two ingredients are the same thing at different levels of specificity.
    public func related(_ a: IngredientID, _ b: IngredientID) -> Bool {
        lineage(of: a).contains(b) || lineage(of: b).contains(a)
    }

    /// Exact names only: a bare family keyword must never turn a different release into the illustrated bottle.
    /// Existing free-form brand names remain untouched when there is no unambiguous match.
    public func product(brand: String?, ingredient: IngredientID, productID: String? = nil) -> Product? {
        if let productID {
            return products.first { $0.id == productID && related($0.ingredient, ingredient) }
        }
        guard let brand, !brand.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        let key = Self.productNameKey(brand)
        let matches = products.filter { product in
            related(product.ingredient, ingredient) &&
                [product.canonicalBrand, product.brand, product.brandEn].contains { Self.productNameKey($0) == key }
        }
        return matches.count == 1 ? matches[0] : nil
    }

    private static func productNameKey(_ name: String) -> String {
        name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .filter { $0.isLetter || $0.isNumber }
    }
}
