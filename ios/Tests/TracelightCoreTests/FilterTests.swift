import Foundation
import XCTest
@testable import TracelightCore

final class FilterTests: XCTestCase {
    let dns: [UInt8] = [10, 255, 0, 1]
    let phone: [UInt8] = [10, 255, 0, 2]

    func dnsQuery(_ name: String, type: UInt16 = 1) -> [UInt8] {
        var m: [UInt8] = [0xAB, 0xCD, 0x01, 0x00, 0, 1, 0, 0, 0, 0, 0, 0]
        for label in name.split(separator: ".") { m.append(UInt8(label.utf8.count)); m.append(contentsOf: Array(label.utf8)) }
        m.append(0)
        m.append(UInt8(type >> 8)); m.append(UInt8(type & 0xFF)); m.append(0); m.append(1)
        return m
    }
    func packet(_ name: String, to dst: [UInt8]? = nil, port: UInt16 = 53, type: UInt16 = 1) -> [UInt8] {
        return IPPacket.buildUDP4(src: phone, dst: dst ?? dns, srcPort: 40000, dstPort: port, payload: dnsQuery(name, type: type))
    }
    func filter() -> DNSFilter {
        return DNSFilter(dnsAddress: dns, blocklist: Blocklist(domains: ["doubleclick.net", "tracker.io"]))
    }

    func testBlocklistSuffixMatching() {
        let b = Blocklist(domains: ["doubleclick.net", "Tracker.IO.", "bad", "x.local"])
        XCTAssertEqual(b.count, 2)                                  // junk entries dropped
        XCTAssertTrue(b.isBlocked("ad.g.doubleclick.net"))
        XCTAssertTrue(b.isBlocked("DOUBLECLICK.net."))
        XCTAssertFalse(b.isBlocked("notdoubleclick.net"))
        XCTAssertFalse(b.isBlocked("net"))
        XCTAssertEqual(b.matchingEntry("a.tracker.io"), "tracker.io")
    }

    func testBlocksTrackerWithLocalAnswerAndLogs() {
        guard case let .block(reply, entry) = filter().handle(packet: packet("pagead2.doubleclick.net"), now: 100) else {
            return XCTFail("expected block")
        }
        XCTAssertEqual(entry, LogEntry(ts: 100, domain: "pagead2.doubleclick.net", blocked: true))
        let r = IPPacket.parseUDP4(reply)
        XCTAssertEqual(r?.src, dns)
        XCTAssertEqual(r?.dst, phone)
        XCTAssertEqual(r?.srcPort, 53)
        XCTAssertEqual(r?.dstPort, 40000)
        XCTAssertEqual(Array(r!.payload.prefix(2)), [0xAB, 0xCD])   // same transaction id
        XCTAssertEqual(Array(r!.payload.suffix(4)), [0, 0, 0, 0])
    }

    func testForwardsAllowedLookupAndLogsIt() {
        guard case let .forward(request, entry) = filter().handle(packet: packet("api.example.com"), now: 5) else {
            return XCTFail("expected forward")
        }
        XCTAssertEqual(entry, LogEntry(ts: 5, domain: "api.example.com", blocked: false))
        XCTAssertEqual(request.dstPort, 53)
    }

    func testIgnoresOtherDestinationsPortsAndNonUDP() {
        for p in [packet("a.doubleclick.net", to: [8, 8, 8, 8]), packet("a.doubleclick.net", port: 443), [0x45, 0, 0, 1]] {
            if case .pass = filter().handle(packet: p) { continue }
            XCTFail("expected pass")
        }
    }

    func testUnparseableQueryIsForwardedUnlogged() {
        let junk = IPPacket.buildUDP4(src: phone, dst: dns, srcPort: 1, dstPort: 53, payload: [1, 2, 3, 4, 5])
        guard case let .forward(_, entry) = filter().handle(packet: junk) else { return XCTFail("expected forward") }
        XCTAssertNil(entry)
    }

    func testBlocklistFromBundleSkipsBackendCategories() throws {
        let bundle = try Fixtures.bundle()
        let b = Blocklist.fromBundle(bundle)
        XCTAssertTrue(b.isBlocked("pagead2.googlesyndication.com"))
        XCTAssertFalse(b.isBlocked("project.firebaseio.com"))       // category "backend": apps need it
        XCTAssertGreaterThan(b.count, 20)
    }

    func testQueryLogCapsAgeAndClear() {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("tl-\(UUID().uuidString)")
        let store = QueryLogStore(url: dir.appendingPathComponent("log.jsonl"), maxEntries: 3, maxAge: 100)
        for i in 0..<5 { store.append(LogEntry(ts: Double(1000 + i), domain: "d\(i).com", blocked: i % 2 == 0)) }
        store.flush(now: 1004)
        XCTAssertEqual(store.readAll().map { $0.domain }, ["d2.com", "d3.com", "d4.com"])     // count cap keeps the newest
        store.append(LogEntry(ts: 2000, domain: "late.com", blocked: false))
        store.flush(now: 2000)
        XCTAssertEqual(store.readAll().map { $0.domain }, ["late.com"])                        // age cap drops the old ones
        store.clear()
        XCTAssertTrue(store.readAll().isEmpty)
        try? FileManager.default.removeItem(at: dir)
    }
}
