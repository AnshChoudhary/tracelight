import Foundation
import XCTest
@testable import TracelightCore

/// Shared loading of the golden vectors and the map bundle produced by scripts/make_golden.py.
struct GoldenHit: Codable {
    let matched: String
    let kind: String
    let owners: [String]
    let weight: Double
    let label: String?
    let category: String?
}
struct GoldenLookup: Codable { let host: String; let expect: GoldenHit? }
struct GoldenQuery: Codable { let ts: Double; let client: String; let domain: String; let blocked: Bool? }
struct GoldenEvidence: Codable { let domain: String; let matched: String; let kind: String; let why: String?; let count: Int; let blocked: Int }
struct GoldenTracker: Codable { let domain: String; let label: String; let category: String; let count: Int }
struct GoldenDetected: Codable {
    let key: String; let name: String
    let android_package: String?; let ios_bundle: String?
    let confidence: Double; let windows: Int; let clients: Int
    let first_seen: Double; let last_seen: Double
    let evidence: [GoldenEvidence]; let trackers_seen: [GoldenTracker]
}
struct GoldenCase: Codable {
    let name: String; let window: Double; let min_confidence: Double; let usage: Bool
    let queries: [GoldenQuery]; let expected: [GoldenDetected]
}
struct GoldenRubric: Codable { let app: String; let signals: [Rubric.Signal]; let score: Int; let grade: String }
struct GoldenGrade: Codable { let score: Int; let grade: String }
struct GoldenHelpers: Codable {
    let clean: [[String?]]
    let registrable: [[String]]
    let registrable_label: [[String]]
    let lookalike: [GoldenLookalike]
}
struct GoldenLookalike: Codable {
    let app: String; let domain: String; let expected: Bool
    init(from decoder: Decoder) throws {
        var c = try decoder.unkeyedContainer()
        app = try c.decode(String.self); domain = try c.decode(String.self); expected = try c.decode(Bool.self)
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.unkeyedContainer()
        try c.encode(app); try c.encode(domain); try c.encode(expected)
    }
}
struct Golden: Codable {
    let helpers: GoldenHelpers
    let lookups: [GoldenLookup]
    let matcher: [GoldenCase]
    let rubric: [GoldenRubric]
    let grades: [GoldenGrade]
}

enum Fixtures {
    static func data(_ name: String) throws -> Data {
        guard let url = Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Resources") else {
            throw NSError(domain: "fixtures", code: 1, userInfo: [NSLocalizedDescriptionKey: "missing resource \(name).json"])
        }
        return try Data(contentsOf: url)
    }
    static func golden() throws -> Golden { return try JSONDecoder().decode(Golden.self, from: data("golden")) }
    static func bundle() throws -> MapBundle { return try MapBundle.load(data: data("bundle")) }
    static func db() throws -> MapDB { return MapDB(bundle: try bundle()) }
}
