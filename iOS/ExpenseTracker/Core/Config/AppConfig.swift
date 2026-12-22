import Foundation

enum AppConfig {
    /// Resolution order: `API_BASE_URL` env var (Xcode scheme) → Info.plist → localhost.
    static var apiBaseURL: URL {
        if let raw = ProcessInfo.processInfo.environment["API_BASE_URL"], let url = URL(string: raw) { return url }
        if let raw = Bundle.main.object(forInfoDictionaryKey: "API_BASE_URL") as? String, let url = URL(string: raw) { return url }
        return URL(string: "http://localhost:8080")!
    }
}
