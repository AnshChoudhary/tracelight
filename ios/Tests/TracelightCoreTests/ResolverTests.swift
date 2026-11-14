import Foundation
import XCTest
@testable import TracelightCore

final class ResolverTests: XCTestCase {
    func testNetworkServersKeepOnlyRealIPv4Resolvers() {
        let raw = ["192.168.1.1", "10.255.0.1", "127.0.0.1", "0.0.0.0", "169.254.1.1", "224.0.0.251", "fe80::1", "2001:4860:4860::8888",
                   "8.8.8.8", "8.8.8.8", " 1.1.1.1 ", "999.1.1.1", "1.2.3", "abc", ""]
        XCTAssertEqual(Resolvers.usableNetworkServers(raw), ["192.168.1.1", "8.8.8.8", "1.1.1.1"])
    }

    func testOwnTunnelAddressIsNeverAnUpstream() {
        XCTAssertEqual(Resolvers.upstreams(for: .network, networkServers: ["10.255.0.1"]), [])
        XCTAssertEqual(Resolvers.upstreams(for: .network, networkServers: ["10.255.0.1", "192.168.0.1"]), [.udp("192.168.0.1")])
    }

    func testNetworkChoiceWithNoServersIsEmptyNotASilentFallback() {
        XCTAssertTrue(Resolvers.upstreams(for: .network, networkServers: []).isEmpty)
        XCTAssertTrue(Resolvers.upstreams(for: .network, networkServers: ["fe80::1"]).isEmpty)
    }

    func testEncryptedChoicesUseIPLiteralsToAvoidALookupLoop() {
        for choice in [ResolverChoice.cloudflare, .quad9] {
            let ups = Resolvers.upstreams(for: choice, networkServers: [])
            XCTAssertEqual(ups.count, 2)
            for u in ups {
                guard case .doh(let url) = u, let host = URL(string: url)?.host else { return XCTFail("expected DoH") }
                XCTAssertNotNil(Resolvers.octets(host), "\(url) must use an IP address, not a name")
                XCTAssertTrue(url.hasPrefix("https://"))
            }
        }
    }

    func testChoiceDefaultsAndDescriptions() {
        XCTAssertEqual(ResolverChoice(rawValue: "nonsense") ?? .network, .network)
        XCTAssertEqual(ResolverChoice.allCases.count, 3)
        for c in ResolverChoice.allCases { XCTAssertFalse(c.title.isEmpty); XCTAssertFalse(c.detail.isEmpty) }
        XCTAssertTrue(ResolverChoice.network.detail.contains("Nobody new"))
    }
}
