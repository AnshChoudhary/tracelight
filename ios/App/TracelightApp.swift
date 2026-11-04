import SwiftUI

@main
struct TracelightApp: App {
    @StateObject private var tunnel = TunnelController()
    @StateObject private var engine = Engine()

    var body: some Scene {
        WindowGroup {
            TodayView()
                .environmentObject(tunnel)
                .environmentObject(engine)
                .task { await tunnel.load() }
        }
    }
}
