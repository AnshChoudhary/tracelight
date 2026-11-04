import Foundation

public struct DNSQuestion: Equatable {
    public let name: String        // lower-cased, no trailing dot
    public let type: UInt16
    public let qclass: UInt16
    public let questionEnd: Int    // offset just past the question section's first entry
    public let recursionDesired: Bool
}

public enum DNSBlockMode { case nxdomain, nullIP }

/// Minimal DNS wire-format handling for the tunnel: read the question of a standard query, build a blocking answer.
public enum DNS {
    public static let typeA: UInt16 = 1
    public static let typeAAAA: UInt16 = 28

    /// Parse the first question of a standard query. nil for responses, other opcodes, compressed or malformed names.
    public static func parseQuery(_ m: [UInt8]) -> DNSQuestion? {
        guard m.count >= 17 else { return nil }
        let flags = UInt16(m[2]) << 8 | UInt16(m[3])
        if flags & 0x8000 != 0 { return nil }                 // a response
        if (flags >> 11) & 0xF != 0 { return nil }            // not a standard query
        let qd = UInt16(m[4]) << 8 | UInt16(m[5])
        if qd < 1 { return nil }
        var i = 12
        var labels: [String] = []
        var nameLength = 0
        while true {
            guard i < m.count else { return nil }
            let len = Int(m[i])
            if len == 0 { i += 1; break }
            if len & 0xC0 != 0 { return nil }                 // compression pointer in a question: not expected
            guard i + 1 + len <= m.count else { return nil }
            nameLength += len + 1
            if nameLength > 255 { return nil }
            labels.append(String(decoding: m[(i + 1)..<(i + 1 + len)], as: UTF8.self))
            i += 1 + len
        }
        guard i + 4 <= m.count else { return nil }
        let qtype = UInt16(m[i]) << 8 | UInt16(m[i + 1])
        let qclass = UInt16(m[i + 2]) << 8 | UInt16(m[i + 3])
        return DNSQuestion(name: labels.joined(separator: ".").lowercased(), type: qtype, qclass: qclass,
                           questionEnd: i + 4, recursionDesired: flags & 0x0100 != 0)
    }

    /// Answer a query locally. nxdomain: NXDOMAIN. nullIP: 0.0.0.0 / :: for A / AAAA, empty NOERROR otherwise.
    public static func blockedResponse(query m: [UInt8], question q: DNSQuestion, mode: DNSBlockMode = .nullIP) -> [UInt8] {
        var answer: [UInt8] = []
        var rcode: UInt16 = 0
        switch mode {
        case .nxdomain:
            rcode = 3
        case .nullIP:
            if q.type == typeA || q.type == typeAAAA {
                let rdata = [UInt8](repeating: 0, count: q.type == typeA ? 4 : 16)
                answer.append(contentsOf: [0xC0, 0x0C])                          // pointer to the question name
                answer.append(UInt8(q.type >> 8)); answer.append(UInt8(q.type & 0xFF))
                answer.append(contentsOf: [0x00, 0x01])                          // class IN
                answer.append(contentsOf: [0x00, 0x00, 0x00, 0x3C])             // TTL 60
                answer.append(0x00); answer.append(UInt8(rdata.count))
                answer.append(contentsOf: rdata)
            }
        }
        var flags: UInt16 = 0x8080 | rcode                    // QR + RA
        if q.recursionDesired { flags |= 0x0100 }
        var out = [UInt8]()
        out.append(m[0]); out.append(m[1])                          // id
        out.append(UInt8(flags >> 8)); out.append(UInt8(flags & 0xFF))
        out.append(contentsOf: [0, 1])                              // one question
        let answerCount: UInt8 = answer.isEmpty ? 0 : 1
        out.append(contentsOf: [0, answerCount])
        out.append(contentsOf: [0, 0, 0, 0])                        // no authority, no additional
        out += m[12..<q.questionEnd]
        out += answer
        return out
    }
}
