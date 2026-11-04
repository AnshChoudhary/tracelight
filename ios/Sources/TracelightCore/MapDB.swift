import Foundation

public enum HitKind: String, Codable {
    case unique, shared, sdk, platform, lookalike, learned
}

public struct Hit: Equatable {
    public let matched: String
    public let kind: HitKind
    public let owners: [String]
    public let weight: Double
    public let label: String?
    public let category: String?
}

/// Domain-to-app map. Port of tracelight/mapdb.py (MapDB). Ownership rules:
///  - a domain is unique if exactly one non-platform app owns it; platform keys never own a domain for identification
///  - lookalike domains (whatsapp-plus.info) own nothing; shared SDK domains never identify an app
///  - on a longest-suffix match, an SDK entry wins over an app entry of the same length
public final class MapDB {
    public private(set) var platform: Set<String>
    public private(set) var appsMeta: [String: AppMeta]
    private var listed: [String: Set<String>] = [:]
    private var flagged: [String: Set<String>] = [:]
    private var ownersCache: [String: [String]] = [:]
    public private(set) var sdk: [String: (category: String, label: String)] = [:]
    /// On-device learned overlay: domain -> app. Corroborates only, never identifies an app.
    public var learned: [String: String] = [:]

    public init(platform: [String] = [], apps: [String: AppMeta] = [:]) {
        self.platform = Set(platform)
        self.appsMeta = apps
    }

    public convenience init(bundle: MapBundle) {
        self.init(platform: bundle.apps.platform ?? [], apps: bundle.apps.apps)
        for r in bundle.rows where r.count >= 2 { _ = add(app: r[0], domain: r[1]) }
        for r in bundle.sdk where r.count >= 3 {
            if let d = Domain.clean(r[0]) { sdk[d] = (category: r[1], label: r[2]) }
        }
    }

    @discardableResult
    public func add(app: String, domain: String) -> Bool {
        guard let d = Domain.clean(domain), !app.trimmingCharacters(in: .whitespaces).isEmpty else { return false }
        let key = app.trimmingCharacters(in: .whitespaces)
        listed[d, default: []].insert(key)
        if Domain.isLookalike(app: key, domain: d) { flagged[d, default: []].insert(key) }
        ownersCache.removeAll()
        return true
    }

    public func owners(of domain: String) -> [String] {
        if let c = ownersCache[domain] { return c }
        var result: [String] = []
        if let apps = listed[domain] {
            let bad = flagged[domain] ?? []
            result = apps.filter { !bad.contains($0) && !platform.contains($0) }.sorted()
        }
        ownersCache[domain] = result
        return result
    }

    public func weight(of domain: String) -> Double {
        if sdk[domain] != nil { return 0 }
        let o = owners(of: domain)
        return o.isEmpty ? 0 : 1.0 / Double(o.count)
    }

    public func displayName(_ app: String) -> String { appsMeta[app]?.name ?? app }

    /// Longest-suffix lookup. nil when the host matches nothing.
    public func lookup(_ host: String) -> Hit? {
        var h = host.lowercased()
        while h.hasSuffix(".") { h.removeLast() }
        let labels = h.split(separator: ".", omittingEmptySubsequences: false).map(String.init)
        if labels.count < 2 { return nil }
        for i in 0..<(labels.count - 1) {
            let cand = labels[i...].joined(separator: ".")
            if let s = sdk[cand] {
                return Hit(matched: cand, kind: .sdk, owners: [], weight: 0, label: s.label, category: s.category)
            }
            if let app = learned[cand], listed[cand] == nil {
                return Hit(matched: cand, kind: .learned, owners: [app], weight: 0, label: nil, category: nil)
            }
            if listed[cand] != nil {
                let o = owners(of: cand)
                if !o.isEmpty {
                    return Hit(matched: cand, kind: o.count == 1 ? .unique : .shared, owners: o,
                               weight: 1.0 / Double(o.count), label: nil, category: nil)
                }
                return Hit(matched: cand, kind: flagged[cand] != nil ? .lookalike : .platform, owners: [], weight: 0, label: nil, category: nil)
            }
        }
        return nil
    }
}
