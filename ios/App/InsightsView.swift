import SwiftUI

struct InsightsView: View {
    @EnvironmentObject var store: Store

    var body: some View {
        NavigationStack(path: $store.insightsPath) {
            Page(title: "Insights", subtitle: "What your apps did, and who they talked to.") {
                Segmented(labels: ["Today", "7 days", "30 days"], index: $store.period)
                let periods = store.periods
                let P = store.period < periods.count ? periods[store.period] : InsightPeriod.empty
                if P.isEmpty {
                    Text(store.period == 0 ? "No lookups yet today. Turn protection on and use your phone." : "Tracelight keeps lookups on this phone for 24 hours, so longer ranges need more history.")
                        .font(.system(size: 15)).foregroundColor(T.text2).card()
                } else {
                    top(P)
                    bottom(P)
                }
            }
            .toolbar { ToolbarItem(placement: .navigationBarTrailing) { CircleIcon(system: "slider.horizontal.3", label: "Settings") { store.sheet = .settings } } }
            .navigationDestination(for: Screen.self) { ScreenRouter(screen: $0) }
        }
    }

    @ViewBuilder private func top(_ P: InsightPeriod) -> some View {
        let f = P.factor
        ChartCard(period: P, animated: !store.launch.still)
        SectionLabel(title: "Most stopped", trailing: nil)
        ListCard {
            ForEach(Array(store.topStopped.prefix(5).enumerated()), id: \.element.name) { i, t in
                if i > 0 { Hairline() }
                let info = store.info(t.name)
                DomainRow(domain: t.name, sub: "\(info.co) · \(info.cat)", right: Fmt.n(Int((Double(t.value) * f).rounded()))) {
                    store.sheet = .domain(t.name, info.app, nil)
                }
            }
        }
        if !store.topStopped.isEmpty {
            HStack { Spacer(); LinkButton(title: "See all lookups") { store.push(.log(1)) } }.padding(.top, 8).padding(.horizontal, 4)
        }
    }

    @ViewBuilder private func bottom(_ P: InsightPeriod) -> some View {
        let f = P.factor
        let companies = store.companies.map { NamedCount(name: $0.name, value: Int((Double($0.value) * f).rounded())) }
        if !companies.isEmpty {
            SectionLabel(title: "Who your apps talk to")
            Donut(rows: companies, total: max(P.total, companies.reduce(0) { $0 + $1.value })) { name in
                let ids = ["Google": "google", "Meta": "meta", "ByteDance": "bytedance"]
                if let id = ids[name] { store.sheet = .dest(id) }
            }.card()
        }
        if !store.countries.isEmpty {
            SectionLabel(title: "Where it goes")
            let maxC = Double(store.countries.map { $0.value }.max() ?? 1)
            VStack(spacing: 12) {
                ForEach(store.countries, id: \.name) { c in
                    let nm = countryNames[c.name] ?? (c.name, "")
                    HStack(spacing: 12) {
                        Text(nm.1).font(.system(size: 24))
                        VStack(alignment: .leading, spacing: 5) {
                            HStack { Text(nm.0).font(.system(size: 15)); Spacer(); Text("\(c.value)%").font(.system(size: 15, weight: .bold).monospacedDigit()) }
                            GeometryReader { g in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(T.soft2)
                                    Capsule().fill(T.ink).frame(width: g.size.width * CGFloat(Double(c.value) / maxC))
                                }
                            }.frame(height: 5)
                        }
                    }
                }
            }.card()
        }
        if !store.reasons.isEmpty {
            SectionLabel(title: "Why we stopped it")
            ListCard {
                ForEach(Array(store.reasons.enumerated()), id: \.element.name) { i, r in
                    if i > 0 { Hairline() }
                    HStack {
                        VStack(alignment: .leading, spacing: 2) { Text(r.name).font(.system(size: 17)); Text(r.sub).font(.system(size: 13)).foregroundColor(T.text2) }
                        Spacer()
                        Text(Fmt.n(Int((Double(r.value) * f).rounded()))).font(.system(size: 17, weight: .semibold).monospacedDigit())
                    }.rowFrame()
                }
            }
        }
        SectionLabel(title: "Everything")
        ListCard {
            Button { store.push(.log(0)) } label: {
                HStack(spacing: 14) {
                    Image(systemName: "list.bullet").frame(width: 34, height: 34).background(RoundedRectangle(cornerRadius: 10).fill(T.soft2)).foregroundColor(T.ink)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Every lookup").font(.system(size: 17)).foregroundColor(T.ink)
                        Text("Live, searchable, matched to your apps").font(.system(size: 13)).foregroundColor(T.text2)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundColor(T.text3)
                }.rowFrame()
            }.buttonStyle(.plain)
        }
        Text(store.useDemo ? "Sample data. All of this is worked out on your iPhone." : "Worked out on your iPhone from today’s lookups.")
            .font(.system(size: 12.5)).foregroundColor(T.text2).frame(maxWidth: .infinity).padding(.top, 22)
    }
}

