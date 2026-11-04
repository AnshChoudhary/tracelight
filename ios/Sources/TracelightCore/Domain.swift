import Foundation

/// Hostname helpers. Ports of tracelight/mapdb.py (clean_domain, registrable_label, is_lookalike) and
/// tracelight/privacy_report.py (registrable).
public enum Domain {
    static let lookalikeTokens: Set<String> = ["plus", "mod", "gb", "hack", "hacks", "free", "download", "apk", "unofficial", "clone"]
    static let secondLevel: Set<String> = ["co", "com", "net", "org", "gov", "ac", "edu"]
    static let registrableSecondLevel: Set<String> = ["co", "com", "org", "net"]

    private static func isLabelChar(_ c: Character) -> Bool {
        return (c >= "a" && c <= "z") || (c >= "0" && c <= "9") || c == "_" || c == "-"
    }

    /// Two or more labels of [a-z0-9_-], none starting or ending with '-'.
    static func isHost(_ d: String) -> Bool {
        let labels = d.split(separator: ".", omittingEmptySubsequences: false)
        if labels.count < 2 { return false }
        for label in labels {
            guard let first = label.first, let last = label.last else { return false }
            if first == "-" || last == "-" { return false }
            for c in label where !isLabelChar(c) { return false }
        }
        return true
    }

    /// Normalise a map domain. nil for junk (single labels, service records, bad characters).
    public static func clean(_ raw: String) -> String? {
        var d = raw.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? ""
        d = d.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        while d.hasSuffix(".") { d.removeLast() }
        for p in ["*.", "."] where d.hasPrefix(p) { d.removeFirst(p.count) }
        if !isHost(d) || d.hasSuffix(".local") { return nil }
        return d
    }

    /// The registrable domain, using the same simple rule as the Python reference.
    public static func registrable(_ host: String) -> String {
        let parts = host.split(separator: ".", omittingEmptySubsequences: false).map(String.init)
        if parts.count >= 3 && registrableSecondLevel.contains(parts[parts.count - 2]) {
            return parts.suffix(3).joined(separator: ".")
        }
        return parts.suffix(2).joined(separator: ".")
    }

    public static func registrableLabel(_ domain: String) -> String {
        let parts = domain.split(separator: ".", omittingEmptySubsequences: false).map(String.init)
        if parts.count >= 3 && secondLevel.contains(parts[parts.count - 2]) { return parts[parts.count - 3] }
        return parts.count >= 2 ? parts[parts.count - 2] : parts[0]
    }

    /// Label contains the app key plus a 'plus/mod/gb/...' token, e.g. whatsapp-plus.info.
    public static func isLookalike(app: String, domain: String) -> Bool {
        let label = registrableLabel(domain)
        if app.isEmpty || label.range(of: app) == nil || label == app { return false }
        let tokens = label.split(whereSeparator: { "-_0123456789".contains($0) }).map(String.init)
        return tokens.contains(where: { lookalikeTokens.contains($0) })
    }
}
