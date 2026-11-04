import Foundation

public enum ScamLevel: String { case ok, warn, bad }

public struct ScamResult: Equatable {
    public let level: ScamLevel
    public let flags: [String]
}

/// On-device scam message heuristics. Port of scamCheck() in prototype/app.js (same checks, same order, same wording).
/// Nothing is uploaded. Not a guarantee: the UI says so.
public enum ScamCheck {
    private static func has(_ pattern: String, in text: String) -> Bool {
        return text.range(of: pattern, options: [.regularExpression]) != nil
    }

    private static let brands: [(name: String, domain: String)] = [
        ("emirates post", "emiratespost.ae"), ("dewa", "dewa.gov.ae"), ("aramex", "aramex.com"),
        ("etisalat", "etisalat.ae"), ("careem", "careem.com"),
    ]

    private static func titleCase(_ s: String) -> String {
        return s.split(separator: " ").map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined(separator: " ")
    }

    /// The host of the first http(s) link, lower-case, or "".
    static func host(of t: String) -> String {
        guard let r = t.range(of: "https?://[^/\\s?#]+", options: .regularExpression) else { return "" }
        let url = String(t[r])
        return String(url[url.range(of: "://")!.upperBound...])
    }

    public static func check(_ text: String) -> ScamResult {
        let t = text.lowercased()
        var flags: [String] = []
        let host = ScamCheck.host(of: t)
        if has("https?://(bit\\.ly|tinyurl\\.com|t\\.co|cutt\\.ly|rb\\.gy|is\\.gd)", in: t) { flags.append("A shortened link hides where it really goes.") }
        if has("https?://\\d+\\.\\d+\\.\\d+\\.\\d+", in: t) { flags.append("The link points to a bare IP address.") }
        if t.contains("xn--") { flags.append("The address uses look-alike characters.") }
        if t.contains("http://") { flags.append("The link isn’t encrypted (http).") }
        if has("(urgent|suspend|verify your|final notice|within 24|act now|prize|claim your|unpaid|customs fee|delivery fee|fine)", in: t) {
            flags.append("It pushes you to act fast or pay a small fee.")
        }
        var mismatch = false
        for b in brands where !host.isEmpty && t.contains(b.name) && !host.hasSuffix(b.domain) {
            mismatch = true
            flags.append("It says it’s from \(titleCase(b.name)), but the link isn’t \(b.domain).")
        }
        let level: ScamLevel = (mismatch || flags.count >= 2) ? .bad : (flags.count == 1 ? .warn : .ok)
        return ScamResult(level: level, flags: flags)
    }
}
