import SwiftUI
import Combine
import TracelightCore

enum Tab: String, CaseIterable { case today, apps, insights, security }

/// Pushed pages.
enum Screen: Hashable {
    case report(String)
    case log(Int)
    case updates
}

/// Sheets (presented from the root, so they work from any pushed page).
enum Sheet: Identifiable, Hashable {
    case settings, method, add, scam, accounts, breach, policy, notifs
    case domain(String, String?, String?)        // domain, app name, "matched via" text
    case dest(String)
    case deletion(String)
    case share(String?)
    var id: String {
        switch self {
        case .domain(let d, _, _): return "domain:\(d)"
        case .dest(let i): return "dest:\(i)"
        case .deletion(let a): return "deletion:\(a)"
        case .share(let a): return "share:\(a ?? "phone")"
        case .settings: return "settings"
        case .method: return "method"
        case .add: return "add"
        case .scam: return "scam"
        case .accounts: return "accounts"
        case .breach: return "breach"
        case .policy: return "policy"
        case .notifs: return "notifs"
        }
    }
}

/// Launch arguments for review and screenshots:  -demo  -screen <name>  -theme light|dark  -still
struct LaunchOptions {
    var demo: Bool
    var screen: String?
    var theme: String?
    var still: Bool
    var scroll: String?

    static func parse(_ args: [String] = ProcessInfo.processInfo.arguments) -> LaunchOptions {
        func value(_ flag: String) -> String? {
            guard let i = args.firstIndex(of: flag), i + 1 < args.count else { return nil }
            return args[i + 1]
        }
        #if targetEnvironment(simulator)
        let simulator = true        // the tunnel cannot run in the simulator, so it shows sample data
        #else
        let simulator = false
        #endif
        return LaunchOptions(demo: args.contains("-demo") || simulator, screen: value("-screen"), theme: value("-theme"), still: args.contains("-still"), scroll: value("-scroll"))
    }
}

/// Real lookups of today, reduced for the screens.
struct LiveSnapshot {
    var blocked = 0
    var allowed = 0
    var apps: [AppItem] = []
    var feed: [LookupItem] = []
    var destinations: [Destination] = []
    var today = InsightPeriod.empty
    var topStopped: [NamedCount] = []
    var companies: [NamedCount] = []
    var reasons: [Reason] = []
}

@MainActor
final class Store: ObservableObject {
    let launch: LaunchOptions
    let tunnel: TunnelController
    private var bag = Set<AnyCancellable>()
    private var ticker: Task<Void, Never>?

    // data
    let demo: DemoFile?
    @Published var live = LiveSnapshot()
    @Published var useDemo: Bool
    @Published var feed: [LookupItem] = []
    private var feedCounter = 0

    // navigation
    @Published var tab: Tab = .today
    @Published var todayPath: [Screen] = []
    @Published var appsPath: [Screen] = []
    @Published var insightsPath: [Screen] = []
    @Published var securityPath: [Screen] = []
    @Published var sheet: Sheet?
    @Published var showStory = false
    @Published var showOnboarding: Bool

    // user state
    @Published var demoProtection = true
    @Published var unread = 3
    @Published var checked: [String: Bool] = [:]
    @Published var overrides: [String: Bool] = [:]          // domain -> blocked?
    @Published var appAllow: [String: Bool] = [:]           // "app|domain" -> allowed for that app
    @Published var prefs: [String: Bool] = ["breach": true, "policy": true, "digest": true]
    @Published var shareNames = false
    @Published var extraPending: [PendingApp] = []
    @Published var toastMessage: String?
    @Published var period = 0
    @Published var logFilter = 0

    private let engine: LiveEngine?

