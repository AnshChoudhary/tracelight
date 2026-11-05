import Foundation

/// Constants and paths shared by the app and the tunnel extension. Bundle identifiers and the App Group are placeholders
/// until the final name and the Apple Developer (organization) account exist.
public enum TracelightShared {
    public static let appGroup = "group.app.tracelight.ios"
    public static let appBundleID = "app.tracelight.ios"
    public static let tunnelBundleID = "app.tracelight.ios.tunnel"
    /// The tunnel's fake DNS server. Only this address is routed into the tunnel, so no other traffic enters it.
    public static let tunnelDNSAddress: [UInt8] = [10, 255, 0, 1]
    public static let tunnelLocalAddress = "10.255.0.2"
    public static let tunnelDNSString = "10.255.0.1"

    /// Settings shared by the app and the tunnel extension (App Group defaults).
    public static var defaults: UserDefaults { return UserDefaults(suiteName: appGroup) ?? .standard }

    public static var resolverChoice: ResolverChoice {
        get { return ResolverChoice(rawValue: defaults.string(forKey: "resolver") ?? "") ?? .network }
        set { defaults.set(newValue.rawValue, forKey: "resolver") }
    }

    public static func logURL() -> URL? {
        return FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup)?.appendingPathComponent("lookups.jsonl")
    }
}
