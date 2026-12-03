import Foundation

/// When to ask for an App Store rating: once, as a new entry with four stars or more is saved, from the third entry on.
/// Never during UI tests, where the system would put its sheet over the flows being tested.
enum ReviewPrompt {
    static let askedKey = "askedForReview"

    static func shouldAsk(rating: Int, entries: Int, defaults: UserDefaults = .standard,
                          arguments: [String] = ProcessInfo.processInfo.arguments) -> Bool {
        #if DEBUG
        guard !arguments.contains("-ui-testing") else { return false }
        #endif
        return rating >= 4 && entries >= 3 && !defaults.bool(forKey: askedKey)
    }
}
