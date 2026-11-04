import Foundation

public struct UDPPacket: Equatable {
    public var src: [UInt8]
    public var dst: [UInt8]
    public var srcPort: UInt16
    public var dstPort: UInt16
    public var payload: [UInt8]
}

/// IPv4 + UDP framing for packets read from a packet-tunnel flow. IPv6 and fragments are not handled in this version.
public enum IPPacket {
    /// Parse an unfragmented IPv4 UDP packet. nil for anything else.
    public static func parseUDP4(_ p: [UInt8]) -> UDPPacket? {
        guard p.count >= 28, p[0] >> 4 == 4 else { return nil }
        let ihl = Int(p[0] & 0x0F) * 4
        guard ihl >= 20, p.count >= ihl + 8, p[9] == 17 else { return nil }
        let total = Int(p[2]) << 8 | Int(p[3])
        let frag = (UInt16(p[6]) << 8 | UInt16(p[7])) & 0x3FFF
        guard frag == 0, total <= p.count, total >= ihl + 8 else { return nil }
        let udpLen = Int(p[ihl + 4]) << 8 | Int(p[ihl + 5])
        guard udpLen >= 8, ihl + udpLen <= total else { return nil }
        return UDPPacket(src: Array(p[12..<16]), dst: Array(p[16..<20]),
                         srcPort: UInt16(p[ihl]) << 8 | UInt16(p[ihl + 1]),
                         dstPort: UInt16(p[ihl + 2]) << 8 | UInt16(p[ihl + 3]),
                         payload: Array(p[(ihl + 8)..<(ihl + udpLen)]))
    }

    /// Build an IPv4 UDP packet (no options, DF set, TTL 64). The UDP checksum is left 0, which IPv4 allows.
    public static func buildUDP4(src: [UInt8], dst: [UInt8], srcPort: UInt16, dstPort: UInt16, payload: [UInt8]) -> [UInt8] {
        let total = 20 + 8 + payload.count
        var h = [UInt8]()
        h.append(contentsOf: [0x45, 0])                                  // IPv4, 20-byte header, no DSCP
        h.append(UInt8(total >> 8)); h.append(UInt8(total & 0xFF))
        h.append(contentsOf: [0, 0, 0x40, 0])                            // id 0, DF set, no fragment offset
        h.append(contentsOf: [64, 17, 0, 0])                             // TTL, UDP, checksum placeholder
        h.append(contentsOf: src); h.append(contentsOf: dst)
        let c = checksum(h[0..<20])
        h[10] = UInt8(c >> 8); h[11] = UInt8(c & 0xFF)
        let udpLen = 8 + payload.count
        var u = [UInt8]()
        u.append(UInt8(srcPort >> 8)); u.append(UInt8(srcPort & 0xFF))
        u.append(UInt8(dstPort >> 8)); u.append(UInt8(dstPort & 0xFF))
        u.append(UInt8(udpLen >> 8)); u.append(UInt8(udpLen & 0xFF))
        u.append(contentsOf: [0, 0])                                     // UDP checksum 0: allowed for IPv4
        return h + u + payload
    }

    /// The reply to a UDP packet: addresses and ports swapped.
    public static func reply(to req: UDPPacket, payload: [UInt8]) -> [UInt8] {
        return buildUDP4(src: req.dst, dst: req.src, srcPort: req.dstPort, dstPort: req.srcPort, payload: payload)
    }

    /// RFC 1071 internet checksum.
    public static func checksum(_ bytes: ArraySlice<UInt8>) -> UInt16 {
        var sum: UInt32 = 0
        var i = bytes.startIndex
        while i + 1 < bytes.endIndex {
            sum += UInt32(bytes[i]) << 8 | UInt32(bytes[i + 1])
            i += 2
        }
        if i < bytes.endIndex { sum += UInt32(bytes[i]) << 8 }
        while sum >> 16 != 0 { sum = (sum & 0xFFFF) + (sum >> 16) }
        return ~UInt16(sum & 0xFFFF)
    }
}
