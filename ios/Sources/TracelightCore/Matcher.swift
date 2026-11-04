import Foundation

public struct Query: Equatable {
    public var ts: Double
    public var client: String
    public var domain: String
    public var blocked: Bool?
    public init(ts: Double, client: String = "device", domain: String, blocked: Bool? = nil) {
        self.ts = ts; self.client = client; self.domain = domain.lowercased(); self.blocked = blocked
    }
}

/// Observed-usage weighting (tracelight/usage.py): domains that two or more apps contact are SDK endpoints in practice,
/// so a "unique" hit on them corroborates but never identifies an app.
public struct UsageStats {
    public var apps: [String: Int] = [:]
    public var contexts: [String: Int] = [:]
    public var minApps = 2
    public var minContexts = 2

    public init() {}
    public init(bundle: MapBundle) {
        for r in bundle.usage where r.count >= 3 {
            apps[r[0]] = Int(r[1]) ?? 0
            contexts[r[0]] = Int(r[2]) ?? 0
        }
    }

    public func demoted(_ host: String) -> Bool { return reason(host) != nil }

    public func reason(_ host: String) -> String? {
        let reg = Domain.registrable(host)
        if (apps[reg] ?? 0) >= minApps { return "used by several apps" }
        if (contexts[reg] ?? 0) >= minContexts { return "web-facing" }
        return nil
    }
}

public struct Evidence: Equatable {
    public var domain: String
    public var matched: String
    public var kind: String          // unique | shared | soft | learned
    public var why: String?
    public var count: Int
    public var blocked: Int
}

public struct TrackerSeen: Equatable {
    public var domain: String
    public var label: String
    public var category: String
    public var count: Int
}

public struct DetectedApp {
    public var key: String
    public var name: String
    public var androidPackage: String?
    public var iosBundle: String?
    public var confidence: Double
    public var windows: Int
    public var firstSeen: Double
    public var lastSeen: Double
    public var evidence: [Evidence]
    public var trackersSeen: [TrackerSeen]
    public var clients: Int
}

public struct WindowResult {
    public var confidence: Double
    public var evidence: [Evidence]
    public var trackers: [TrackerSeen]
}

/// Matches DNS lookups to apps. Port of tracelight/matcher.py. Per client, lookups are cut into time windows. Inside a window:
///  - a unique domain (one owner) identifies that app
///  - shared domains only raise confidence of an app already identified in the window (co-occurrence)
///  - platform, lookalike, SDK and unknown domains never identify anything; SDK domains are kept as tracker evidence
///  - domains demoted by observed usage, and domains learned on this device, corroborate but never identify
/// An app is never reported from shared or platform domains alone.
public final class Matcher {
    static let uniqueMiss = 0.2
    static let sharedFactor = 0.5
    static let softFactor = 0.25
    static let learnedFactor = 0.3

    public let db: MapDB
    public let window: Double
    public let minConfidence: Double
    public let minUnique: Int
    public let usage: UsageStats?

    public init(db: MapDB, window: Double = 60, minConfidence: Double = 0.5, minUnique: Int = 1, usage: UsageStats? = nil) {
        self.db = db; self.window = window; self.minConfidence = minConfidence; self.minUnique = minUnique; self.usage = usage
    }

    private struct UniqueKey: Hashable { let domain: String; let matched: String }

