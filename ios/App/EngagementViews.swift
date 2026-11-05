import SwiftUI
import TracelightCore

// MARK: - Updates inbox

struct UpdatesView: View {
    @EnvironmentObject var store: Store

    private struct Update: Identifiable {
        let id: Int; let isNew: Bool; let icon: String; let title: String; let body: String; let time: String; let run: () -> Void
    }

    private var updates: [Update] {
        return [
            Update(id: 0, isNew: true, icon: "list.bullet", title: "Talabat changed its privacy policy", body: "It now says your order history may be used to improve AI features.", time: "2h") { store.sheet = .policy },
            Update(id: 1, isNew: true, icon: "chart.bar", title: "Your week in privacy is ready", body: "8,090 trackers stopped. See who wanted your data most.", time: "Sun") { store.showStory = true },
            Update(id: 2, isNew: true, icon: "shield", title: "New tracker in Truecaller", body: "It started contacting app.adjust.com on Friday. We stopped it.", time: "Fri") { store.openReport("truecaller") },
            Update(id: 3, isNew: false, icon: "square.grid.2x2", title: "New app spotted: Noon", body: "Recognised from its lookups. Its review is in progress.", time: "Thu") { store.goTab(.apps) },
            Update(id: 4, isNew: false, icon: "bell", title: "TikTok’s grade dropped to D", body: "A €530M regulator fine now counts toward its score.", time: "27 Oct") { store.openReport("tiktok") },
        ]
    }

    var body: some View {
        Page(title: "Updates", subtitle: "What changed in the apps you use.") {
            if store.useDemo {
                group("New", updates.filter { $0.isNew })
                group("Earlier", updates.filter { !$0.isNew })
                HStack { Spacer(); LinkButton(title: "Choose what we notify you about") { store.sheet = .notifs }; Spacer() }.padding(.top, 20)
            } else {
                Text("Nothing new. We’ll tell you when an app you use changes what it collects, or starts contacting a new tracker.")
                    .font(.system(size: 15)).foregroundColor(T.text2).card()
                HStack { Spacer(); LinkButton(title: "Choose what we notify you about") { store.sheet = .notifs }; Spacer() }.padding(.top, 20)
            }
        }
    }

    @ViewBuilder private func group(_ title: String, _ items: [Update]) -> some View {
        SectionLabel(title: title)
        ListCard {
            ForEach(Array(items.enumerated()), id: \.element.id) { i, u in
                if i > 0 { Hairline() }
                Button(action: u.run) {
                    HStack(alignment: .top, spacing: 14) {
                        Image(systemName: u.icon).font(.system(size: 16, weight: .medium)).foregroundColor(T.ink)
                            .frame(width: 34, height: 34).background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(T.soft2))
                        VStack(alignment: .leading, spacing: 3) {
                            HStack { Text(u.title).font(.system(size: 16, weight: .semibold)).foregroundColor(T.ink); Spacer(); Text(u.time).font(.system(size: 13)).foregroundColor(T.text2) }
                            Text(u.body).font(.system(size: 14)).foregroundColor(T.text2).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                        }
                        if u.isNew { Circle().fill(T.ink).frame(width: 8, height: 8).padding(.top, 6).accessibilityLabel("New") }
                    }.rowFrame()
                }.buttonStyle(.plain)
            }
        }
    }
}

// MARK: - sheets

struct PolicySheet: View {
    @EnvironmentObject var store: Store
    var body: some View {
        SheetScaffold(title: "Talabat’s policy changed") {
            Text("Changed on 30 October. We re-read the whole policy for you; here’s what’s different.").font(.system(size: 15)).foregroundColor(T.text2).padding(.bottom, 12)
            VStack(alignment: .leading, spacing: 14) {
                diff("+", "We may use your order history and in-app activity to **develop and improve AI features**.", add: true)
                diff("+", "We may share data with **other companies in our group** for the same purpose.", add: true)
                diff("−", "We do not use your personal data to train machine learning models.", add: false)
            }.card()
            SectionLabel(title: "What it means for its grade")
            HStack(spacing: 14) {
                GradeGlyph(grade: "C", size: 44)
                Text("Still **65**. AI training isn’t in our rubric yet, so we flag it here instead of guessing a penalty.").font(.system(size: 15)).foregroundColor(T.text2)
            }.card()
            VStack(spacing: 12) {
                PrimaryButton(title: "Opt out of AI use") { store.toast("Opens Talabat’s privacy settings") }
                LinkButton(title: "Open Talabat’s report") { store.openReport("talabat") }
            }.padding(.top, 18)
            Text("Sample change for the prototype.").font(.system(size: 12.5)).foregroundColor(T.text2).frame(maxWidth: .infinity).padding(.top, 14)
        }
    }

