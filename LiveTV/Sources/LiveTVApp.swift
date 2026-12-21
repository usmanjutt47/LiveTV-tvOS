import SwiftUI

@main
struct LiveTVApp: App {
    @StateObject private var store = CatalogStore()
    @StateObject private var user = UserData()
    @StateObject private var router = Router()

    init() {
        // Bigger cache so channel logos aren't re-downloaded all the time.
        URLCache.shared = URLCache(memoryCapacity: 64 << 20, diskCapacity: 256 << 20)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .environmentObject(user)
                .environmentObject(router)
                .preferredColorScheme(.dark)
                .tint(Theme.accent)
        }
    }
}
