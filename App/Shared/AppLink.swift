import Foundation

/// Deep links shared by the widget and the app.
enum AppLink {
    static let scheme = "xiaojiudan"
    static let website = URL(string: "https://menulet.app")!

    static func recipe(_ id: String) -> URL { URL(string: "\(scheme)://recipe/\(id)")! }
    static func tab(_ name: String) -> URL { URL(string: "\(scheme)://tab/\(name)")! }

    static func publicRecipe(_ id: String) -> URL? {
        guard isRecipeID(id) else { return nil }
        return website.appendingPathComponent("r").appendingPathComponent(id)
    }

    /// The recipe id in a recipe link, if any.
    static func recipeID(in url: URL) -> String? {
        if url.scheme?.lowercased() == "https" {
            guard url.host()?.lowercased() == "menulet.app", url.user == nil, url.password == nil,
                  url.port == nil || url.port == 443 else { return nil }
            guard let path = URLComponents(url: url, resolvingAgainstBaseURL: false)?.percentEncodedPath else { return nil }
            let parts = path.split(separator: "/", omittingEmptySubsequences: false)
            guard parts.count == 3, parts[0].isEmpty, parts[1] == "r",
                  isRecipeID(String(parts[2])) else { return nil }
            return String(parts[2])
        }
        return value(in: url, host: "recipe")
    }

    /// `xiaojiudan://tab/<menu|tonight|cabinet|journal|search>`; "tonight" opens 今晚能调 on 酒单.
    static func tabName(in url: URL) -> String? { value(in: url, host: "tab") }

    /// `xiaojiudan://follow/<recipe id>` opens follow-along mode.
    static func followID(in url: URL) -> String? { value(in: url, host: "follow") }

    /// Screenshot navigation, one-based in the URL; production links always begin with preparation.
    static func followStep(in url: URL) -> Int? {
        guard followID(in: url) != nil,
              let raw = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "step" })?.value,
              let step = Int(raw), (1...100).contains(step) else { return nil }
        return step - 1
    }

    private static func value(in url: URL, host: String) -> String? {
        guard url.scheme == scheme, url.host() == host else { return nil }
        let id = url.lastPathComponent
        return id.isEmpty || id == "/" ? nil : id
    }

    private static func isRecipeID(_ id: String) -> Bool {
        !id.isEmpty && id.utf8.allSatisfy { (97...122).contains($0) || (48...57).contains($0) || $0 == 95 }
    }
}
