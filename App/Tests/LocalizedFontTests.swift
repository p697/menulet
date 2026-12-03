import Catalog
import CoreText
import Ink
import Testing
import UIKit

struct LocalizedFontTests {
    @Test func bodyFontsContainEachSupportedScript() throws {
        let samples = [
            "en": "Cocktails", "zh-Hans": "鸡尾酒单龙舌兰柠檬", "zh-Hant": "雞尾酒單龍舌蘭檸檬",
            "ja": "カクテル材料を準備", "ko": "칵테일 재료 준비", "de": "Zubehör süß",
            "es": "¿Cócteles piña?", "tr": "İçindekiler şişe ağı", "fr-FR": "Ingrédients glacés œuf",
            "pt-BR": "Açúcar limão", "ru-RU": "Ингредиенты", "uk-UA": "Інгредієнти",
            "vi-VN": "Nguyên liệu đường", "th-TH": "ส่วนผสมค็อกเทล", "hi-IN": "कॉकटेल सामग्री",
            "es-419": "Cócteles piña", "it-IT": "Ingredienti caffè", "pt-PT": "Açúcar limão",
            "ar": "مكونات المشروبات"
        ]
        InkFonts.register()
        // Bold Text picks heavier faces; they have to be on the phone too.
        defer { InkFont.boldText = false }
        for language in L10n.languages {
            try L10n.$override.withValue(language.id) {
                InkFont.boldText = false
                let regular = [InkFont.bodyFace, InkFont.nameFace]
                InkFont.boldText = true
                for name in regular + [InkFont.bodyFace, InkFont.nameFace] {
                    _ = try #require(UIFont(name: name, size: 16), "Missing font: \(name)")
                    let text = try #require(samples[language.id])
                    var characters = Array(text.utf16)
                    var glyphs = [CGGlyph](repeating: 0, count: characters.count)
                    let font = CTFontCreateWithName(name as CFString, 16, nil)
                    #expect(CTFontGetGlyphsForCharacters(font, &characters, &glyphs, characters.count), "Missing glyph in \(language.id) \(name): \(text)")
                }
            }
        }
    }
}