    init(launch: LaunchOptions = .parse()) {
        let tunnel = TunnelController()
        self.launch = launch
        self.tunnel = tunnel
        self.demo = DemoFile.load()
        self.engine = LiveEngine()
        let saved = UserDefaults.standard.object(forKey: "useDemo") as? Bool
        self.useDemo = launch.demo || (saved ?? false)
        let onboarded = UserDefaults.standard.bool(forKey: "onboarded")
        self.showOnboarding = launch.screen == "onboarding" || (launch.screen == nil && !onboarded)
        tunnel.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }.store(in: &bag)
        if useDemo { seedFeed() } else { refreshLive() }
        if let s = launch.screen { route(s) }
    }

    // MARK: lifecycle
    func start() {
        guard ticker == nil else { return }
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 2_600_000_000)
                self?.tick()
            }
        }
    }

    func tick() {
        if launch.still { return }
        if useDemo {
            guard protectionOn, let d = demo, !d.lookups.isEmpty else { return }
            let s = d.lookups[feedCounter % d.lookups.count]
            feed.insert(LookupItem(id: feedCounter, domain: s.d, app: s.app, kind: s.kind, blocked: s.status == "blocked", label: s.label, via: s.via, at: Date()), at: 0)
            feedCounter += 1
            feed = Array(feed.prefix(40))
        } else {
            refreshLive()
        }
    }

    private func seedFeed() {
        guard let d = demo else { return }
        let now = Date()
        feed = (0..<10).map { i in
            let s = d.lookups[i % d.lookups.count]
            return LookupItem(id: i, domain: s.d, app: s.app, kind: s.kind, blocked: s.status == "blocked", label: s.label, via: s.via,
                              at: now.addingTimeInterval(-Double(i * 7)))
        }
        feedCounter = 10
    }

    func refreshLive() {
        guard let engine = engine else { return }
        live = engine.snapshot(cards: demo?.apps ?? [])
        feed = live.feed
    }

    func setUseDemo(_ on: Bool) {
        useDemo = on
        UserDefaults.standard.set(on, forKey: "useDemo")
        if on { seedFeed() } else { refreshLive() }
    }

    // MARK: protection
    var protectionOn: Bool { return useDemo ? demoProtection : tunnel.isOn }
    func setProtection(_ on: Bool) {
        if useDemo { demoProtection = on } else { Task { await tunnel.setEnabled(on) } }
        toast(on ? "Protection on" : "Protection paused")
    }

    // MARK: derived data
    var apps: [AppItem] {
        if useDemo, let d = demo {
            let reviewed = d.apps.map { AppItem(id: $0.id, name: $0.name, letter: $0.letter, color: $0.color, seen: $0.seen, card: $0) }
            let pend = (d.pending + extraPending).map { AppItem(id: $0.id, name: $0.name, letter: $0.letter, color: $0.color, seen: $0.seen, card: nil) }
            return reviewed + pend
        }
        return live.apps + extraPending.map { AppItem(id: $0.id, name: $0.name, letter: $0.letter, color: $0.color, seen: $0.seen, card: nil) }
    }
    var cards: [ReviewCard] { return apps.compactMap { $0.card } }
    func app(_ id: String) -> AppItem? { return apps.first { $0.id == id } }

    var destinations: [Destination] { return useDemo ? (demo?.destinations ?? []) : live.destinations }
    var blockedToday: Int { return destinations.reduce(0) { $0 + $1.blocked } }
    var periods: [InsightPeriod] { return useDemo ? (demo?.insights.periods ?? []) : [live.today, .empty, .empty] }
    var topStopped: [NamedCount] { return useDemo ? (demo?.insights.topStopped ?? []) : live.topStopped }
    var companies: [NamedCount] { return useDemo ? (demo?.insights.companies ?? []) : live.companies }
    var countries: [NamedCount] { return useDemo ? (demo?.insights.countries ?? []) : [] }
    var reasons: [Reason] { return useDemo ? (demo?.insights.reasons ?? []) : live.reasons }
    var catalogue: [CatalogueApp] {
        let have = Set(apps.map { $0.id })
        return (demo?.catalogue ?? []).filter { !have.contains($0.id) }
    }
    func trackers(for appId: String) -> [TrackerRow] { return useDemo ? (demo?.appTrackers[appId] ?? []) : [] }

    func info(_ domain: String) -> DomainInfo {
        if useDemo { return demo?.domainInfo[domain] ?? .unknown }
        return engine?.info(domain) ?? .unknown
    }
    func isBlocked(_ domain: String) -> Bool {
        if let o = overrides[domain] { return o }
        if useDemo { return info(domain).list != nil }
        return feed.first { $0.domain == domain }?.blocked ?? (engine?.isBlocked(domain) ?? false)
    }
    func timesSeenToday(_ domain: String) -> Int {
        if let n = topStopped.first(where: { $0.name == domain }) { return n.value }
        return useDemo ? 8 + (domain.count * 7) % 60 : feed.filter { $0.domain == domain }.count
    }

    var averageScore: Int {
        let c = cards
        return c.isEmpty ? 0 : Int((Double(c.reduce(0) { $0 + $1.score }) / Double(c.count)).rounded())
    }
    var quickWins: [(card: ReviewCard, fix: Fix, key: String)] {
        return cards.sorted { $0.score < $1.score }.prefix(3).compactMap { c in c.fixes.first.map { (c, $0, "\(c.id):0") } }
    }

    // MARK: actions
    func toast(_ msg: String) {
        toastMessage = msg
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            if self?.toastMessage == msg { self?.toastMessage = nil }
        }
    }
    func toggleFix(_ key: String) {
        checked[key] = !(checked[key] ?? false)
        if checked[key] == true { toast("Nice. One less thing.") }
    }
    func openReport(_ id: String) {
        sheet = nil
        switch tab {
        case .today: todayPath.append(.report(id))
        case .apps: appsPath.append(.report(id))
        case .insights: insightsPath.append(.report(id))
        case .security: securityPath.append(.report(id))
        }
    }
    func push(_ s: Screen) {
        sheet = nil
        switch tab {
        case .today: todayPath.append(s)
        case .apps: appsPath.append(s)
        case .insights: insightsPath.append(s)
        case .security: securityPath.append(s)
        }
    }
    func goTab(_ t: Tab) {
        sheet = nil; showStory = false
        todayPath = []; appsPath = []; insightsPath = []; securityPath = []
        tab = t
    }
    func openUpdates() { unread = 0; push(.updates) }
    func addApp(_ c: CatalogueApp) {
        extraPending.append(PendingApp(id: c.id, name: c.name, letter: c.letter, color: c.color, seen: "just now"))
        sheet = nil
        toast("\(c.name) added. Reviewing now.")
    }
    func finishOnboarding() {
        UserDefaults.standard.set(true, forKey: "onboarded")
        showOnboarding = false
    }

    /// Jump to a screen by name (launch argument `-screen`, also used for CI screenshots).
    func route(_ name: String) {
        goTab(.today)
        switch name {
        case "today", "onboarding": break
        case "apps": tab = .apps
        case "insights": tab = .insights
        case "security": tab = .security
        case "report": tab = .apps; appsPath = [.report(cards.first?.id ?? "careem")]
        case "report-tiktok": tab = .apps; appsPath = [.report("tiktok")]
        case "log": tab = .insights; insightsPath = [.log(0)]
        case "updates": todayPath = [.updates]
        case "digest": showStory = true
        case "share": sheet = .share(nil)
        case "deletion": tab = .apps; appsPath = [.report(cards.first?.id ?? "careem")]; sheet = .deletion(cards.first?.id ?? "careem")
        case "domain": tab = .insights; sheet = .domain("app-measurement.com", "Careem", "api.careem.com 2s earlier")
        case "dest": sheet = .dest("meta")
        case "scam", "scam-result": tab = .security; sheet = .scam
        case "method": sheet = .method
        case "policy": sheet = .policy
        case "settings": sheet = .settings
        case "notifs": sheet = .notifs
        case "add": tab = .apps; sheet = .add
        case "accounts": tab = .security; sheet = .accounts
        case "breach": tab = .security; sheet = .breach
        default: break
        }
    }
}

