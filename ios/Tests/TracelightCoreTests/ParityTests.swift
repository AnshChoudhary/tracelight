import Foundation
import XCTest
@testable import TracelightCore

/// The Swift port must reproduce the Python reference exactly, on the same map bundle.
final class ParityTests: XCTestCase {
    func testHelpers() throws {
        let h = try Fixtures.golden().helpers
        for row in h.clean {
            XCTAssertEqual(Domain.clean(row[0] ?? ""), row[1], "clean(\(row[0] ?? "nil"))")
        }
        for row in h.registrable { XCTAssertEqual(Domain.registrable(row[0]), row[1], "registrable(\(row[0]))") }
        for row in h.registrable_label { XCTAssertEqual(Domain.registrableLabel(row[0]), row[1], "label(\(row[0]))") }
        for l in h.lookalike { XCTAssertEqual(Domain.isLookalike(app: l.app, domain: l.domain), l.expected, "\(l.app) \(l.domain)") }
    }

    func testBundleLoads() throws {
        let b = try Fixtures.bundle()
        XCTAssertEqual(b.format, 1)
        XCTAssertGreaterThan(b.rows.count, 9000)
        XCTAssertFalse(b.sdk.isEmpty)
        XCTAssertFalse(b.usage.isEmpty)
        XCTAssertEqual(b.apps.apps["careem"]?.iosBundle, "com.careem.mobile.app.icma")
    }

    func testLookupsMatchPython() throws {
        let db = try Fixtures.db()
        let lookups = try Fixtures.golden().lookups
        XCTAssertGreaterThan(lookups.count, 400)
        var kinds = Set<String>()
        for l in lookups {
            let got = db.lookup(l.host)
            switch l.expect {
            case nil:
                XCTAssertNil(got, "\(l.host) should not match")
            case let e?:
                guard let g = got else { XCTFail("\(l.host) should match \(e.kind)"); continue }
                kinds.insert(e.kind)
                XCTAssertEqual(g.kind.rawValue, e.kind, l.host)
                XCTAssertEqual(g.matched, e.matched, l.host)
                XCTAssertEqual(g.owners, e.owners, l.host)
                XCTAssertEqual(g.weight, e.weight, accuracy: 1e-12, l.host)
                XCTAssertEqual(g.label, e.label, l.host)
                XCTAssertEqual(g.category, e.category, l.host)
            }
        }
        XCTAssertTrue(kinds.isSuperset(of: ["unique", "shared", "sdk", "platform", "lookalike"]), "coverage: \(kinds)")
    }

    func testMatcherMatchesPython() throws {
        let bundle = try Fixtures.bundle()
        let db = MapDB(bundle: bundle)
        let usage = UsageStats(bundle: bundle)
        let cases = try Fixtures.golden().matcher
        XCTAssertGreaterThanOrEqual(cases.count, 7)
        for c in cases {
            let m = Matcher(db: db, window: c.window, minConfidence: c.min_confidence, usage: c.usage ? usage : nil)
            let qs = c.queries.map { Query(ts: $0.ts, client: $0.client, domain: $0.domain, blocked: $0.blocked) }
            let got = m.match(qs)
            XCTAssertEqual(got.map { $0.key }, c.expected.map { $0.key }, "\(c.name): detected apps and order")
            for (g, e) in zip(got, c.expected) {
                let tag = "\(c.name) / \(e.key)"
                XCTAssertEqual(g.confidence, e.confidence, accuracy: 1e-9, tag)
                XCTAssertEqual(g.windows, e.windows, tag)
                XCTAssertEqual(g.clients, e.clients, tag)
                XCTAssertEqual(g.name, e.name, tag)
                XCTAssertEqual(g.androidPackage, e.android_package, tag)
                XCTAssertEqual(g.iosBundle, e.ios_bundle, tag)
                XCTAssertEqual(g.firstSeen, e.first_seen, tag)
                XCTAssertEqual(g.lastSeen, e.last_seen, tag)
                XCTAssertEqual(g.evidence.count, e.evidence.count, "\(tag): evidence count")
                for ee in e.evidence {
                    guard let ge = g.evidence.first(where: { $0.domain == ee.domain }) else { XCTFail("\(tag): missing evidence \(ee.domain)"); continue }
                    XCTAssertEqual(ge.kind, ee.kind, "\(tag) \(ee.domain)")
                    XCTAssertEqual(ge.matched, ee.matched, "\(tag) \(ee.domain)")
                    XCTAssertEqual(ge.why, ee.why, "\(tag) \(ee.domain)")
                    XCTAssertEqual(ge.count, ee.count, "\(tag) \(ee.domain)")
                    XCTAssertEqual(ge.blocked, ee.blocked, "\(tag) \(ee.domain)")
                }
                XCTAssertEqual(g.trackersSeen.count, e.trackers_seen.count, "\(tag): trackers")
                for et in e.trackers_seen {
                    guard let gt = g.trackersSeen.first(where: { $0.domain == et.domain }) else { XCTFail("\(tag): missing tracker \(et.domain)"); continue }
                    XCTAssertEqual(gt.label, et.label, tag); XCTAssertEqual(gt.category, et.category, tag); XCTAssertEqual(gt.count, et.count, tag)
                }
            }
        }
    }

    func testRubricMatchesPythonAndBrief() throws {
        let g = try Fixtures.golden()
        for r in g.rubric {
            let s = try Rubric.score(r.signals)
            XCTAssertEqual(s.score, r.score, r.app)
            XCTAssertEqual(s.grade, r.grade, r.app)
        }
        let expected = ["careem": ("B", 75), "talabat": ("C", 65), "whatsapp": ("C", 60), "truecaller": ("D", 50), "tiktok": ("D", 45)]
        for r in g.rubric {
            XCTAssertEqual(r.grade, expected[r.app]?.0, r.app)
            XCTAssertEqual(r.score, expected[r.app]?.1, r.app)
        }
        for x in g.grades { XCTAssertEqual(Rubric.grade(x.score), x.grade, "score \(x.score)") }
        XCTAssertThrowsError(try Rubric.score([Rubric.Signal(code: "nope", points: 5)]))
        XCTAssertThrowsError(try Rubric.score([Rubric.Signal(code: "sensitive_data", points: 16)]))
        XCTAssertThrowsError(try Rubric.score([Rubric.Signal(code: "ad_sdk", points: 10), Rubric.Signal(code: "ad_sdk_many", points: 25)]))
    }
}
