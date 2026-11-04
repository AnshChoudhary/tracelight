import SwiftUI

struct ReportView: View {
    @EnvironmentObject var store: Store
    let appId: String

    var body: some View {
        if let app = store.app(appId) {
            if let c = app.card { card(c) } else { pending(app) }
        } else {
            Text("App not found").foregroundColor(T.text2)
        }
    }

    private func pending(_ a: AppItem) -> some View {
        Page(title: a.name, largeTitle: false) {
            HStack(spacing: 14) { Mono(letter: a.letter, color: a.color, size: 56); Text(a.name).font(.system(size: 20, weight: .semibold)) }
            Text("We detected this app but have not reviewed it yet, so there is no grade. We do not guess.")
                .font(.system(size: 16)).foregroundColor(T.text2).padding(.top, 18)
        }
    }

    private func card(_ c: ReviewCard) -> some View {
        return Page(title: c.name, largeTitle: false) {
            header(c)
            scoreSection(c)
            knowsSection(c)
            evidenceSection(c)
            trackers(c)
            Checklist(title: "Fix it", items: c.fixes.enumerated().map { ("\(c.id):\($0.offset)", $0.element.t, $0.element.ios) })
            sourcesSection(c)
        }
        .toolbar { ToolbarItem(placement: .navigationBarTrailing) { CircleIcon(system: "square.and.arrow.up", label: "Share report") { store.sheet = .share(c.id) } } }
        .safeAreaInset(edge: .bottom) {
            PrimaryButton(title: "Ask \(c.name) to delete my data", icon: "trash") { store.sheet = .deletion(c.id) }
                .padding(.horizontal, 16).padding(.vertical, 10).background(.ultraThinMaterial)
        }
    }

    @ViewBuilder private func header(_ c: ReviewCard) -> some View {
        let g = c.grade
        HStack(spacing: 14) {
            Mono(letter: c.letter, color: c.color, size: 56)
            VStack(alignment: .leading, spacing: 2) {
                Text(c.name).font(.system(size: 20, weight: .semibold))
                Text(c.pkg).font(.system(size: 12, design: .monospaced)).foregroundColor(T.text2)
            }
        }
        HStack(spacing: 20) {
            GradeGlyph(grade: g, size: 104)
            VStack(alignment: .leading, spacing: 4) {
                Text(riskText[g] ?? "").font(.system(size: 17, weight: .semibold)).foregroundColor(g == "D" || g == "F" ? T.badInk : T.ink)
                (Text("\(c.score)").font(.system(size: 40, weight: .bold).monospacedDigit()) + Text(" / 100").font(.system(size: 17)).foregroundColor(T.text2))
            }
        }
        .padding(.top, 22)
        Text(stripRisk(c.verdict)).font(.system(size: 19, weight: .semibold)).tracking(-0.3).fixedSize(horizontal: false, vertical: true).padding(.top, 18)
    }

    @ViewBuilder private func scoreSection(_ c: ReviewCard) -> some View {
        SectionLabel(title: "How the score adds up")
        VStack(alignment: .leading, spacing: 10) {
            scoreBar(c)
            ForEach(c.deductions, id: \.self) { d in
                HStack { Text(d.label).font(.system(size: 15)); Spacer(); Text("−\(d.points)").font(.system(size: 15, weight: .bold).monospacedDigit()) }
                Divider()
            }
            LinkButton(title: "How grades work") { store.sheet = .method }.padding(.bottom, 4)
        }.card(16)
    }

    @ViewBuilder private func knowsSection(_ c: ReviewCard) -> some View {
        SectionLabel(title: "What it knows about you")
        FlowLayout(spacing: 8) {
            ForEach(c.knows, id: \.self) { k in
                Text(k).font(.system(size: 14.5, weight: .medium)).padding(.horizontal, 13).padding(.vertical, 7)
                    .background(Capsule().fill(T.card))
            }
        }
        SectionLabel(title: "What we found")
        VStack(alignment: .leading, spacing: 14) {
            ForEach(Array(c.findings.enumerated()), id: \.offset) { i, f in
                HStack(alignment: .top, spacing: 12) {
                    Text("\(i + 1)").font(.system(size: 13, weight: .bold)).frame(width: 24, height: 24).background(Circle().fill(T.soft2))
                    Text(f).font(.system(size: 16)).fixedSize(horizontal: false, vertical: true)
                }
            }
        }.card()
    }

