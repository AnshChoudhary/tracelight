import SwiftUI

struct RootView: View {
    @EnvironmentObject var store: Store

    private var scheme: ColorScheme? {
        switch store.launch.theme { case "dark": return .dark; case "light": return .light; default: return nil }
    }

    var body: some View {
        TabView(selection: $store.tab) {
            TodayView().tabItem { Label("Today", systemImage: "shield") }.tag(Tab.today)
            AppsView().tabItem { Label("Apps", systemImage: "square.grid.2x2") }.tag(Tab.apps)
            InsightsView().tabItem { Label("Insights", systemImage: "chart.xyaxis.line") }.tag(Tab.insights)
            SecurityView().tabItem { Label("Security", systemImage: "lock") }.tag(Tab.security)
        }
        .tint(T.ink)
        .sheet(item: $store.sheet) { SheetRouter(sheet: $0) }
        .fullScreenCover(isPresented: $store.showStory) { DigestView() }
        .fullScreenCover(isPresented: $store.showOnboarding) { OnboardingView() }
        .modifier(ToastHost())
        .preferredColorScheme(scheme)
    }
}

struct SheetRouter: View {
    let sheet: Sheet
    var body: some View {
        Group {
            switch sheet {
            case .settings: SettingsSheet()
            case .method: MethodSheet()
            case .add: AddAppSheet()
            case .scam: ScamSheet()
            case .accounts: AccountsSheet()
            case .breach: BreachSheet()
            case .policy: PolicySheet()
            case .notifs: NotifsSheet()
            case .domain(let d, let app, let via): DomainSheet(domain: d, app: app, via: via)
            case .dest(let id): DestSheet(id: id)
            case .deletion(let id): DeletionSheet(appId: id)
            case .share(let id): ShareSheet(appId: id)
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }
}