/// A tappable domain row (list of lookups and top-stopped domains).
struct DomainRow: View {
    @EnvironmentObject var store: Store
    let domain: String
    let sub: String
    var right: String? = nil
    var strongStop = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Text(String(store.info(domain).co.prefix(1))).font(.system(size: 14, weight: .semibold)).frame(width: 34, height: 34)
                    .background(RoundedRectangle(cornerRadius: 9).fill(T.soft2)).foregroundColor(T.ink)
                VStack(alignment: .leading, spacing: 2) {
                    DomainText(domain: domain, size: 15)
                    Text(sub).font(.system(size: 13)).foregroundColor(T.text2).lineLimit(1)
                }
                Spacer(minLength: 6)
                if let r = right { Text(r).font(.system(size: 15, weight: .semibold).monospacedDigit()).foregroundColor(T.ink) }
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundColor(T.text3)
            }.rowFrame()
        }.buttonStyle(.plain)
    }
}

// MARK: - chart

struct ChartCard: View {
    let period: InsightPeriod
    var animated = true
    @State private var scrub: Int? = nil

    private let W: CGFloat = 330, H: CGFloat = 132, pad: CGFloat = 4

    private func geometry(_ n: Int) -> (x: (Int) -> CGFloat, y: (Int, [Int]) -> CGFloat, base: CGFloat) {
        let mx = CGFloat(max(period.all.max() ?? 1, 1)) * 1.08, base = H - 20
        return ({ self.pad + CGFloat($0) * (self.W - 2 * self.pad) / CGFloat(max(n - 1, 1)) },
                { i, arr in base - CGFloat(arr[i]) / mx * (base - 8) }, base)
    }

