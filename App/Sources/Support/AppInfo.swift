import Foundation

/// The app's name and version as letters and exports write them.
enum AppInfo {
    /// e.g. "1.0 (12)".
    static let version: String = {
        let info = Bundle.main.infoDictionary
        return "\(info?["CFBundleShortVersionString"] as? String ?? "1.0") (\(info?["CFBundleVersion"] as? String ?? "1"))"
    }()

    /// "Menulet 1.0 (12)".
    static let title = "Menulet \(version)"

    /// App Store Connect supplies this numeric ID after the app record is created.
    /// A missing ID hides the manual review link; a StoreKit prompt cannot guarantee a response to a tap.
    static var reviewURL: URL? {
        guard let id = Bundle.main.object(forInfoDictionaryKey: "AppStoreID") as? String,
              !id.isEmpty, id.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
        return URL(string: "https://apps.apple.com/app/id\(id)?action=write-review")
    }
}