// MARK: - Real lookups -> screens

/// Reads the on-device lookup log (written by the tunnel) and runs the shipped map over it.
final class LiveEngine {
    private let matcher: Matcher?
    private let store: QueryLogStore?
    private let blocklist: Blocklist?

    init?() {
        guard let url = Bundle.main.url(forResource: "map-bundle", withExtension: "json"),
              let data = try? Data(contentsOf: url), let bundle = try? MapBundle.load(data: data) else { return nil }
        matcher = Matcher(db: MapDB(bundle: bundle), usage: UsageStats(bundle: bundle))
        blocklist = Blocklist.fromBundle(bundle)
        store = TracelightShared.logURL().map { QueryLogStore(url: $0) }
    }

    func info(_ domain: String) -> DomainInfo {
        guard let hit = matcher?.db.lookup(domain) else { return .unknown }
        switch hit.kind {
        case .sdk: return DomainInfo(co: hit.label ?? "Tracker", cat: (hit.category ?? "tracker").capitalized, cc: "", list: "Tracker list", kind: "shared", app: nil)
        case .unique: let app = matcher?.db.displayName(hit.owners[0]) ?? hit.owners[0]
            return DomainInfo(co: app, cat: "App server", cc: "", list: nil, kind: "unique", app: app)
        default: return DomainInfo(co: "Unknown", cat: "Shared platform domain", cc: "", list: nil, kind: "shared", app: nil)
        }
    }
    func isBlocked(_ domain: String) -> Bool { return blocklist?.isBlocked(domain) ?? false }

