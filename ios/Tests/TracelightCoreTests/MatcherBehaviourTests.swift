import Foundation
import XCTest
@testable import TracelightCore

/// The safety rules, stated directly (the parity tests check the numbers; these check the promises).
final class MatcherBehaviourTests: XCTestCase {
    func makeDB() -> MapDB {
        let db = MapDB(platform: ["google"], apps: ["alpha": AppMeta(name: "Alpha", androidPackage: "com.alpha", iosBundle: "com.alpha.ios")])
        for (a, d) in [("alpha", "alpha.com"), ("alpha", "pair.com"), ("beta", "pair.com"), ("beta", "beta.com"),
                       ("google", "google.com"), ("alpha", "alpha-plus.info")] { db.add(app: a, domain: d) }
        return db
    }

    func testUniqueHitIdentifiesAndWeights() {
        let m = Matcher(db: makeDB())
        let det = m.match([Query(ts: 0, domain: "api.alpha.com")])
        XCTAssertEqual(det.map { $0.key }, ["alpha"])
        XCTAssertEqual(det[0].confidence, 0.8, accuracy: 1e-12)
        XCTAssertEqual(det[0].androidPackage, "com.alpha")
    }

    func testNeverReportsFromSharedPlatformOrLookalikeAlone() {
        let m = Matcher(db: makeDB())
        let qs = ["pair.com", "www.google.com", "alpha-plus.info", "x.alpha-plus.info"].enumerated().map { Query(ts: Double($0.offset), domain: $0.element) }
        XCTAssertTrue(m.match(qs).isEmpty)
    }

    func testSharedDomainCorroboratesButOnlyForIdentifiedApp() {
        let m = Matcher(db: makeDB())
        let alone = m.match([Query(ts: 0, domain: "alpha.com")])[0].confidence
        let both = m.match([Query(ts: 0, domain: "alpha.com"), Query(ts: 1, domain: "pair.com")])
        XCTAssertEqual(both.map { $0.key }, ["alpha"])
        XCTAssertGreaterThan(both[0].confidence, alone)
    }

    func testWindowsAndClientsAreSeparate() {
        let m = Matcher(db: makeDB())
        let det = m.match([Query(ts: 0, client: "a", domain: "alpha.com"), Query(ts: 200, client: "a", domain: "alpha.com"),
                           Query(ts: 1, client: "b", domain: "beta.com")])
        XCTAssertEqual(det.first(where: { $0.key == "alpha" })?.windows, 2)
        XCTAssertEqual(Set(det.map { $0.key }), ["alpha", "beta"])
    }

    func testUsageDemotedDomainNeverIdentifiesAlone() {
        var usage = UsageStats()
        usage.apps["alpha.com"] = 3
        let m = Matcher(db: makeDB(), usage: usage)
        XCTAssertTrue(m.match([Query(ts: 0, domain: "api.alpha.com")]).isEmpty)
    }

    func testLearnedDomainNeverIdentifiesAloneButCorroborates() {
        let db = makeDB()
        db.learned["fresh.net"] = "alpha"
        let m = Matcher(db: db)
        XCTAssertTrue(m.match([Query(ts: 0, domain: "api.fresh.net")]).isEmpty)
        let base = m.match([Query(ts: 0, domain: "alpha.com")])[0].confidence
        let with = m.match([Query(ts: 0, domain: "alpha.com"), Query(ts: 1, domain: "api.fresh.net")])[0]
        XCTAssertGreaterThan(with.confidence, base)
        XCTAssertTrue(with.evidence.contains(where: { $0.kind == "learned" }))
    }
}