    private func diff(_ sign: String, _ text: String, add: Bool) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(sign).font(.system(size: 16, weight: .bold)).frame(width: 24, height: 24)
                .background(Circle().fill(add ? T.ok.opacity(0.18) : T.badSoft)).foregroundColor(add ? T.okInk : T.badInk)
            Text(LocalizedStringKey(text)).font(.system(size: 15)).strikethrough(!add, color: T.text3).foregroundColor(add ? T.ink : T.text2).fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct NotifsSheet: View {
    @EnvironmentObject var store: Store
    private let rows: [(String, String, String)] = [
        ("breach", "Breaches in apps you use", "Within a day of a public notice"), ("policy", "Privacy policy changes", "When an app changes what it collects"),
        ("tracker", "New trackers in your apps", "When an app starts contacting a new one"), ("digest", "Weekly digest", "Sundays at 6 pm"),
        ("newapp", "New apps spotted", "The first time we recognise an app"),
    ]
    var body: some View {
        SheetScaffold(title: "Notifications") {
            Text("Only things that change your risk. You pick.").font(.system(size: 15)).foregroundColor(T.text2).padding(.bottom, 14)
            ListCard {
                ForEach(Array(rows.enumerated()), id: \.offset) { i, r in
                    if i > 0 { Hairline() }
                    InfoRow(title: r.1, subtitle: r.2) { TLSwitch(isOn: Binding(get: { store.prefs[r.0] ?? false }, set: { store.prefs[r.0] = $0 })) }
                }
            }
            Text("We never send marketing notifications. Focus and quiet hours are respected.").font(.system(size: 12.5)).foregroundColor(T.text2).frame(maxWidth: .infinity).padding(.top, 18)
        }
    }
}

struct SettingsSheet: View {
    @EnvironmentObject var store: Store
    var body: some View {
        SheetScaffold(title: "Settings") {
            ListCard {
                InfoRow(title: "Protection", subtitle: "Block trackers on this iPhone") { TLSwitch(isOn: Binding(get: { store.protectionOn }, set: { store.setProtection($0) })) }
                Hairline()
                InfoRow(title: "Use sample data", subtitle: "Show the prototype’s sample apps and numbers") {
                    TLSwitch(isOn: Binding(get: { store.useDemo }, set: { store.setUseDemo($0) }))
                }
            }
            SectionLabel(title: "Where allowed lookups go")
            ResolverPicker()
            SectionLabel(title: "How we see your apps")
            Text("**Apps you actually use.** We recognise them from the lookups your iPhone makes. iPhone doesn’t let any app list what’s installed, so we never claim to see everything.")
                .font(.system(size: 15)).card()
            SectionLabel(title: "Privacy")
            Text("**We never see your phone.** Filtering and matching happen on the device. No account, and no traffic through our servers.").font(.system(size: 15)).card()
            SectionLabel(title: "About")
            ListCard {
                navRow("How grades work") { store.sheet = .method }
                Hairline()
                navRow("Notifications") { store.sheet = .notifs }
                Hairline()
                navRow("Replay the welcome") { store.sheet = nil; store.showOnboarding = true }
            }
        }
    }
    private func navRow(_ t: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) { InfoRow(title: t) { Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundColor(T.text3) } }.buttonStyle(.plain)
    }
}

struct MethodSheet: View {
    private let rows: [(String, String)] = [
        ("Ad or ad-capable SDKs", "−10, or −25 above 10"), ("Says it tracks you across apps, or shows third-party ads", "−10"),
        ("Sensitive data: precise location, contacts, texts, calls, face, voice or typing", "−10 to −15"), ("Fine or breach in the last 5 years", "−15, or −5 if older"),
        ("Sends data to a country a regulator found unsafe", "−15"), ("Says one thing, does another (with evidence)", "−20"),
    ]
    var body: some View {
        SheetScaffold(title: "How grades work") {
            Text("Every app starts at 100. We only subtract what we can show you evidence for.").font(.system(size: 15)).foregroundColor(T.text2).padding(.bottom, 12)
            HStack(spacing: 10) {
                ForEach([("A", "85+"), ("B", "70–84"), ("C", "55–69"), ("D", "40–54"), ("F", "<40")], id: \.0) { g, r in
                    VStack(spacing: 4) { GradeGlyph(grade: g, size: 40); Text(r).font(.system(size: 11)).foregroundColor(T.text2) }.frame(maxWidth: .infinity)
                }
            }.padding(.bottom, 14)
            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.offset) { i, r in
                    HStack(alignment: .top, spacing: 12) {
                        Text(r.0).font(.system(size: 15)).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 8)
                        Text(r.1).font(.system(size: 15, weight: .bold)).multilineTextAlignment(.trailing)
                    }.padding(.vertical, 12)
                    if i < rows.count - 1 { Divider() }
                }
            }.padding(.horizontal, 20).background(RoundedRectangle(cornerRadius: T.cardRadius, style: .continuous).fill(T.card))
            SectionLabel(title: "Our promises")
            ListCard {
                ForEach(Array(["Every grade links to its evidence.", "This method is public.", "We rate risk. We never call an app safe."].enumerated()), id: \.offset) { i, t in
                    if i > 0 { Hairline() }
                    HStack(spacing: 14) {
                        Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundColor(T.okInk).frame(width: 30, height: 30).background(Circle().fill(T.ok.opacity(0.16)))
                        Text(t).font(.system(size: 16))
                        Spacer()
                    }.rowFrame()
                }
            }
        }
    }
}

