import SwiftUI

struct RootView: View {
    @EnvironmentObject var store: CatalogStore
    @EnvironmentObject var router: Router
    @EnvironmentObject var user: UserData

    var body: some View {
        Group {
            switch store.phase {
            case .loading:
                VStack(spacing: 28) {
                    Image(systemName: "dot.radiowaves.left.and.right").font(.system(size: 90)).foregroundStyle(Theme.accent)
                    Text("LIVE TV").font(.system(size: 60, weight: .black)).tracking(4)
                    ProgressView().scaleEffect(1.6)
                    Text("Loading channels from around the world…").font(.title3).foregroundStyle(Theme.secondary)
                    Text("The first launch downloads about 20 MB.").font(.headline).foregroundStyle(Theme.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Theme.background.ignoresSafeArea())
            case .failed(let msg):
                VStack(spacing: 28) {
                    Image(systemName: "wifi.exclamationmark").font(.system(size: 90)).foregroundStyle(.orange)
                    Text("Can't load channels").font(.largeTitle.bold())
                    Text(msg).font(.title3).foregroundStyle(Theme.secondary).multilineTextAlignment(.center).frame(maxWidth: 900)
                    Button("Try Again") { Task { await store.refresh() } }.buttonStyle(PillButtonStyle(prominent: true))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Theme.background.ignoresSafeArea())
            case .ready:
                TabView {
                    HomeScreen().tabItem { Label("Home", systemImage: "house") }
                    BrowseScreen().tabItem { Label("Browse", systemImage: "square.grid.2x2") }
                    SearchScreen().tabItem { Label("Search", systemImage: "magnifyingglass") }
                    FavoritesScreen().tabItem { Label("Favorites", systemImage: "heart") }
                    SettingsScreen().tabItem { Label("Settings", systemImage: "gearshape") }
                }
            }
        }
        .task { await store.start() }
        .fullScreenCover(item: $router.request) { req in
            PlayerScreen(channel: req.channel, playlist: req.playlist)
        }
    }
}
