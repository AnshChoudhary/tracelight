import SwiftUI

struct OnboardingView: View {
    @EnvironmentObject var store: Store
    @State private var step = 0
    @State private var revealed = 0
    @State private var showConfirm = false
    @State private var scanTask: Task<Void, Never>?

    private var scanApps: [AppItem] { return store.useDemo ? store.apps.filter { $0.card != nil } : store.apps }
    private var scanning: Bool { return step == 3 && revealed < scanApps.count && store.useDemo }

    var body: some View {
        ZStack {
            T.bg.ignoresSafeArea()
            VStack(alignment: .leading, spacing: 0) {
                Group {
                    switch step {
                    case 0: s0
                    case 1: s1
                    case 2: s2
                    default: s3
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .move(edge: .leading).combined(with: .opacity)))
                .id(step)
                footer
            }
            .padding(.horizontal, 28)
        }
        .animation(.spring(response: 0.5, dampingFraction: 0.9), value: step)
        .alert("Turn on protection?", isPresented: $showConfirm) {
            Button("Don’t Allow", role: .cancel) {}
            Button("Allow") { store.setProtection(true); go(3) }
        } message: {
            Text("Tracelight adds a VPN configuration that runs only on this iPhone. It filters lookups here and never sends your traffic to us. iOS asks you to allow it.")
        }
    }

    // MARK: slides
    private func eyebrow(_ t: String) -> some View { Text(t.uppercased()).font(.system(size: 13, weight: .semibold)).tracking(0.8).foregroundColor(T.text2) }
    private func title(_ t: String) -> some View { Text(t).font(.system(size: 36, weight: .bold)).tracking(-1).fixedSize(horizontal: false, vertical: true).padding(.top, 8) }
    private func lead(_ t: String) -> some View { Text(t).font(.system(size: 17)).foregroundColor(T.text2).fixedSize(horizontal: false, vertical: true).padding(.top, 14) }

    private var s0: some View {
        VStack(alignment: .leading, spacing: 0) {
            TraceMap(destinations: store.demo?.destinations ?? [], on: true, height: 250, animated: !store.launch.still).padding(.top, 60).padding(.bottom, 24)
            eyebrow("Tracelight")
            (Text("See where your apps ") + Text("send").italic() + Text(" your data.")).font(.system(size: 36, weight: .bold)).tracking(-1).padding(.top, 8)
            lead("We block trackers, then tell you in plain words which app sent them and what to do about it.")
        }
    }

    private var s1: some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer().frame(height: 70)
            eyebrow("Private by design")
            title("Everything stays on this iPhone.")
            VStack(alignment: .leading, spacing: 22) {
                point("iphone", "Filtering runs on your iPhone", "No cloud server in the middle, and no VPN we sell you.")
                point("eye", "Matching runs on your iPhone", "What you browse never reaches us.")
                point("person", "No account", "Install it and go.")
            }.padding(.top, 30)
        }
    }

    private func point(_ icon: String, _ t: String, _ s: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon).font(.system(size: 18)).frame(width: 40, height: 40).background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(T.soft2))
            VStack(alignment: .leading, spacing: 3) {
                Text(t).font(.system(size: 17, weight: .semibold)); Text(s).font(.system(size: 15)).foregroundColor(T.text2).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var s2: some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer().frame(height: 70)
            eyebrow("One switch")
            title("Turn on the filter.")
            lead("Tracelight adds a VPN configuration to your iPhone. It runs only on this phone: lookups are filtered here and your traffic never goes to us. It blocks trackers and recognises your apps from the lookups they make.")
            VStack(alignment: .leading, spacing: 4) {
                Text("Apps you actually use.").font(.system(size: 17, weight: .semibold))
                Text("iPhone keeps the installed-app list private, so this is the honest promise.").font(.system(size: 15)).foregroundColor(T.text2)
            }.card(16).padding(.top, 22)
            Spacer()
            TraceMap(destinations: store.demo?.destinations ?? [], on: true, height: 190, animated: !store.launch.still).padding(.bottom, 8)
        }
    }

    private var s3: some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer().frame(height: 70)
            eyebrow("Almost there")
            title(scanning || !store.useDemo && scanApps.isEmpty ? "Listening for your apps…" : (scanApps.isEmpty ? "Listening for your apps…" : "Found \(scanApps.count) apps."))
            lead(scanning ? "Each app gives itself away the first time it goes online." :
                    (scanApps.isEmpty ? "Apps appear as you use them. Offline apps can be added by hand." : "More will appear as you use them. Offline apps can be added by hand."))
            VStack(spacing: 0) {
                ForEach(Array(scanApps.prefix(store.useDemo ? revealed : scanApps.count).enumerated()), id: \.element.id) { i, a in
                    HStack(spacing: 14) {
                        Mono(letter: a.letter, color: a.color)
                        VStack(alignment: .leading, spacing: 2) { Text(a.name).font(.system(size: 17)); Text("Recognised from its lookups").font(.system(size: 13)).foregroundColor(T.text2) }
                        Spacer()
                        Image(systemName: "checkmark").foregroundColor(T.okInk)
                    }.rowFrame().transition(.move(edge: .bottom).combined(with: .opacity))
                    if i < scanApps.count - 1 { Hairline() }
                }
            }.background(RoundedRectangle(cornerRadius: T.cardRadius, style: .continuous).fill(T.card)).padding(.top, 18)
            Spacer(minLength: 0)
        }
        .onAppear { startScan() }
        .onDisappear { scanTask?.cancel() }
    }

    // MARK: footer
    private var footer: some View {
        VStack(spacing: 10) {
            HStack(spacing: 7) {
                ForEach(0..<4, id: \.self) { i in Capsule().fill(i == step ? T.ink : T.soft3).frame(width: i == step ? 22 : 7, height: 7) }
            }.padding(.bottom, 6)
            PrimaryButton(title: ["Get started", "Continue", "Turn on protection", "Show my apps"][step]) { primary() }
                .disabled(scanning).opacity(scanning ? 0.4 : 1)
            Button { if step == 2 { go(3) } else { finish() } } label: {
                Text(step == 2 ? "Not now" : "Skip").font(.system(size: 17, weight: .semibold)).foregroundColor(T.text2).frame(height: 44)
            }.opacity(step == 3 ? 0 : 1).disabled(step == 3)
        }.padding(.bottom, 20)
    }

    private func go(_ i: Int) { step = max(0, min(3, i)) }

    private func primary() {
        switch step {
        case 2: if store.useDemo { showConfirm = true } else { store.setProtection(true); go(3) }
        case 3: finish()
        default: go(step + 1)
        }
    }

    private func finish() { store.finishOnboarding() }

    private func startScan() {
        scanTask?.cancel()
        revealed = 0
        guard store.useDemo else { return }
        let n = scanApps.count
        if store.launch.still { revealed = n; return }
        scanTask = Task {
            for i in 1...max(n, 1) {
                try? await Task.sleep(nanoseconds: 480_000_000)
                if Task.isCancelled { return }
                withAnimation { revealed = min(i, n) }
            }
        }
    }
}