// MARK: - share card

struct ShareSheet: View {
    @EnvironmentObject var store: Store
    let appId: String?
    @Environment(\.displayScale) private var scale
    @State private var image: Image?

    private var poster: some View { Poster(appId: appId, showNames: store.shareNames).environmentObject(store).frame(width: 340) }

    var body: some View {
        SheetScaffold(title: appId == nil ? "Share your report card" : "Share this report") {
            poster
            if appId == nil {
                ListCard {
                    InfoRow(title: "Show app names", subtitle: "Off keeps which apps you use private") { TLSwitch(isOn: $store.shareNames) }
                }.padding(.top, 14)
            }
            shareButton.padding(.top, 14)
        }
    }

    @ViewBuilder private var shareButton: some View {
        let r = ImageRenderer(content: poster.environment(\.colorScheme, .light))
        let _ = (r.scale = scale)
        if let ui = r.uiImage {
            ShareLink(item: Image(uiImage: ui), preview: SharePreview("My Tracelight report card", image: Image(uiImage: ui))) {
                HStack(spacing: 8) { Image(systemName: "square.and.arrow.up"); Text("Share").font(.system(size: 17, weight: .semibold)) }
                    .foregroundColor(T.onInk).frame(maxWidth: .infinity).frame(height: 52).background(Capsule().fill(T.ink))
            }
        }
    }
}

struct Poster: View {
    @EnvironmentObject var store: Store
    let appId: String?
    let showNames: Bool

    private var dateText: String { let f = DateFormatter(); f.locale = Locale(identifier: "en_GB"); f.dateFormat = "d MMM yyyy"; return f.string(from: Date()) }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 8) {
                Circle().fill(Color.black).frame(width: 18, height: 18).overlay(Circle().fill(Color.white).frame(width: 8, height: 8))
                Text("Tracelight").font(.system(size: 15, weight: .bold))
                Spacer(); Text(dateText).font(.system(size: 12)).foregroundColor(.gray)
            }
            if let id = appId, let c = store.app(id)?.card { appPoster(c) } else { phonePoster }
        }
        .foregroundColor(.black).padding(22).background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(Color.white))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).stroke(Color.black.opacity(0.08), lineWidth: 1))
    }

    private var phonePoster: some View {
        let cards = store.cards, avg = store.averageScore, g = Rubric.grade(avg)
        return VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 16) {
                GradeGlyph(grade: g, size: 80).environment(\.colorScheme, .light)
                VStack(alignment: .leading, spacing: 2) {
                    Text("My phone’s privacy grade").font(.system(size: 13)).foregroundColor(.gray)
                    Text(g == "C" ? "Worth tidying up" : "Reviewed").font(.system(size: 22, weight: .bold))
                }
            }
            HStack(spacing: 24) {
                VStack(alignment: .leading) { Text(Fmt.n(store.blockedToday)).font(.system(size: 26, weight: .bold).monospacedDigit()); Text("trackers stopped today").font(.system(size: 12)).foregroundColor(.gray) }
                VStack(alignment: .leading) { Text("38%").font(.system(size: 26, weight: .bold).monospacedDigit()); Text("of lookups went to Google").font(.system(size: 12)).foregroundColor(.gray) }
            }
            if showNames {
                VStack(spacing: 8) {
                    ForEach(cards.sorted { $0.score < $1.score }, id: \.id) { c in
                        HStack { Text(c.name).font(.system(size: 15)); Spacer(); GradeGlyph(grade: c.grade, size: 26).environment(\.colorScheme, .light) }
                    }
                }
            } else {
                HStack(spacing: 14) {
                    ForEach(["A", "B", "C", "D", "F"], id: \.self) { k in
                        HStack(spacing: 4) { Text(k).fontWeight(.bold); Text("\(cards.filter { $0.grade == k }.count)").foregroundColor(.gray) }.font(.system(size: 15))
                    }
                }
            }
            Text("Checked on my iPhone. Nothing left it.").font(.system(size: 12)).foregroundColor(.gray)
        }
    }

    private func appPoster(_ c: ReviewCard) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 16) {
                GradeGlyph(grade: c.grade, size: 80).environment(\.colorScheme, .light)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(c.name) · \((riskText[c.grade] ?? "").lowercased())").font(.system(size: 13)).foregroundColor(.gray)
                    Text("\(c.score) out of 100").font(.system(size: 22, weight: .bold))
                }
            }
            Text(stripRisk(c.verdict)).font(.system(size: 15)).fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 6) {
                ForEach(c.deductions, id: \.self) { d in HStack { Text(d.label).font(.system(size: 14)); Spacer(); Text("−\(d.points)").font(.system(size: 14, weight: .bold)) } }
            }
            Text("Every grade links to its evidence.").font(.system(size: 12)).foregroundColor(.gray)
        }
    }
}