    var body: some View {
        let pct = period.total > 0 ? Int((Double(period.stopped) / Double(period.total) * 100).rounded()) : 0
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Lookups").font(.system(size: 13, weight: .semibold)).foregroundColor(T.text2)
                    Text(Fmt.n(period.total)).font(.system(size: 34, weight: .bold).monospacedDigit()).tracking(-1)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    (Text(Fmt.n(period.stopped)).fontWeight(.bold).monospacedDigit() + Text(" stopped")).font(.system(size: 15))
                    Text("\(pct)% of all lookups").font(.system(size: 13)).foregroundColor(T.text2)
                }
            }
            chart.frame(height: 132 * 1.0).aspectRatio(W / H, contentMode: .fit)
            HStack(spacing: 14) {
                legend(T.text3, "All lookups"); legend(T.ink, "Stopped")
                Spacer(); Text("Drag to explore").font(.system(size: 12)).foregroundColor(T.text2)
            }
        }.card()
    }

    private func legend(_ c: Color, _ t: String) -> some View {
        HStack(spacing: 6) { Capsule().fill(c).frame(width: 14, height: 3); Text(t).font(.system(size: 12)).foregroundColor(T.text2) }
    }

    private var chart: some View {
        GeometryReader { geo in
            let s = geo.size.width / W
            ZStack(alignment: .topLeading) {
                Canvas { ctx, _ in draw(&ctx, s: s) }
                if let i = scrub, i < period.all.count {
                    let g = geometry(period.all.count)
                    let label = "\(period.labels[i]) · \(Fmt.n(period.all[i])) lookups · \(Fmt.n(period.stop[i])) stopped"
                    Text(label).font(.system(size: 12, weight: .medium)).padding(.horizontal, 10).padding(.vertical, 5)
                        .background(Capsule().fill(.ultraThinMaterial)).fixedSize()
                        .position(x: min(max(g.x(i) * s, 110), geo.size.width - 110), y: 6)
                }
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { v in
                let n = period.all.count
                let x = v.location.x / s
                scrub = max(0, min(n - 1, Int(((x - pad) / ((W - 2 * pad) / CGFloat(max(n - 1, 1)))).rounded())))
            }.onEnded { _ in scrub = nil })
        }
    }

    private func curve(_ arr: [Int], _ s: CGFloat, closeTo base: CGFloat? = nil) -> Path {
        let n = arr.count, g = geometry(n)
        var p = Path()
        for i in 0..<n {
            let pt = CGPoint(x: g.x(i) * s, y: g.y(i, arr) * s)
            if i == 0 { p.move(to: pt); continue }
            let prev = CGPoint(x: g.x(i - 1) * s, y: g.y(i - 1, arr) * s)
            let cx = (prev.x + pt.x) / 2
            p.addCurve(to: pt, control1: CGPoint(x: cx, y: prev.y), control2: CGPoint(x: cx, y: pt.y))
        }
        if let b = base {
            p.addLine(to: CGPoint(x: g.x(n - 1) * s, y: b * s)); p.addLine(to: CGPoint(x: g.x(0) * s, y: b * s)); p.closeSubpath()
        }
        return p
    }

    private func draw(_ ctx: inout GraphicsContext, s: CGFloat) {
        let n = period.all.count
        guard n > 1 else { return }
        let g = geometry(n)
        ctx.fill(curve(period.all, s, closeTo: g.base), with: .color(T.soft1))
        var line = Path(); line.move(to: CGPoint(x: 0, y: g.base * s)); line.addLine(to: CGPoint(x: W * s, y: g.base * s))
        ctx.stroke(line, with: .color(Color(uiColor: .opaqueSeparator)), lineWidth: 1 * s)
        ctx.stroke(curve(period.all, s), with: .color(T.text3), style: StrokeStyle(lineWidth: 1.6 * s, lineCap: .round, lineJoin: .round))
        ctx.stroke(curve(period.stop, s), with: .color(T.ink), style: StrokeStyle(lineWidth: 2.2 * s, lineCap: .round, lineJoin: .round))
        for t in period.ticks where t.index < n {
            let anchor: UnitPoint = t.index == 0 ? .bottomLeading : (t.index == n - 1 ? .bottomTrailing : .bottom)
            ctx.draw(Text(t.label).font(.system(size: 9.5 * s)).foregroundColor(T.text2), at: CGPoint(x: g.x(t.index) * s, y: (H - 4) * s), anchor: anchor)
        }
        if let i = scrub, i < n {
            var cur = Path(); cur.move(to: CGPoint(x: g.x(i) * s, y: 0)); cur.addLine(to: CGPoint(x: g.x(i) * s, y: g.base * s))
            ctx.stroke(cur, with: .color(T.text3), lineWidth: 1 * s)
            for (arr, c) in [(period.all, T.text3), (period.stop, T.ink)] {
                let pt = CGPoint(x: g.x(i) * s, y: g.y(i, arr) * s)
                ctx.fill(Path(ellipseIn: CGRect(x: pt.x - 3.5 * s, y: pt.y - 3.5 * s, width: 7 * s, height: 7 * s)), with: .color(c))
            }
        }
    }
}

// MARK: - donut

struct Donut: View {
    let rows: [NamedCount]
    let total: Int
    let onTap: (String) -> Void
    private let shades: [Double] = [1.0, 0.7, 0.48, 0.32, 0.2, 0.1]