    func snapshot(cards: [ReviewCard]) -> LiveSnapshot {
        guard let matcher = matcher, let store = store else { return LiveSnapshot() }
        var s = LiveSnapshot()
        let cal = Calendar.current
        let start = cal.startOfDay(for: Date()).timeIntervalSince1970
        let entries = store.readAll().filter { $0.ts >= start }
        s.blocked = entries.filter { $0.blocked }.count
        s.allowed = entries.count - s.blocked

        // apps
        let queries = entries.map { Query(ts: $0.ts, domain: $0.domain, blocked: $0.blocked) }
        let byId = Dictionary(uniqueKeysWithValues: cards.map { ($0.id, $0) })
        s.apps = matcher.match(queries).map { d in
            let card = byId[d.key]
            let letter = String(d.name.prefix(1)).uppercased()
            let color = card?.color ?? stableColor(d.name)
            return AppItem(id: d.key, name: d.name, letter: letter, color: color, seen: nil, card: card)
        }

        // feed (newest first)
        let recent = entries.suffix(40).reversed()
        s.feed = recent.enumerated().map { i, e in
            let hit = matcher.db.lookup(e.domain)
            let app = (hit?.kind == .unique) ? matcher.db.displayName(hit!.owners[0]) : nil
            let label = hit?.kind == .sdk ? (hit?.label ?? "Tracker") : (app != nil ? "First-party" : "No app match")
            return LookupItem(id: i, domain: e.domain, app: app, kind: app != nil ? "unique" : "shared", blocked: e.blocked, label: label, via: nil,
                              at: Date(timeIntervalSince1970: e.ts))
        }

        // trace destinations: blocked lookups grouped by who runs the tracker
        var byLabel: [String: Int] = [:]
        var categoryOf: [String: String] = [:]
        var topDomains: [String: Int] = [:]
        var byCategory: [String: Int] = [:]
        for e in entries where e.blocked {
            let hit = matcher.db.lookup(e.domain)
            let label = hit?.label ?? "Ad and tracker lists"
            byLabel[label, default: 0] += 1
            categoryOf[label] = (hit?.category ?? "tracker").capitalized
            topDomains[e.domain, default: 0] += 1
            byCategory[(hit?.category ?? "tracker").capitalized, default: 0] += 1
        }
        let top = byLabel.sorted { $0.value > $1.value }.prefix(5)
        s.destinations = top.map { Destination(id: $0.key, name: $0.key, sub: categoryOf[$0.key] ?? "Tracker", blocked: $0.value, allowed: nil, apps: []) }
        s.destinations.append(Destination(id: "apps", name: "App servers", sub: "What your apps need to work", blocked: 0, allowed: s.allowed, apps: []))
        s.topStopped = topDomains.sorted { $0.value > $1.value }.prefix(7).map { NamedCount(name: $0.key, value: $0.value) }
        s.companies = byLabel.sorted { $0.value > $1.value }.prefix(6).map { NamedCount(name: $0.key, value: $0.value) }
        s.reasons = byCategory.sorted { $0.value > $1.value }.map { Reason(name: $0.key, value: $0.value, sub: "Blocked by the tracker list") }

        // lookups by hour, today
        var all = [Int](repeating: 0, count: 24), stop = [Int](repeating: 0, count: 24)
        for e in entries {
            let h = cal.component(.hour, from: Date(timeIntervalSince1970: e.ts))
            all[h] += 1
            if e.blocked { stop[h] += 1 }
        }
        let labels = (0..<24).map { String(format: "%02d:00", $0) }
        let ticks = [(0, "12am"), (6, "6am"), (12, "12pm"), (18, "6pm"), (23, "Now")].map { Tick(index: $0.0, label: $0.1) }
        s.today = InsightPeriod(labels: labels, total: entries.count, stopped: s.blocked, factor: 1, ticks: ticks, all: all, stop: stop)
        return s
    }
}
