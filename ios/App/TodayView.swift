import SwiftUI
import TracelightCore

struct TodayView: View {
    @EnvironmentObject var store: Store
    @State private var shown: Double = 0

    private var dateLine: String {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_GB"); f.dateFormat = "EEEE d MMMM"
        return f.string(from: Date())
    }

    var body: some View {
        NavigationStack(path: $store.todayPath) {
            Page(title: "Today", subtitle: dateLine) {
                lightbox
                if store.useDemo { forYou }
                if !store.cards.isEmpty { phoneGrade }
                startHere
                if !store.quickWins.isEmpty {
                    Checklist(title: "Quick wins", items: store.quickWins.map { ($0.key, "\($0.card.name): \($0.fix.t.lowercased())", $0.fix.ios) })
                }
                VStack(spacing: 4) {
                    Text("We rate risk. We never call an app safe.").font(.system(size: 12.5)).foregroundColor(T.text2)
                    LinkButton(title: "How grades work") { store.sheet = .method }
                }
                .frame(maxWidth: .infinity).padding(.top, 24)
            }
            .toolbar { ToolbarItem(placement: .navigationBarTrailing) { topButtons } }
            .navigationDestination(for: Screen.self) { ScreenRouter(screen: $0) }
        }
    }

    private var topButtons: some View {
        HStack(spacing: 0) {
            CircleIcon(system: "bell", badge: store.unread > 0, label: "Updates") { store.openUpdates() }
            CircleIcon(system: "slider.horizontal.3", label: "Settings") { store.sheet = .settings }
        }
        .background(Capsule().fill(.ultraThinMaterial))
    }

