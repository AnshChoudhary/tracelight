import SwiftUI
import TracelightCore

struct SecurityView: View {
    @EnvironmentObject var store: Store

    // Sample values (the prototype's). iOS lets an app read very little about the user's settings, so on a real phone these are not shown.
    private let checks: [(String, String, Bool)] = [
        ("Screen lock", "Passcode is set", true), ("Face ID", "On for unlock and payments", true), ("Find My", "Turned on", true),
        ("iOS update", "An update is waiting to install", false), ("App tracking", "2 apps can still ask to track you", false),
        ("Stolen Device Protection", "Turned on", true), ("Auto-Lock", "After 30 seconds", true),
    ]

    var body: some View {
        NavigationStack(path: $store.securityPath) {
            Page(title: "Security", subtitle: "Your phone’s settings and your data, in one place.") {
                if store.useDemo { checksSection } else { liveNote }
                tools
                Text(store.useDemo ? "Sample values for the prototype." : "Scam checks run on this iPhone. Nothing is uploaded.")
                    .font(.system(size: 12.5)).foregroundColor(T.text2).frame(maxWidth: .infinity).padding(.top, 22)
            }
            .toolbar { ToolbarItem(placement: .navigationBarTrailing) { CircleIcon(system: "slider.horizontal.3", label: "Settings") { store.sheet = .settings } } }
            .navigationDestination(for: Screen.self) { ScreenRouter(screen: $0) }
        }
    }

    private var liveNote: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Phone checks").font(.system(size: 17, weight: .semibold))
            Text("iOS lets an app read very little about your settings, so we won’t show checks we can’t make. We’ll link you to the right Settings pages instead.")
                .font(.system(size: 15)).foregroundColor(T.text2)
        }.card()
    }

    @ViewBuilder private var checksSection: some View {
        let ok = checks.filter { $0.2 }, warn = checks.filter { !$0.2 }
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                (Text("\(ok.count)").font(.system(size: 44, weight: .bold).monospacedDigit()) + Text("/\(checks.count)").font(.system(size: 20)).foregroundColor(T.text2))
                VStack(alignment: .leading, spacing: 2) {
                    Text("checks look good").font(.system(size: 20, weight: .bold)).tracking(-0.4)
                    Text("Read from iPhone settings. Nothing is uploaded.").font(.system(size: 14)).foregroundColor(T.text2)
                }
            }
            HStack(spacing: 4) {
                ForEach(Array(checks.enumerated()), id: \.offset) { _, c in
                    RoundedRectangle(cornerRadius: 3).fill(c.2 ? T.ink : T.bad.opacity(0.7)).frame(height: 6)
                }
            }
        }.card()
        SectionLabel(title: "Needs attention", trailing: "\(warn.count)")
        ListCard {
            ForEach(Array(warn.enumerated()), id: \.offset) { i, c in
                if i > 0 { Hairline() }
                checkRow(c, fix: true)
            }
        }
    }

    private func checkRow(_ c: (String, String, Bool), fix: Bool) -> some View {
        HStack(spacing: 14) {
            Image(systemName: c.2 ? "checkmark" : "exclamationmark").font(.system(size: 13, weight: .bold))
                .foregroundColor(c.2 ? T.okInk : T.badInk).frame(width: 30, height: 30)
                .background(Circle().fill(c.2 ? T.ok.opacity(0.16) : T.badSoft))
            VStack(alignment: .leading, spacing: 2) {
                Text(c.0).font(.system(size: 17)); Text(c.1).font(.system(size: 13)).foregroundColor(T.text2)
            }
            Spacer()
            if fix {
                Button { store.toast("Opens Settings") } label: {
                    Text("Fix").font(.system(size: 15, weight: .semibold)).foregroundColor(T.ink).padding(.horizontal, 14).frame(height: 34).background(Capsule().fill(T.soft2))
                }.buttonStyle(.plain)
            }
        }.rowFrame()
    }

    private var tools: some View {
        let tiles: [(String, String, String, String, Bool, () -> Void)] = [
            ("message", "Scam checker", "Paste a text or link you didn’t expect", "scam", false, { store.sheet = .scam }),
            ("trash", "Delete my data", "Ready-made GDPR, CCPA and PDPL requests", "deletion", false, { store.sheet = .deletion(store.cards.first?.id ?? "careem") }),
            ("key", "Connected accounts", "Remove old Google, Apple and Meta sign-ins", "accounts", false, { store.sheet = .accounts }),
            ("bell", "Breach alerts", "Hear when an app you use is breached", "breach", true, { store.sheet = .breach }),
        ]
        return VStack(alignment: .leading, spacing: 0) {
            SectionLabel(title: "Tools")
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                ForEach(Array(tiles.enumerated()), id: \.offset) { _, t in
                    Button(action: t.5) {
                        VStack(alignment: .leading, spacing: 20) {
                            Image(systemName: t.0).font(.system(size: 16, weight: .medium)).foregroundColor(T.ink)
                                .frame(width: 34, height: 34).background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(T.soft2))
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text(t.1).font(.system(size: 15.5, weight: .semibold)).foregroundColor(T.ink).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                                    if t.4 { Text("Paid").font(.system(size: 10, weight: .bold)).padding(.horizontal, 6).padding(.vertical, 2).background(Capsule().fill(T.soft2)).foregroundColor(T.text2) }
                                }
                                Text(t.2).font(.system(size: 13)).foregroundColor(T.text2).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .padding(16).frame(maxWidth: .infinity, alignment: .topLeading).frame(height: 150, alignment: .topLeading)
                        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(T.card))
                    }.buttonStyle(.plain)
                }
            }
            if store.useDemo {
                let ok = checks.filter { $0.2 }
                SectionLabel(title: "Looking good", trailing: "\(ok.count)")
                ListCard {
                    ForEach(Array(ok.enumerated()), id: \.offset) { i, c in
                        if i > 0 { Hairline() }
                        checkRow(c, fix: false)
                    }
                }
            }
        }
    }
}

