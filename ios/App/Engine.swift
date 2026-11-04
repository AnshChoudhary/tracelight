import Foundation
import TracelightCore

struct FixtureFile: Decodable {
    struct Card: Decodable {
        let name: String
        let verdict: String
        let signals: [Rubric.Signal]
    }
    let apps: [String: Card]
}

struct AppRow: Identifiable {
    let id: String
    let name: String
    let confidence: Double
    let grade: String?        // nil: detected but no review yet. We never invent a grade.
    let score: Int?
    let verdict: String?
    let evidence: [String]
}

/// Loads the shipped map and runs the matcher over the on-device lookup log.
@MainActor
final class Engine: ObservableObject {
    @Published var rows: [AppRow] = []
    @Published var blockedToday = 0
    @Published var allowedToday = 0
    @Published var loadError: String?

    private var matcher: Matcher?
    private var fixtures: FixtureFile?
    private let store: QueryLogStore?

    init() {
        store = TracelightShared.logURL().map { QueryLogStore(url: $0) }
        do {
            guard let url = Bundle.main.url(forResource: "map-bundle", withExtension: "json") else { throw CocoaError(.fileNoSuchFile) }
            let bundle = try MapBundle.load(data: Data(contentsOf: url))
            matcher = Matcher(db: MapDB(bundle: bundle), usage: UsageStats(bundle: bundle))
            if let f = Bundle.main.url(forResource: "fixtures", withExtension: "json") {
                fixtures = try? JSONDecoder().decode(FixtureFile.self, from: Data(contentsOf: f))
            }
        } catch {
            loadError = "Could not load the app map: \(error.localizedDescription)"
        }
    }

    func refresh() {
        guard let store = store, let matcher = matcher else { return }
        let cutoff = Calendar.current.startOfDay(for: Date()).timeIntervalSince1970
        let entries = store.readAll().filter { $0.ts >= cutoff }
        blockedToday = entries.filter { $0.blocked }.count
        allowedToday = entries.count - blockedToday
        let queries = entries.map { Query(ts: $0.ts, domain: $0.domain, blocked: $0.blocked) }
        rows = matcher.match(queries).map { d in
            let card = fixtures?.apps[d.key]
            let scored = card.flatMap { try? Rubric.score($0.signals) }
            return AppRow(id: d.key, name: d.name, confidence: d.confidence, grade: scored?.grade, score: scored?.score,
                          verdict: card?.verdict, evidence: d.evidence.filter { $0.kind == "unique" }.map { $0.domain })
        }
    }

    func clearLog() { store?.clear(); refresh() }
}
