import Foundation

/// Compile-time identity shared by the app and its extension. Demo never joins
/// the production App Group or registers the production URL scheme.
nonisolated enum TogetherBuildIdentity {
    #if TOGETHER_DEMO
    static let appBundleIdentifier = "com.pigdog.Together.demo"
    static let appGroupIdentifier = "group.com.pigdog.together.demo"
    static let urlScheme = "together-demo"
    static let widgetKind = "com.pigdog.Together.demo.widgets.today-list"
    static let storeName = "TogetherDemo"
    #else
    static let appBundleIdentifier = "com.pigdog.Together"
    static let appGroupIdentifier = "group.com.pigdog.together.shared"
    static let urlScheme = "together"
    static let widgetKind = "com.pigdog.Together.widgets.today-list"
    static let storeName = "Together"
    #endif

    static func deepLink(_ path: String) -> URL {
        URL(string: "\(urlScheme)://\(path)")!
    }
}
