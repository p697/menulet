import Foundation

/// The capture API receives only these events. No automatic screen, interaction or replay collection.
@MainActor
enum ProductAnalytics {
    enum Event: String {
        case opened = "app_opened"
        case onboarding = "onboarding_completed"
        case recipe = "first_recipe_viewed"
        case journal = "journal_entry_created"
        case paywall = "paywall_viewed"
        case checkout = "checkout_started"
        case purchased = "purchase_completed"
    }

    private static var seen = Set<Event>()
    private static var inFlight = 0
    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.httpShouldSetCookies = false
        config.timeoutIntervalForResource = 10
        return URLSession(configuration: config)
    }()

    static func capture(_ event: Event) {
        #if !DEBUG && !targetEnvironment(simulator)
        guard let token = Bundle.main.object(forInfoDictionaryKey: "MenuletPostHogToken") as? String,
              token.hasPrefix("phc_"), inFlight < 8 else { return }
        if event == .opened || event == .recipe || event == .paywall {
            guard seen.insert(event).inserted else { return }
        }
        let defaults = UserDefaults.standard
        let key = "menulet.analyticsID"
        let id: String
        if let existing = defaults.string(forKey: key) { id = existing }
        else { id = UUID().uuidString; defaults.set(id, forKey: key) }
        var request = URLRequest(url: URL(string: "https://us.i.posthog.com/i/v0/e/")!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let properties: [String: Any] = ["distinct_id": id, "platform": "ios", "$process_person_profile": false,
                                         "$geoip_disable": true, "app_version": Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""]
        request.httpBody = try? JSONSerialization.data(withJSONObject: [
            "api_key": token, "event": event.rawValue, "properties": properties
        ])
        inFlight += 1
        Task {
            defer { inFlight -= 1 }
            _ = try? await session.data(for: request)
        }
        #endif
    }
}
