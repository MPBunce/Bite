import Foundation

enum APIKeys {
    /// USDA FoodData Central key, injected at build time from Config/Secrets.xcconfig
    /// (git-ignored) via the USDAAPIKey Info.plist entry. Falls back to the public,
    /// heavily rate-limited DEMO_KEY when no personal key is set.
    static let usda: String = {
        let key = (Bundle.main.object(forInfoDictionaryKey: "USDAAPIKey") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return key.isEmpty || key.hasPrefix("$(") || key == "paste-your-key-here" ? "DEMO_KEY" : key
    }()
}
