import Foundation

/// Where allowed lookups are sent. The default is the network's own DNS, so no new company sees the hostnames.
public enum ResolverChoice: String, CaseIterable, Codable {
    case network, cloudflare, quad9

    public var title: String {
        switch self {
        case .network: return "Your network’s DNS"
        case .cloudflare: return "Cloudflare (encrypted)"
        case .quad9: return "Quad9 (encrypted)"
        }
    }

    public var detail: String {
        switch self {
        case .network: return "Same as without Tracelight: whoever runs your Wi-Fi or mobile network sees the lookups we let through. Nobody new does."
        case .cloudflare: return "Lookups are encrypted on the way out, but Cloudflare sees every hostname."
        case .quad9: return "Lookups are encrypted on the way out, but Quad9 sees every hostname. Quad9 also blocks known malware domains."
        }
    }
}

/// One place an allowed lookup can be sent. DoH endpoints use IP addresses on purpose: a hostname would have to be resolved
/// through our own tunnel DNS, which would loop.
public enum Upstream: Equatable {
    case udp(String)     // IPv4 address, port 53
    case doh(String)     // https URL (DNS over HTTPS, RFC 8484)
}

public enum Resolvers {
    /// Upstreams to try, in order. Empty means "none available": the caller must say so, not fall back silently.
    public static func upstreams(for choice: ResolverChoice, networkServers: [String],
                                 ownAddress: String = TracelightShared.tunnelDNSString) -> [Upstream] {
        switch choice {
        case .network: return usableNetworkServers(networkServers, ownAddress: ownAddress).map { Upstream.udp($0) }
        case .cloudflare: return [.doh("https://1.1.1.1/dns-query"), .doh("https://1.0.0.1/dns-query")]
        case .quad9: return [.doh("https://9.9.9.9/dns-query"), .doh("https://149.112.112.112/dns-query")]
        }
    }

    /// Keep plain IPv4 resolvers that are really the network's: not our own tunnel address, not loopback, link-local,
    /// multicast or unspecified. IPv6 resolvers are not supported yet and are dropped. Order kept, duplicates removed.
    public static func usableNetworkServers(_ raw: [String], ownAddress: String = TracelightShared.tunnelDNSString) -> [String] {
        var seen = Set<String>()
        var out: [String] = []
        for s in raw {
            let a = s.trimmingCharacters(in: .whitespaces)
            guard let o = octets(a), a != ownAddress, !seen.contains(a) else { continue }
            if o[0] == 0 || o[0] == 127 || o[0] >= 224 || (o[0] == 169 && o[1] == 254) { continue }
            seen.insert(a)
            out.append(a)
        }
        return out
    }

    static func octets(_ s: String) -> [Int]? {
        let parts = s.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 4 else { return nil }
        var out: [Int] = []
        for p in parts {
            guard !p.isEmpty, p.count <= 3, p.allSatisfy({ $0.isNumber }), let v = Int(p), v <= 255 else { return nil }
            out.append(v)
        }
        return out
    }
}