    @ViewBuilder private func evidenceSection(_ c: ReviewCard) -> some View {
        SectionLabel(title: "The evidence")
        VStack(alignment: .leading, spacing: 14) {
            kv("Trackers", c.trackers ?? "Not checked yet", muted: c.trackers == nil)
            Divider()
            kv("Breaches and fines", c.breaches)
            Divider()
            kv("What it says vs what it does", c.says)
        }.card()
    }

    @ViewBuilder private func sourcesSection(_ c: ReviewCard) -> some View {
        SectionLabel(title: "Sources")
        ListCard {
            ForEach(Array(c.sources.enumerated()), id: \.offset) { i, s in
                if i > 0 { Hairline() }
                Button { store.toast("Opens the source") } label: {
                    HStack { Image(systemName: "link").foregroundColor(T.text2); Text(s).font(.system(size: 15)).foregroundColor(T.ink); Spacer()
                        Image(systemName: "arrow.up.right").font(.system(size: 12, weight: .semibold)).foregroundColor(T.text3) }
                        .rowFrame()
                }.buttonStyle(.plain)
            }
        }
        Text("Static analysis finds tracker code; it doesn’t prove a tracker is active. We rate risk. We never call an app safe.")
            .font(.system(size: 12.5)).foregroundColor(T.text2).multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.top, 20)
    }

    private func scoreBar(_ c: ReviewCard) -> some View {
        let keep: Color = { switch c.grade { case "A": return T.soft2; case "B": return T.soft3; case "C": return T.text3; case "D": return T.bad.opacity(0.55); default: return T.bad } }()
        return HStack(spacing: 2) {
            GeometryReader { geo in
                let total = CGFloat(c.score + c.deductions.reduce(0) { $0 + $1.points })
                HStack(spacing: 2) {
                    Text("\(c.score)").font(.system(size: 13, weight: .bold).monospacedDigit()).frame(width: max(30, geo.size.width * CGFloat(c.score) / total), height: 30)
                        .background(RoundedRectangle(cornerRadius: 8).fill(keep))
                    ForEach(c.deductions, id: \.self) { d in
                        Text("−\(d.points)").font(.system(size: 12, weight: .semibold).monospacedDigit()).frame(width: max(24, geo.size.width * CGFloat(d.points) / total), height: 30)
                            .background(RoundedRectangle(cornerRadius: 8).fill(T.soft1))
                    }
                }
            }
            .frame(height: 30)
        }
    }

    private func kv(_ k: String, _ v: String, muted: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(k).font(.system(size: 13, weight: .semibold)).foregroundColor(T.text2)
            Text(v).font(.system(size: 16)).foregroundColor(muted ? T.text2 : T.ink).fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder private func trackers(_ c: ReviewCard) -> some View {
        let list = store.trackers(for: c.id)
        if !list.isEmpty {
            SectionLabel(title: "Trackers it contacted today", trailing: "\(list.reduce(0) { $0 + $1.lookups }) lookups")
            ListCard {
                ForEach(Array(list.enumerated()), id: \.element.domain) { i, t in
                    if i > 0 { Hairline() }
                    HStack(spacing: 12) {
                        Button { store.sheet = .domain(t.domain, c.name, nil) } label: {
                            HStack(spacing: 12) {
                                Text(String(t.owner.prefix(1))).font(.system(size: 14, weight: .semibold)).frame(width: 34, height: 34)
                                    .background(RoundedRectangle(cornerRadius: 9).fill(T.soft2))
                                VStack(alignment: .leading, spacing: 2) {
                                    DomainText(domain: t.domain, size: 15)
                                    Text("\(t.owner) · \(t.lookups) lookups").font(.system(size: 13)).foregroundColor(T.text2)
                                }
                                Spacer(minLength: 4)
                            }
                        }.buttonStyle(.plain)
                        TLSwitch(isOn: Binding(get: { store.appAllow["\(c.id)|\(t.domain)"] != true },
                                               set: { on in store.appAllow["\(c.id)|\(t.domain)"] = !on
                                                   store.toast(on ? "Blocked for \(c.name)" : "Allowed for \(c.name) only") }))
                    }.rowFrame()
                }
            }
            Text("On means blocked. Switch one off to let it through for \(c.name) only.").font(.system(size: 12.5)).foregroundColor(T.text2).padding(.top, 8).padding(.horizontal, 4)
        }
    }
}
