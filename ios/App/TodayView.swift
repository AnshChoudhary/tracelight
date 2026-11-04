import SwiftUI
import NetworkExtension

struct TodayView: View {
    @EnvironmentObject var tunnel: TunnelController
    @EnvironmentObject var engine: Engine
    private let timer = Timer.publish(every: 5, on: .main, in: .common).autoconnect()

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("\(engine.blockedToday)").font(.system(size: 48, weight: .bold))
                        Text("trackers stopped today").foregroundStyle(.secondary)
                    }.padding(.vertical, 4)
                    Toggle(isOn: Binding(get: { tunnel.isOn }, set: { on in Task { await tunnel.setEnabled(on) } })) {
                        VStack(alignment: .leading) {
                            Text("Protection")
                            Text(tunnel.isOn ? "On. Lookups are filtered on this phone." : "Off.").font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                    if let e = tunnel.errorMessage ?? engine.loadError { Text(e).font(.footnote).foregroundStyle(.red) }
                }
                Section(header: Text("Apps we think you use"), footer: Text("Based on the lookups your phone made today. Apps that only work offline won't appear. This is risk, never a promise an app is safe.")) {
                    if engine.rows.isEmpty {
                        Text("Nothing yet. Turn protection on and use your phone.").foregroundStyle(.secondary)
                    }
                    ForEach(engine.rows) { row in
                        NavigationLink(destination: AppDetailView(row: row)) {
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(row.name)
                                    Text("confidence \(Int(row.confidence * 100))%").font(.footnote).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(row.grade.map { "\($0) · \(row.score ?? 0)" } ?? "Review not ready")
                                    .font(.footnote.weight(.semibold))
                                    .padding(.horizontal, 10).padding(.vertical, 5)
                                    .background(Color.secondary.opacity(0.15), in: RoundedRectangle(cornerRadius: 8))
                            }
                        }
                    }
                }
                Section(footer: Text("Lookups are kept on this phone for 24 hours so the list above can work, and are never uploaded.")) {
                    Button("Clear lookup history", role: .destructive) { engine.clearLog() }
                }
            }
            .navigationTitle("Today")
            .onAppear { engine.refresh() }
            .onReceive(timer) { _ in engine.refresh() }
        }
    }
}

struct AppDetailView: View {
    let row: AppRow
    var body: some View {
        List {
            if let v = row.verdict { Section("Verdict") { Text(v) } }
            else { Section { Text("We detected this app but have not reviewed it yet, so there is no grade. We do not guess.") } }
            Section("Why we think it is on your phone") {
                ForEach(row.evidence, id: \.self) { Text($0).font(.system(.footnote, design: .monospaced)) }
            }
        }
        .navigationTitle(row.name)
    }
}
