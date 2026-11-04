import SwiftUI

@main
struct TracelightApp: App {
    @StateObject private var store = Store()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .task {
                    await store.tunnel.load()
                    store.start()
                }
        }
    }
}