    var body: some View {
        HStack(spacing: 18) {
            ZStack {
                Canvas { ctx, size in
                    let k = size.width / 132, r = 50 * k
                    let center = CGPoint(x: size.width / 2, y: size.height / 2)
                    var start = -Double.pi / 2
                    let sum = Double(max(rows.reduce(0) { $0 + $1.value }, 1))
                    for (i, row) in rows.enumerated() {
                        let span = Double(row.value) / Double(max(total, 1)) * 2 * Double.pi
                        let gap = 2.0 / 50.0                                  // 2 units of arc, as in the prototype
                        var p = Path()
                        p.addArc(center: center, radius: r, startAngle: .radians(start), endAngle: .radians(start + max(0, span - gap)), clockwise: false)
                        ctx.stroke(p, with: .color(Color.primary.opacity(shades[min(i, shades.count - 1)])), style: StrokeStyle(lineWidth: 16 * k))
                        start += span
                        _ = sum
                    }
                }
                VStack(spacing: 0) {
                    Text(total >= 10000 ? "\(Int((Double(total) / 1000).rounded()))k" : Fmt.n(total)).font(.system(size: 22, weight: .bold).monospacedDigit())
                    Text("lookups").font(.system(size: 11)).foregroundColor(T.text2)
                }
            }
            .frame(width: 132, height: 132)
            VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(rows.enumerated()), id: \.element.name) { i, row in
                    Button { onTap(row.name) } label: {
                        HStack(spacing: 8) {
                            Circle().fill(Color.primary.opacity(shades[min(i, shades.count - 1)])).frame(width: 9, height: 9)
                            Text(row.name).font(.system(size: 14)).foregroundColor(T.ink)
                            Spacer()
                            Text("\(Int((Double(row.value) / Double(max(total, 1)) * 100).rounded()))%").font(.system(size: 14, weight: .bold).monospacedDigit()).foregroundColor(T.ink)
                        }.padding(.vertical, 4)
                    }.buttonStyle(.plain)
                }
            }
        }
    }
}

// MARK: - every lookup

struct LogView: View {
    @EnvironmentObject var store: Store
    @State private var filter: Int
    @State private var query = ""

    init(initialFilter: Int) { _filter = State(initialValue: initialFilter) }

    private func rows() -> [LookupItem] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        return store.feed.filter { x in
            (filter == 0 || (filter == 1) == store.isBlocked(x.domain)) && (q.isEmpty || x.domain.contains(q) || (x.app ?? "").lowercased().contains(q))
        }.prefix(40).map { $0 }
    }

    var body: some View {
        Page(title: "Every lookup", subtitle: "Live on this iPhone. Tap one to see where it went.") {
            SearchField(placeholder: "Search domains or apps", text: $query)
            Segmented(labels: ["All", "Stopped", "Allowed"], index: $filter)
            TimelineView(.periodic(from: .now, by: 3)) { tl in
                let list = rows()
                if list.isEmpty {
                    Text(query.isEmpty ? "No lookups yet." : "No lookups match “\(query)”.").font(.system(size: 15)).foregroundColor(T.text2)
                        .frame(maxWidth: .infinity).card()
                } else {
                    ListCard {
                        ForEach(Array(list.enumerated()), id: \.element.id) { i, x in
                            if i > 0 { Hairline() }
                            let blocked = store.isBlocked(x.domain)
                            let appText = x.app.map { $0 + (x.kind == "shared" ? " (likely)" : "") } ?? "No app match"
                            DomainRow(domain: x.domain, sub: "\(blocked ? "Stopped" : "Allowed") · \(appText) · \(Fmt.age(x.at, now: tl.date))") {
                                store.sheet = .domain(x.domain, x.app, x.via)
                            }
                        }
                    }
                }
            }
        }
    }
}

// MARK: - lookup detail

struct DomainSheet: View {
    @EnvironmentObject var store: Store
    let domain: String
    let app: String?
    let via: String?

    private func rich(_ s: String) -> Text { return Text(LocalizedStringKey(s)) }