// MARK: - weekly digest (story)

struct DigestView: View {
    @EnvironmentObject var store: Store
    @State private var index = 0
    @State private var progress: CGFloat = 0
    private let timer = Timer.publish(every: 0.05, on: .main, in: .common).autoconnect()
    private let total = 5

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            slide(index).padding(.horizontal, 28).padding(.top, 70).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).id(index)
            HStack(spacing: 0) {
                Color.clear.contentShape(Rectangle()).onTapGesture { go(index - 1) }
                Color.clear.contentShape(Rectangle()).onTapGesture { go(index + 1) }
            }
            VStack(spacing: 14) {
                HStack(spacing: 4) {
                    ForEach(0..<total, id: \.self) { i in
                        GeometryReader { g in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.white.opacity(0.25))
                                Capsule().fill(Color.white).frame(width: g.size.width * (i < index ? 1 : (i == index ? progress : 0)))
                            }
                        }.frame(height: 3)
                    }
                }
                HStack { Spacer(); Button { close() } label: { Image(systemName: "xmark").font(.system(size: 14, weight: .bold)).foregroundColor(.white).frame(width: 34, height: 34).background(Circle().fill(Color.white.opacity(0.18))) }.accessibilityLabel("Close") }
                Spacer()
            }.padding(.horizontal, 16).padding(.top, 14)
        }
        .environment(\.colorScheme, .dark)
        .onReceive(timer) { _ in
            guard !store.launch.still else { return }
            progress += 0.05 / 6
            if progress >= 1 { go(index + 1) }
        }
    }

    private func go(_ i: Int) {
        if i >= total { close(); return }
        index = max(0, i); progress = 0
    }
    private func close() { store.showStory = false }

    private func kicker(_ t: String) -> some View { Text(t).font(.system(size: 14, weight: .semibold)).foregroundColor(.white.opacity(0.6)).padding(.bottom, 10) }
    private func big(_ t: String) -> some View { Text(t).font(.system(size: 88, weight: .bold).monospacedDigit()).tracking(-3).foregroundColor(.white) }
    private func head(_ t: String) -> some View { Text(t).font(.system(size: 34, weight: .bold)).tracking(-0.8).foregroundColor(.white).fixedSize(horizontal: false, vertical: true) }
    private func lead(_ t: String) -> some View { Text(t).font(.system(size: 17)).foregroundColor(.white.opacity(0.65)).fixedSize(horizontal: false, vertical: true).padding(.top, 14) }

    @ViewBuilder private func slide(_ i: Int) -> some View {
        let done = store.checked.values.filter { $0 }.count
        switch i {
        case 0:
            VStack(alignment: .leading, spacing: 0) {
                kicker("Your week · 26 Oct – 1 Nov"); big("8,090"); head("trackers stopped before they left your iPhone.")
                lead("6% more than last week, mostly from TikTok and Truecaller.")
            }
        case 1:
            VStack(alignment: .leading, spacing: 0) {
                kicker("Busiest tracker app"); head("TikTok"); big("1,140")
                lead("tracker lookups this week. Most came between 1 and 5 am, while you weren’t using it.")
                HStack(alignment: .bottom, spacing: 10) {
                    ForEach(Array([("T", 120), ("W", 150), ("T", 190), ("F", 140), ("S", 170), ("S", 210), ("M", 160)].enumerated()), id: \.offset) { _, d in
                        VStack(spacing: 6) {
                            Capsule().fill(Color.white.opacity(d.1 == 210 ? 1 : 0.55)).frame(height: 18 + CGFloat(d.1 - 120) / 90 * 82)
                            Text(d.0).font(.system(size: 12)).foregroundColor(.white.opacity(0.6))
                        }.frame(maxWidth: .infinity)
                    }
                }.frame(height: 130, alignment: .bottom).padding(.top, 24)
            }
        case 2:
            VStack(alignment: .leading, spacing: 0) {
                kicker("Who wanted your data most"); head("Google")
                VStack(spacing: 12) {
                    ForEach([("Google", 38), ("Apple", 12), ("Meta", 22), ("ByteDance", 11)].sorted { $0.1 > $1.1 }, id: \.0) { n, p in
                        VStack(alignment: .leading, spacing: 5) {
                            HStack { Text(n).foregroundColor(.white); Spacer(); Text("\(p)%").fontWeight(.bold).foregroundColor(.white) }.font(.system(size: 16))
                            GeometryReader { g in ZStack(alignment: .leading) { Capsule().fill(Color.white.opacity(0.2)); Capsule().fill(Color.white).frame(width: g.size.width * CGFloat(p) / 38) } }.frame(height: 5)
                        }
                    }
                }.padding(.top, 22)
                lead("Mostly analytics SDKs built into Careem, Talabat and Truecaller.")
            }
        case 3:
            VStack(alignment: .leading, spacing: 0) {
                if done > 0 {
                    kicker("You took action"); big("\(done)"); head(done == 1 ? "fix done this week." : "fixes done this week.")
                    lead("Each one shuts a door an app had left open.")
                } else {
                    kicker("One thing to try"); head("Three quick wins take about two minutes.")
                    lead("Turning off tracking for TikTok alone would have stopped hundreds of requests from even being made.")
                    Button { store.showStory = false; store.goTab(.today) } label: {
                        Text("Show me").font(.system(size: 17, weight: .semibold)).foregroundColor(.black).frame(maxWidth: .infinity).frame(height: 52).background(Capsule().fill(Color.white))
                    }.padding(.top, 26)
                }
            }
        default:
            VStack(alignment: .leading, spacing: 0) {
                kicker("Your phone"); GradeGlyph(grade: "C", size: 104).padding(.bottom, 18); head("Same as last week.")
                lead("4 of 5 apps are elevated or high risk. Grades only move when apps change what they do.")
                HStack(spacing: 12) {
                    Button { store.showStory = false; DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { store.sheet = .share(nil) } } label: {
                        Text("Share your week").font(.system(size: 17, weight: .semibold)).foregroundColor(.black).frame(maxWidth: .infinity).frame(height: 52).background(Capsule().fill(Color.white))
                    }
                    Button { close() } label: {
                        Text("Done").font(.system(size: 17, weight: .semibold)).foregroundColor(.white).padding(.horizontal, 26).frame(height: 52).background(Capsule().fill(Color.white.opacity(0.18)))
                    }
                }.padding(.top, 26)
            }
        }
    }
}

