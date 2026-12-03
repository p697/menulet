import Foundation
import Testing
@testable import Ink

struct ChineseLineBreaksTests {
    private let joiner = "\u{2060}"

    private func glued(_ word: String) -> String { word.map(String.init).joined(separator: joiner) }

    @Test func punctuationNeverStartsALine() {
        for setting in ChineseLineBreaks("方糖放进杯底，滴上苦精和几滴清水，压碎化开。", keeping: []).settings {
            let characters = Array(setting.text)
            for (i, character) in characters.enumerated() where character == "，" || character == "。" {
                #expect(characters[i - 1] == Character(joiner))
            }
        }
    }

    @Test func keptWordsAndNumbersStayWhole() {
        let settings = ChineseLineBreaks("沿杯壁缓缓倒入红石榴糖浆，搅拌约 20 秒。", keeping: ["红石榴糖浆"]).settings
        for setting in settings {
            #expect(setting.text.contains(glued("红石榴糖浆")))
            #expect(setting.text.contains("约\u{A0}20\u{A0}秒"))
        }
    }

    /// From whole clauses kept on one line down to only what must never break.
    @Test func settingsGoFromWholeClausesDown() {
        let settings = ChineseLineBreaks("方糖放进杯底，滴上苦精和几滴清水，压碎化开。", keeping: []).settings
        #expect(settings.count == 4)
        #expect(settings.first?.text == glued("方糖放进杯底，滴上苦精和几滴清水，压碎化开。").replacingOccurrences(of: "，\(joiner)", with: "，"))
        #expect(settings.first?.widest.hasPrefix("滴上苦精和几滴清水，") == true)
        // Even the last keeps a clause's first two and last two characters together.
        #expect(settings.last?.text.contains(glued("滴上")) == true)
        #expect(settings.last?.text.contains(glued("清水，")) == true)
    }
}