    var body: some View {
        let inf = store.info(domain), blocked = store.isBlocked(domain)
        let country = countryNames[inf.cc]
        let shared = inf.kind == "shared"
        let from = app ?? inf.app
        let times = store.timesSeenToday(domain)
        SheetScaffold(title: "Lookup") {
            VStack(alignment: .leading, spacing: 10) {
                DomainText(domain: domain, size: 22, lines: 2)
                Pill(text: blocked ? "Stopped on this iPhone" : "Allowed", icon: blocked ? "shield" : "checkmark", stop: blocked)
            }.frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .leading, spacing: 14) {
                row("iphone", from != nil ? "From **\(from!)**\(shared ? " (likely)" : "")" : "From **an app we couldn’t match**")
                row("building.2", "Owned by **\(inf.co)** · \(inf.cat)")
                if let c = country { row("globe", "Headed to **\(c.0)** \(c.1)") }
                row(blocked ? "shield" : "checkmark", blocked ? "Stopped by **\(store.overrides[domain] != nil ? "your block list" : (inf.list ?? "the tracker list"))**"
                                                              : (store.overrides[domain] != nil ? "Allowed by **you**" : "Allowed: the app needs it to work"))
                row("clock", "Seen **\(times)** times today")
            }.card().padding(.top, 16)
            SectionLabel(title: "How we matched it")
            let how: String = !shared ? "Only **\(from ?? inf.co)** uses this address, so one lookup is enough to know it’s running."
                : (from != nil ? "Many apps use this address, so it can’t identify one alone. We matched it to **\(from!)**\(via != nil ? " because \(via!)" : " from the lookups around it")."
                               : "Many apps use this address and nothing nearby gave it away. We don’t guess; it stays as tracker evidence.")
            rich(how).font(.system(size: 15)).foregroundColor(T.text2).card()
            actions(blocked)
        }
    }

    @ViewBuilder private func actions(_ blocked: Bool) -> some View {
        if store.useDemo {
            VStack(spacing: 12) {
                PrimaryButton(title: blocked ? "Allow this domain" : "Block this domain", secondary: blocked) {
                    store.overrides[domain] = !blocked
                    store.sheet = nil
                    store.toast(blocked ? "Allowed. Your apps can reach it again." : "Blocked on this iPhone")
                }
                LinkButton(title: "Wrong app? Tell us") { store.sheet = nil; store.toast("Thanks. Your correction is anonymous.") }
            }.padding(.top, 18)
        } else {
            Text("Per-domain allow and block rules are not built yet. This page is for information.")
                .font(.system(size: 13)).foregroundColor(T.text2).padding(.top, 14)
        }
    }

    private func row(_ icon: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon).foregroundColor(T.text2).frame(width: 22)
            rich(text).font(.system(size: 16)).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }
}

// MARK: - destination (trace map tap)

struct DestSheet: View {
    @EnvironmentObject var store: Store
    let id: String
    var body: some View {
        if let d = store.destinations.first(where: { $0.id == id }) ?? store.demo?.destinations.first(where: { $0.id == id }) {
            let on = store.protectionOn
            let sent = d.apps.compactMap { store.app($0) }
            SheetScaffold(title: d.name) {
                Text(d.sub).font(.system(size: 15)).foregroundColor(T.text2).padding(.bottom, 14)
                HStack(spacing: 14) {
                    Text(Fmt.n(d.isAppServers ? (d.allowed ?? 0) : d.blocked)).font(.system(size: 40, weight: .bold).monospacedDigit())
                    Text(d.isAppServers ? "lookups allowed today" : (on ? "lookups stopped today" : "lookups got through today")).font(.system(size: 15)).foregroundColor(T.text2)
                }.card()
                if !sent.isEmpty {
                    SectionLabel(title: "Sent by")
                    ListCard {
                        ForEach(Array(sent.enumerated()), id: \.element.id) { i, a in
                            if i > 0 { Hairline() }
                            AppRow(app: a)
                        }
                    }
                }
                Text((d.isAppServers ? "Apps need these to work, so we let them through." : "These requests never left your phone.") + (store.useDemo ? " Sample data." : ""))
                    .font(.system(size: 12.5)).foregroundColor(T.text2).padding(.top, 18)
            }
        } else {
            SheetScaffold(title: "Destination") { Text("Nothing to show.").foregroundColor(T.text2) }
        }
    }
}
