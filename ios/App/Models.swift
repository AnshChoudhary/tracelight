import SwiftUI
import TracelightCore

// MARK: - Sample data (exported from prototype/data.js by scripts/export_prototype_data.js)

struct Deduction: Decodable, Hashable {
    let label: String
    let points: Int
    init(from decoder: Decoder) throws {
        var c = try decoder.unkeyedContainer()
        label = try c.decode(String.self); points = try c.decode(Int.self)
    }
}

struct Fix: Decodable, Hashable { let t: String; let ios: String; let android: String }

/// A full privacy review (the five research fixtures). Detected apps without one show "Review not ready": we never invent a grade.
struct ReviewCard: Decodable, Identifiable, Hashable {
    let id: String
    let name: String
    let letter: String
    let color: String
    let pkg: String
    let score: Int
    let seen: String
    let lookups: Int
    let verdict: String
    let findings: [String]
    let knows: [String]
    let trackers: String?
    let breaches: String
    let says: String
    let deductions: [Deduction]
    let fixes: [Fix]
    let sources: [String]
    let why: String

    var grade: String { return Rubric.grade(score) }
}

struct PendingApp: Decodable, Hashable { let id: String; let name: String; let letter: String; let color: String; let seen: String }
struct CatalogueApp: Decodable, Hashable { let id: String; let name: String; let letter: String; let color: String }
struct LookupSample: Decodable, Hashable { let d: String; let kind: String; let app: String?; let via: String?; let status: String; let label: String }

struct Destination: Decodable, Hashable, Identifiable {
    let id: String
    let name: String
    let sub: String
    let blocked: Int
    let allowed: Int?
    let apps: [String]
    var isAppServers: Bool { return blocked == 0 }
}

struct DomainInfo: Decodable, Hashable {
    let co: String
    let cat: String
    let cc: String
    let list: String?
    let kind: String
    let app: String?
    static let unknown = DomainInfo(co: "Unknown", cat: "Unknown", cc: "US", list: nil, kind: "shared", app: nil)
}

struct TrackerRow: Decodable, Hashable {
    let domain: String; let owner: String; let lookups: Int
    init(from decoder: Decoder) throws {
        var c = try decoder.unkeyedContainer()
        domain = try c.decode(String.self); owner = try c.decode(String.self); lookups = try c.decode(Int.self)
    }
}

struct Tick: Decodable, Hashable {
    let index: Int; let label: String
    init(index: Int, label: String) { self.index = index; self.label = label }
    init(from decoder: Decoder) throws {
        var c = try decoder.unkeyedContainer()
        index = try c.decode(Int.self); label = try c.decode(String.self)
    }
}

struct NamedCount: Decodable, Hashable {
    let name: String; let value: Int
    init(name: String, value: Int) { self.name = name; self.value = value }
    init(from decoder: Decoder) throws {
        var c = try decoder.unkeyedContainer()
        name = try c.decode(String.self); value = try c.decode(Int.self)
    }
}

struct Reason: Decodable, Hashable {
    let name: String; let value: Int; let sub: String
    init(name: String, value: Int, sub: String) { self.name = name; self.value = value; self.sub = sub }
    init(from decoder: Decoder) throws {
        var c = try decoder.unkeyedContainer()
        name = try c.decode(String.self); value = try c.decode(Int.self); sub = try c.decode(String.self)
    }
}

struct InsightPeriod: Decodable, Hashable {
    let labels: [String]
    let total: Int
    let stopped: Int
    let factor: Double
    let ticks: [Tick]
    let all: [Int]
    let stop: [Int]
    static let empty = InsightPeriod(labels: [], total: 0, stopped: 0, factor: 1, ticks: [], all: [], stop: [])
    var isEmpty: Bool { return all.count < 2 }
}

struct Insights: Decodable {
    let periods: [InsightPeriod]
    let topStopped: [NamedCount]
    let companies: [NamedCount]
    let countries: [NamedCount]
    let reasons: [Reason]
}

struct DemoFile: Decodable {
    let apps: [ReviewCard]
    let pending: [PendingApp]
    let catalogue: [CatalogueApp]
    let lookups: [LookupSample]
    let destinations: [Destination]
    let domainInfo: [String: DomainInfo]
    let countries: [String: [String]]
    let appTrackers: [String: [TrackerRow]]
    let insights: Insights
    let catalogCountry: String

    static func load() -> DemoFile? {
        guard let url = Bundle.main.url(forResource: "demo-data", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(DemoFile.self, from: data)
    }
}

// MARK: - What the screens show (the same for sample data and for real lookups)

struct AppItem: Identifiable, Hashable {
    let id: String
    let name: String
    let letter: String
    let color: String
    let seen: String?
    let card: ReviewCard?
    var grade: String? { return card?.grade }
    var score: Int? { return card?.score }
}

struct LookupItem: Identifiable, Hashable {
    let id: Int
    let domain: String
    let app: String?
    let kind: String            // unique | shared
    let blocked: Bool
    let label: String
    let via: String?
    let at: Date
}

// MARK: - Small helpers

extension Color {
    init(hex: String) {
        var s = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        if s.count == 3 { s = s.map { "\($0)\($0)" }.joined() }
        var v: UInt64 = 0
        Scanner(string: s).scanHexInt64(&v)
        self.init(red: Double((v >> 16) & 255) / 255, green: Double((v >> 8) & 255) / 255, blue: Double(v & 255) / 255)
    }
}

enum Fmt {
    static func n(_ v: Int) -> String {
        let f = NumberFormatter(); f.numberStyle = .decimal; f.groupingSeparator = ","; f.locale = Locale(identifier: "en_US")
        return f.string(from: NSNumber(value: v)) ?? "\(v)"
    }
    static func age(_ d: Date, now: Date = Date()) -> String {
        let s = Int(now.timeIntervalSince(d))
        return s < 3 ? "now" : s < 60 ? "\(s)s" : s < 3600 ? "\(s / 60)m" : "\(s / 3600)h"
    }
    /// "doubleclick.net" with the subdomain part shown lighter: ("ad.g.", "doubleclick.net").
    static func split(_ domain: String) -> (sub: String, root: String) {
        let root = Domain.registrable(domain)
        return (String(domain.dropLast(root.count)), root)
    }
}

/// A colour for an app we have no review (and no brand colour) for. Stable across launches, unlike hashValue.
func stableColor(_ name: String) -> String {
    let palette = ["#5b6ee1", "#e1795b", "#4aa87a", "#b05bd1", "#d1a05b", "#5bb0d1"]
    let sum = name.unicodeScalars.reduce(0) { $0 + Int($1.value) }
    return palette[sum % palette.count]
}

let riskText: [String: String] = ["A": "Lower risk", "B": "Moderate risk", "C": "Elevated risk", "D": "High risk", "F": "Very high risk"]

/// "Moderate risk: knows where you go..." -> "Knows where you go..." (the grade already says the risk).
func stripRisk(_ verdict: String) -> String {
    guard let r = verdict.range(of: ":") else { return verdict }
    let rest = verdict[r.upperBound...].trimmingCharacters(in: .whitespaces)
    return rest.prefix(1).uppercased() + rest.dropFirst()
}

let countryNames: [String: (String, String)] = [
    "US": ("United States", "🇺🇸"), "IE": ("Ireland", "🇮🇪"), "AE": ("United Arab Emirates", "🇦🇪"),
    "SG": ("Singapore", "🇸🇬"), "DE": ("Germany", "🇩🇪"), "IN": ("India", "🇮🇳"),
]
