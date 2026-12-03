import Foundation
import Testing
@testable import Xiaojiudan

@Suite struct ReviewPromptTests {
    private func defaults() -> UserDefaults {
        let name = "ReviewPromptTests." + UUID().uuidString
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test func asksOnceForAFourStarThirdEntry() {
        let defaults = defaults()
        #expect(!ReviewPrompt.shouldAsk(rating: 5, entries: 2, defaults: defaults, arguments: []))
        #expect(!ReviewPrompt.shouldAsk(rating: 3, entries: 3, defaults: defaults, arguments: []))
        #expect(ReviewPrompt.shouldAsk(rating: 4, entries: 3, defaults: defaults, arguments: []))
        // A third entry rated lower doesn't use the one ask up; a later one rated well still can.
        #expect(ReviewPrompt.shouldAsk(rating: 5, entries: 7, defaults: defaults, arguments: []))
        defaults.set(true, forKey: ReviewPrompt.askedKey)
        #expect(!ReviewPrompt.shouldAsk(rating: 5, entries: 8, defaults: defaults, arguments: []))
    }

    @Test func neverDuringUITests() {
        #expect(!ReviewPrompt.shouldAsk(rating: 5, entries: 3, defaults: defaults(), arguments: ["-ui-testing"]))
    }
}