/// Lets the user choose who answers the lookups we let through (the privacy trade-off, in plain words).
struct ResolverPicker: View {
    @EnvironmentObject var store: Store
    @State private var choice = TracelightShared.resolverChoice

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ListCard {
                ForEach(Array(ResolverChoice.allCases.enumerated()), id: \.element) { i, c in
                    if i > 0 { Hairline() }
                    Button { select(c) } label: {
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: choice == c ? "largecircle.fill.circle" : "circle").foregroundColor(choice == c ? T.ink : T.text3).font(.system(size: 20))
                            VStack(alignment: .leading, spacing: 3) {
                                Text(c.title).font(.system(size: 17)).foregroundColor(T.ink)
                                Text(c.detail).font(.system(size: 13)).foregroundColor(T.text2).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 0)
                        }.rowFrame()
                    }.buttonStyle(.plain)
                }
            }
            Text("Ads and trackers are answered on your phone and never sent anywhere. This only decides who sees the lookups we allow.")
                .font(.system(size: 12.5)).foregroundColor(T.text2).padding(.horizontal, 4)
        }
    }

    private func select(_ c: ResolverChoice) {
        guard c != choice else { return }
        choice = c
        if store.useDemo { TracelightShared.resolverChoice = c; store.toast("Saved") }
        else { Task { await store.tunnel.changeResolver(c); store.toast("Saved. Protection restarted.") } }
    }
}