// MARK: - tools

struct ScamSheet: View {
    @EnvironmentObject var store: Store
    @State private var text = ""
    @State private var result: ScamResult?
    private let example = "Emirates Post: your parcel is on hold. Pay AED 3.50 customs fee within 24 hours to release it: http://emiratespost-track.top/pay"

    var body: some View {
        SheetScaffold(title: "Scam checker") {
            Text("Paste a message or link you weren’t expecting. It’s checked on this iPhone; nothing is uploaded.").font(.system(size: 15)).foregroundColor(T.text2).padding(.bottom, 12)
            ZStack(alignment: .topLeading) {
                TextEditor(text: $text).frame(height: 120).scrollContentBackground(.hidden).padding(6)
                    .background(RoundedRectangle(cornerRadius: 14).fill(T.card))
                if text.isEmpty { Text("Paste a message or link").foregroundColor(T.text3).padding(.horizontal, 12).padding(.vertical, 14).allowsHitTesting(false) }
            }
            HStack(spacing: 10) {
                PrimaryButton(title: "Check it") { run() }
                Button { text = example; run() } label: {
                    Text("Try an example").font(.system(size: 17, weight: .semibold)).foregroundColor(T.ink).padding(.horizontal, 18).frame(height: 52).background(Capsule().fill(T.soft2))
                }.buttonStyle(.plain)
            }.padding(.top, 12)
            if let r = result { outcome(r).padding(.top, 14) }
        }
        .onAppear { if store.launch.screen == "scam-result" { text = example; run() } }
    }

    private func run() {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        result = t.isEmpty ? nil : ScamCheck.check(t)
    }

