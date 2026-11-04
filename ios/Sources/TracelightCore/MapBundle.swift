import Foundation

public struct AppMeta: Codable, Equatable {
    public var name: String?
    public var androidPackage: String?
    public var iosBundle: String?
    public var family: String?
    public var firstPartyHints: [String]?
    public var provisional: Bool?

    enum CodingKeys: String, CodingKey {
        case name, family, provisional
        case androidPackage = "android_package"
        case iosBundle = "ios_bundle"
        case firstPartyHints = "first_party_hints"
    }
}

public struct AppsFile: Codable {
    public var platform: [String]?
    public var apps: [String: AppMeta]
}

/// The versioned map bundle the app updates from (see tracelight/mapbundle.py). Rows are arrays of strings:
/// rows [app, domain, source, license], sdk [domain, category, label, source, license], usage [domain, n_apps, n_contexts].
public struct MapBundle: Codable {
    public var format: Int
    public var version: String
    public var apps: AppsFile
    public var rows: [[String]]
    public var sdk: [[String]]
    public var usage: [[String]]
    public var sha256: String

    public static func load(data: Data) throws -> MapBundle {
        return try JSONDecoder().decode(MapBundle.self, from: data)
    }
}