    public func matchWindow(_ qs: [Query]) -> [String: WindowResult] {
        var unique: [String: [UniqueKey: Int]] = [:]
        var shared: [(domain: String, owners: [String], matched: String)] = []
        var soft: [(domain: String, owner: String, matched: String, why: String)] = []
        var learnedHits: [(domain: String, owner: String, matched: String)] = []
        var trackers: [String: Int] = [:]
        var trackerMeta: [String: (label: String, category: String)] = [:]
        var blocked: [String: Int] = [:]

        for q in qs {
            guard let hit = db.lookup(q.domain) else { continue }
            if q.blocked == true { blocked[q.domain, default: 0] += 1 }
            if hit.kind == .unique, let u = usage, u.demoted(q.domain) {
                soft.append((q.domain, hit.owners[0], hit.matched, u.reason(q.domain) ?? ""))
            } else if hit.kind == .learned {
                learnedHits.append((q.domain, hit.owners[0], hit.matched))
            } else if hit.kind == .unique {
                unique[hit.owners[0], default: [:]][UniqueKey(domain: q.domain, matched: hit.matched), default: 0] += 1
            } else if hit.kind == .shared {
                shared.append((q.domain, hit.owners, hit.matched))
            } else if hit.kind == .sdk {
                trackers[hit.matched, default: 0] += 1
                trackerMeta[hit.matched] = (hit.label ?? "", hit.category ?? "")
            }
        }

        var out: [String: WindowResult] = [:]
        for (app, doms) in unique {
            let nUnique = Set(doms.keys.map { $0.domain }).count
            if nUnique < minUnique { continue }
            var doubt = pow(Matcher.uniqueMiss, Double(nUnique))
            var ev: [Evidence] = doms.sorted { ($0.key.domain, $0.key.matched) < ($1.key.domain, $1.key.matched) }.map {
                Evidence(domain: $0.key.domain, matched: $0.key.matched, kind: "unique", why: nil, count: $0.value, blocked: blocked[$0.key.domain] ?? 0)
            }
            var seen = Set<String>()
            for s in shared where s.owners.contains(app) && !seen.contains(s.domain) {
                seen.insert(s.domain)
                doubt *= 1 - Matcher.sharedFactor / Double(s.owners.count)
                ev.append(Evidence(domain: s.domain, matched: s.matched, kind: "shared", why: nil, count: 1, blocked: blocked[s.domain] ?? 0))
            }
            for s in soft where s.owner == app && !seen.contains(s.domain) {
                seen.insert(s.domain)
                doubt *= 1 - Matcher.softFactor
                ev.append(Evidence(domain: s.domain, matched: s.matched, kind: "soft", why: s.why, count: 1, blocked: blocked[s.domain] ?? 0))
            }
            for s in learnedHits where s.owner == app && !seen.contains(s.domain) {
                seen.insert(s.domain)
                doubt *= 1 - Matcher.learnedFactor
                ev.append(Evidence(domain: s.domain, matched: s.matched, kind: "learned", why: nil, count: 1, blocked: blocked[s.domain] ?? 0))
            }
            let tr = trackers.sorted { $0.key < $1.key }.map {
                TrackerSeen(domain: $0.key, label: trackerMeta[$0.key]?.label ?? "", category: trackerMeta[$0.key]?.category ?? "", count: $0.value)
            }
            out[app] = WindowResult(confidence: 1 - doubt, evidence: ev, trackers: tr)
        }
        return out
    }

    /// Cut one client's lookups into windows: a window starts at the first unconsumed lookup and spans `window` seconds.
    func cut(_ queries: [Query]) -> [[Query]] {
        let qs = queries.enumerated().sorted { ($0.element.ts, $0.offset) < ($1.element.ts, $1.offset) }.map { $0.element }
        var result: [[Query]] = []
        var i = 0
        while i < qs.count {
            let t0 = qs[i].ts
            var j = i
            while j < qs.count && qs[j].ts < t0 + window { j += 1 }
            result.append(Array(qs[i..<j]))
            i = j
        }
        return result
    }

    /// Every window with the apps found in it (above the confidence threshold).
    public func windows(_ queries: [Query]) -> [(client: String, queries: [Query], results: [String: WindowResult])] {
        var order: [String] = []
        var byClient: [String: [Query]] = [:]
        for q in queries {
            if byClient[q.client] == nil { order.append(q.client) }
            byClient[q.client, default: []].append(q)
        }
        var out: [(client: String, queries: [Query], results: [String: WindowResult])] = []
        for client in order {
            for w in cut(byClient[client] ?? []) {
                let res = matchWindow(w).filter { $0.value.confidence >= minConfidence }
                out.append((client, w, res))
            }
        }
        return out
    }

    public func match(_ queries: [Query]) -> [DetectedApp] {
        var agg: [String: DetectedApp] = [:]
        var clientsOf: [String: Set<String>] = [:]
        for (client, w, results) in windows(queries) {
            for (app, r) in results {
                let meta = db.appsMeta[app]
                var d = agg[app] ?? DetectedApp(key: app, name: db.displayName(app), androidPackage: meta?.androidPackage,
                                                iosBundle: meta?.iosBundle, confidence: 0, windows: 0,
                                                firstSeen: w[0].ts, lastSeen: w[w.count - 1].ts, evidence: [], trackersSeen: [], clients: 1)
                d.windows += 1
                d.confidence = max(d.confidence, r.confidence)
                d.firstSeen = min(d.firstSeen, w[0].ts)
                d.lastSeen = max(d.lastSeen, w[w.count - 1].ts)
                for e in r.evidence {
                    if let k = d.evidence.firstIndex(where: { $0.domain == e.domain }) {
                        d.evidence[k].count += e.count
                        d.evidence[k].blocked += e.blocked
                    } else { d.evidence.append(e) }
                }
                for t in r.trackers {
                    if let k = d.trackersSeen.firstIndex(where: { $0.domain == t.domain }) {
                        d.trackersSeen[k].count += t.count
                    } else { d.trackersSeen.append(t) }
                }
                agg[app] = d
                clientsOf[app, default: []].insert(client)
            }
        }
        for app in agg.keys { agg[app]?.clients = clientsOf[app]?.count ?? 1 }
        return agg.values.sorted { ($0.confidence != $1.confidence) ? ($0.confidence > $1.confidence) : ($0.key < $1.key) }
    }
}