    private func outcome(_ r: ScamResult) -> some View {
        let head: String = ["bad": "Very likely a scam.", "warn": "Be careful with this one.", "ok": "No red flags found."][r.level.rawValue] ?? ""
        let tint: Color = r.level == .bad ? T.bad : (r.level == .warn ? .orange : T.ok)
        return VStack(alignment: .leading, spacing: 8) {
            Text(head).font(.system(size: 17, weight: .bold))
            if r.flags.isEmpty {
                Text("That’s not a guarantee. Never share codes or card details from a message you didn’t expect.").font(.system(size: 14)).foregroundColor(T.text2)
            } else {
                ForEach(r.flags, id: \.self) { f in
                    HStack(alignment: .top, spacing: 8) { Text("•"); Text(f).fixedSize(horizontal: false, vertical: true) }.font(.system(size: 15))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(16)
        .background(RoundedRectangle(cornerRadius: 16).fill(tint.opacity(0.14)))
    }
}

struct DeletionSheet: View {
    @EnvironmentObject var store: Store
    let appId: String
    @State private var law = 0
    private var app: String { return store.app(appId)?.name ?? "the company" }
    private var current: DeletionLaw { return DeletionLaw.allCases[law] }

    var body: some View {
        SheetScaffold(title: "Delete my data") {
            (Text("We’ve written a request to ") + Text(app).bold().foregroundColor(T.ink) + Text(". Pick the law that covers you.")).font(.system(size: 15)).foregroundColor(T.text2).padding(.bottom, 12)
            Picker("", selection: $law) { ForEach(Array(DeletionLaw.allCases.enumerated()), id: \.offset) { i, l in Text(l.shortName).tag(i) } }.pickerStyle(.segmented)
            if !current.note.isEmpty {
                Text(current.note).font(.system(size: 14)).padding(14).frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 14).fill(Color.orange.opacity(0.15))).padding(.top, 12)
            }
            Text(DeletionLetter.text(appName: app, law: current)).font(.system(size: 14, design: .monospaced)).textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading).card(16).padding(.top, 12)
            PrimaryButton(title: "Copy request", icon: "doc.on.doc") {
                UIPasteboard.general.string = DeletionLetter.text(appName: app, law: current)
                store.toast("Request copied")
            }.padding(.top, 14)
            Text("With the paid plan, we send it and track the reply for you.").font(.system(size: 12.5)).foregroundColor(T.text2).frame(maxWidth: .infinity).padding(.top, 12)
        }
    }
}

struct AccountsSheet: View {
    @EnvironmentObject var store: Store
    var body: some View {
        SheetScaffold(title: "Connected accounts") {
            Text("Apps you signed into with these can keep reading your data. Remove the ones you no longer use.").font(.system(size: 15)).foregroundColor(T.text2).padding(.bottom, 14)
            ListCard {
                ForEach(Array([("Google", "Sign in with Google"), ("Apple", "Sign in with Apple"), ("Meta", "Facebook and Instagram logins")].enumerated()), id: \.offset) { i, r in
                    if i > 0 { Hairline() }
                    Button { store.toast("Opens the source") } label: {
                        InfoRow(title: r.0, subtitle: r.1) { Image(systemName: "arrow.up.right").font(.system(size: 12, weight: .semibold)).foregroundColor(T.text3) }
                    }.buttonStyle(.plain)
                }
            }
            Text("Each opens the provider’s own settings page.").font(.system(size: 12.5)).foregroundColor(T.text2).frame(maxWidth: .infinity).padding(.top, 18)
        }
    }
}

struct BreachSheet: View {
    @EnvironmentObject var store: Store
    var body: some View {
        SheetScaffold(title: "Breach alerts") {
            Text("We watch public breach notices and match them to the apps you use, not your email address.").font(.system(size: 15)).foregroundColor(T.text2).padding(.bottom, 14)
            ListCard {
                ForEach(Array(store.cards.prefix(2).enumerated()), id: \.element.id) { i, c in
                    if i > 0 { Hairline() }
                    Button { store.openReport(c.id) } label: {
                        HStack(spacing: 14) {
                            Mono(letter: c.letter, color: c.color)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(c.name).font(.system(size: 17)).foregroundColor(T.ink)
                                Text(c.breaches).font(.system(size: 13)).foregroundColor(T.text2).lineLimit(3).multilineTextAlignment(.leading)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundColor(T.text3)
                        }.rowFrame()
                    }.buttonStyle(.plain)
                }
            }
            PrimaryButton(title: "Turn on alerts") { store.toast("The paid plan isn’t built yet") }.padding(.top, 18)
            Text("Part of the paid plan.").font(.system(size: 12.5)).foregroundColor(T.text2).frame(maxWidth: .infinity).padding(.top, 12)
        }
    }
}
