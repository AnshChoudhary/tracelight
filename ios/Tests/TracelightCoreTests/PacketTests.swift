import Foundation
import XCTest
@testable import TracelightCore

final class PacketTests: XCTestCase {
    /// DNS query for `name` (type A by default), id 0x1234, recursion desired.
    func query(_ name: String, type: UInt16 = 1) -> [UInt8] {
        var m: [UInt8] = [0x12, 0x34, 0x01, 0x00, 0, 1, 0, 0, 0, 0, 0, 0]
        for label in name.split(separator: ".") {
            m.append(UInt8(label.utf8.count))
            m.append(contentsOf: Array(label.utf8))
        }
        m.append(0)
        m.append(UInt8(type >> 8)); m.append(UInt8(type & 0xFF)); m.append(0); m.append(1)
        return m
    }

    func testParseQuery() {
        let q = DNS.parseQuery(query("Graph.Facebook.COM"))
        XCTAssertEqual(q?.name, "graph.facebook.com")
        XCTAssertEqual(q?.type, 1)
        XCTAssertEqual(q?.qclass, 1)
        XCTAssertEqual(q?.recursionDesired, true)
    }

    func testRejectsResponsesAndGarbage() {
        var resp = query("a.com"); resp[2] = 0x81
        XCTAssertNil(DNS.parseQuery(resp))
        XCTAssertNil(DNS.parseQuery([1, 2, 3]))
        var truncated = query("example.com"); truncated.removeLast(3)
        XCTAssertNil(DNS.parseQuery(truncated))
        var pointer = query("a.com"); pointer[12] = 0xC0
        XCTAssertNil(DNS.parseQuery(pointer))
        var opcode = query("a.com"); opcode[2] = 0x09        // opcode 1 (inverse query)
        XCTAssertNil(DNS.parseQuery(opcode))
    }

    func testNullIPAnswerForA() {
        let m = query("ads.example.com")
        let q = DNS.parseQuery(m)!
        let r = DNS.blockedResponse(query: m, question: q, mode: .nullIP)
        XCTAssertEqual(Array(r[0..<2]), [0x12, 0x34])
        XCTAssertEqual(r[2] & 0x80, 0x80)                    // QR set
        XCTAssertEqual(r[3] & 0x0F, 0)                       // NOERROR
        XCTAssertEqual(r[7], 1)                              // one answer
        XCTAssertEqual(Array(r.suffix(4)), [0, 0, 0, 0])     // 0.0.0.0
        XCTAssertEqual(Array(r[12..<q.questionEnd]), Array(m[12..<q.questionEnd]))   // question echoed
    }

    func testNullIPAnswerForAAAAAndOtherTypes() {
        let a6 = query("ads.example.com", type: 28)
        let r = DNS.blockedResponse(query: a6, question: DNS.parseQuery(a6)!, mode: .nullIP)
        XCTAssertEqual(r[7], 1)
        XCTAssertEqual(Array(r.suffix(16)), [UInt8](repeating: 0, count: 16))
        let txt = query("ads.example.com", type: 16)
        let r2 = DNS.blockedResponse(query: txt, question: DNS.parseQuery(txt)!, mode: .nullIP)
        XCTAssertEqual(r2[7], 0)
        XCTAssertEqual(r2[3] & 0x0F, 0)
    }

    func testNXDomain() {
        let m = query("ads.example.com")
        let r = DNS.blockedResponse(query: m, question: DNS.parseQuery(m)!, mode: .nxdomain)
        XCTAssertEqual(r[3] & 0x0F, 3)
        XCTAssertEqual(r[7], 0)
    }

    func testUDPRoundTrip() {
        let dns = query("example.com")
        let pkt = IPPacket.buildUDP4(src: [10, 0, 0, 2], dst: [10, 0, 0, 1], srcPort: 53211, dstPort: 53, payload: dns)
        XCTAssertEqual(IPPacket.checksum(pkt[0..<20]), 0, "a valid IPv4 header sums to zero")
        let p = IPPacket.parseUDP4(pkt)
        XCTAssertEqual(p, UDPPacket(src: [10, 0, 0, 2], dst: [10, 0, 0, 1], srcPort: 53211, dstPort: 53, payload: dns))
        let back = IPPacket.reply(to: p!, payload: [1, 2, 3])
        let r = IPPacket.parseUDP4(back)
        XCTAssertEqual(r?.src, [10, 0, 0, 1])
        XCTAssertEqual(r?.dst, [10, 0, 0, 2])
        XCTAssertEqual(r?.srcPort, 53)
        XCTAssertEqual(r?.dstPort, 53211)
        XCTAssertEqual(r?.payload, [1, 2, 3])
        XCTAssertEqual(IPPacket.checksum(back[0..<20]), 0)
    }

    func testRejectsNonUDPFragmentsAndShortPackets() {
        var tcp = IPPacket.buildUDP4(src: [1, 1, 1, 1], dst: [2, 2, 2, 2], srcPort: 1, dstPort: 2, payload: [9])
        tcp[9] = 6
        XCTAssertNil(IPPacket.parseUDP4(tcp))
        var frag = IPPacket.buildUDP4(src: [1, 1, 1, 1], dst: [2, 2, 2, 2], srcPort: 1, dstPort: 2, payload: [9])
        frag[6] = 0x20                                       // more-fragments flag
        XCTAssertNil(IPPacket.parseUDP4(frag))
        XCTAssertNil(IPPacket.parseUDP4([0x45, 0, 0, 5]))
        var v6 = IPPacket.buildUDP4(src: [1, 1, 1, 1], dst: [2, 2, 2, 2], srcPort: 1, dstPort: 2, payload: [9])
        v6[0] = 0x60
        XCTAssertNil(IPPacket.parseUDP4(v6))
    }
}
