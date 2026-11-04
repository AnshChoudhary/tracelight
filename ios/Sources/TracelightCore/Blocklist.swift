import Foundation

/// Suffix blocklist: blocking `doubleclick.net` also blocks `ad.doubleclick.net`.
public struct Blocklist {
    private let domains: Set<String>

    public init(domains: [String]) {
        self.domains = Set(domains.compactMap { Domain.clean($0) })
    }

    public var count: Int { return domains.count }

    /// The domain that caused the block, or nil if the host is not blocked.
    public func matchingEntry(_ host: String) -> String? {
        var h = host.lowercased()
        while h.hasSuffix(".") { h.removeLast() }
        let labels = h.split(separator: ".", omittingEmptySubsequences: false).map(String.init)
        if labels.count < 2 { return nil }
        for i in 0..<(labels.count - 1) {
            let cand = labels[i...].joined(separator: ".")
            if domains.contains(cand) { return cand }
        }
        return nil
    }

    public func isBlocked(_ host: String) -> Bool { return matchingEntry(host) != nil }

    /// Ad and tracker hostnames from the map bundle's SDK list. Categories that apps need to work (e.g. "backend") are not blocked.
    public static func fromBundle(_ bundle: MapBundle, categories: Set<String> = ["ads", "tracker", "attribution", "analytics"]) -> Blocklist {
        return Blocklist(domains: bundle.sdk.filter { $0.count >= 2 && categories.contains($0[1]) }.map { $0[0] })
    }
}