    // MARK: lightbox
    private var lightbox: some View {
        let on = store.protectionOn
        let count = on ? store.blockedToday : 0
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    CountText(value: Double(count)).font(.system(size: 56, weight: .bold).monospacedDigit()).tracking(-2.2)
                        .foregroundColor(on ? T.ink : T.text3)
                    Text(on ? "trackers stopped today" : "Protection is paused. Trackers are getting through.")
                        .font(.system(size: 15)).foregroundColor(T.text2).fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                HStack(spacing: 6) {
                    Circle().fill(on ? T.ok : T.bad).frame(width: 7, height: 7)
                    Text(on ? "Protected" : "Paused").font(.system(size: 13, weight: .semibold))
                }
                .foregroundColor(on ? T.okInk : T.badInk)
                .padding(.horizontal, 11).frame(height: 28)
                .background(Capsule().fill(on ? T.ok.opacity(0.14) : T.badSoft))
            }
            if store.destinations.isEmpty {
                Text(on ? "Nothing yet. Use your phone and the map fills in." : "Turn protection on to start.")
                    .font(.system(size: 14)).foregroundColor(T.text2).frame(maxWidth: .infinity, minHeight: 90)
            } else {
                TraceMap(destinations: store.destinations, on: on, animated: !store.launch.still) { d in store.sheet = .dest(d.id) }
                    .padding(.top, 6)
            }
            Divider().padding(.top, 6)
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Protection").font(.system(size: 16, weight: .semibold))
                    Text(on ? "On. Nothing you browse reaches our servers." : "Turn it back on to block trackers.")
                        .font(.system(size: 13)).foregroundColor(T.text2)
                }
                Spacer()
                TLSwitch(isOn: Binding(get: { store.protectionOn }, set: { store.setProtection($0) }))
            }
            .padding(.top, 14)
            if !store.useDemo, let e = store.tunnel.errorMessage {
                Text(e).font(.system(size: 12)).foregroundColor(T.badInk).padding(.top, 8)
            }
        }
        .padding(.top, 20).padding(.horizontal, 18).padding(.bottom, 14)
        .background(RoundedRectangle(cornerRadius: T.cardRadius, style: .continuous).fill(T.card))
        .onAppear { withAnimation(store.launch.still ? nil : .easeOut(duration: 1.1)) { shown = Double(count) } }
        .onChange(of: count) { c in withAnimation(.easeOut(duration: 0.6)) { shown = Double(c) } }
    }

    // MARK: for you
    private struct Card: Identifiable { let id: Int; let icon: String; let title: String; let body: String; let cta: String; let run: () -> Void }

    private var forYouCards: [Card] {
        return [
            Card(id: 0, icon: "chart.bar", title: "Your week in privacy is ready", body: "8,090 trackers stopped, the busiest app, and who wanted your data most.", cta: "See your week") { store.showStory = true },
            Card(id: 1, icon: "moon", title: "TikTok was busy overnight", body: "166 tracker lookups between 1 and 5 am, while you weren’t using it.", cta: "Open TikTok’s report") { store.openReport("tiktok") },
            Card(id: 2, icon: "building.2", title: "Meta is inside 2 of your apps", body: "WhatsApp and Talabat both send data to Meta. We stopped 312 of those lookups today.", cta: "See the details") { store.sheet = .dest("meta") },
            Card(id: 3, icon: "globe", title: "41% of lookups went to the US", body: "Most of it is Google and Meta analytics, from apps you use in the UAE.", cta: "See where it goes") { store.goTab(.insights) },
            Card(id: 4, icon: "shield", title: "Protected 12 days in a row", body: "Your filter hasn’t been off since 21 October.", cta: "Share your report card") { store.sheet = .share(nil) },
        ]
    }

    private var forYou: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionLabel(title: "For you")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(forYouCards) { c in
                        VStack(alignment: .leading, spacing: 8) {
                            Image(systemName: c.icon).font(.system(size: 16, weight: .medium))
                                .frame(width: 34, height: 34).background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(T.soft2))
                            Text(c.title).font(.system(size: 17, weight: .semibold)).tracking(-0.3).fixedSize(horizontal: false, vertical: true)
                            Text(c.body).font(.system(size: 14)).foregroundColor(T.text2).fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 4)
                            Button(action: c.run) {
                                Text(c.cta).font(.system(size: 15, weight: .semibold)).foregroundColor(T.ink)
                                    .padding(.horizontal, 14).frame(height: 34).background(Capsule().fill(T.soft2))
                            }.buttonStyle(.plain)
                        }
                        .padding(18).frame(width: 268, height: 230, alignment: .topLeading)
                        .background(RoundedRectangle(cornerRadius: T.cardRadius, style: .continuous).fill(T.card))
                    }
                }
                .padding(.horizontal, 16)
            }
            .padding(.horizontal, -16)
        }
    }

    // MARK: your phone
    private var phoneGrade: some View {
        let cards = store.cards, avg = store.averageScore, g = Rubric.gradeLetter(avg)
        let risky = cards.filter { $0.score < 70 }.count
        let counts = ["A", "B", "C", "D", "F"].map { k in (k, cards.filter { $0.grade == k }.count) }
        return VStack(alignment: .leading, spacing: 0) {
            SectionLabel(title: "Your phone")
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 16) {
                    GradeGlyph(grade: g, size: 80)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(g == "C" ? "Worth tidying up" : (g < "C" ? "In decent shape" : "Needs attention")).font(.system(size: 20, weight: .bold)).tracking(-0.4)
                        Text("\(risky) of your \(cards.count) reviewed apps are elevated or high risk. Average score \(avg).")
                            .font(.system(size: 14)).foregroundColor(T.text2).fixedSize(horizontal: false, vertical: true)
                    }
                }
                HStack(spacing: 3) {
                    ForEach(cards.sorted { $0.score > $1.score }, id: \.id) { c in
                        RoundedRectangle(cornerRadius: 3).fill(distColor(c.grade)).frame(height: 10)
                    }
                }
                HStack(spacing: 14) {
                    ForEach(counts, id: \.0) { k, c in
                        HStack(spacing: 4) { Text(k).fontWeight(.bold); Text("\(c)").foregroundColor(T.text2) }.font(.system(size: 13))
                    }
                    Spacer()
                }
            }
            .card()
        }
    }

    private func distColor(_ g: String) -> Color {
        switch g { case "A": return T.soft2; case "B": return T.soft3; case "C": return T.text3; case "D": return T.bad.opacity(0.55); default: return T.bad }
    }

    // MARK: start here
    private var startHere: some View {
        let worst = store.apps.filter { $0.card != nil }.sorted { ($0.score ?? 0) < ($1.score ?? 0) }.prefix(3)
        return VStack(alignment: .leading, spacing: 0) {
            if worst.isEmpty {
                SectionLabel(title: "Apps")
                Text(store.useDemo ? "No reviewed apps yet." : "No apps seen yet. Turn protection on and use your phone: we recognise apps from the lookups they make.")
                    .font(.system(size: 14)).foregroundColor(T.text2).card()
            } else {
                SectionLabel(title: "Start here")
                ListCard {
                    ForEach(Array(worst.enumerated()), id: \.element.id) { i, a in
                        if i > 0 { Hairline() }
                        AppRow(app: a)
                    }
                }
            }
        }
    }
}

extension Rubric {
    /// The grade letter for a score (alias that reads better where the score is an average).
    static func gradeLetter(_ score: Int) -> String { return grade(score) }
}

/// Destinations of the pushed pages, shared by every tab's navigation stack.
struct ScreenRouter: View {
    let screen: Screen
    var body: some View {
        switch screen {
        case .report(let id): ReportView(appId: id)
        case .log(let f): LogView(initialFilter: f)
        case .updates: UpdatesView()
        }
    }
}
