import Foundation

public enum FilterAction {
    /// Answer locally with this IP packet and log the entry.
    case block(reply: [UInt8], entry: LogEntry)
    /// Send `request.payload` to the upstream resolver, wrap its answer with IPPacket.reply(to: request, ...), log the entry (if any).
    case forward(request: UDPPacket, entry: LogEntry?)
    /// Not for us (wrong address or port, not UDP/IPv4): leave it alone.
    case pass
}

/// Decides what to do with one packet read from the tunnel. Only packets to the tunnel's fake DNS address on port 53 are handled.
public struct DNSFilter {
    public let dnsAddress: [UInt8]
    public let blocklist: Blocklist
    public let blockMode: DNSBlockMode

    public init(dnsAddress: [UInt8], blocklist: Blocklist, blockMode: DNSBlockMode = .nullIP) {
        self.dnsAddress = dnsAddress; self.blocklist = blocklist; self.blockMode = blockMode
    }

    public func handle(packet: [UInt8], now: Double = Date().timeIntervalSince1970) -> FilterAction {
        guard let udp = IPPacket.parseUDP4(packet), udp.dst == dnsAddress, udp.dstPort == 53 else { return .pass }
        guard let q = DNS.parseQuery(udp.payload) else {
            return .forward(request: udp, entry: nil)          // unusual query: let it resolve, but we cannot judge or log it
        }
        if blocklist.isBlocked(q.name) {
            let answer = DNS.blockedResponse(query: udp.payload, question: q, mode: blockMode)
            return .block(reply: IPPacket.reply(to: udp, payload: answer), entry: LogEntry(ts: now, domain: q.name, blocked: true))
        }
        return .forward(request: udp, entry: LogEntry(ts: now, domain: q.name, blocked: false))
    }
}
