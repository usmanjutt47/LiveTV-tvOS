import SwiftUI

// MARK: - Home

struct HomeScreen: View {
    @EnvironmentObject var store: CatalogStore
    @EnvironmentObject var user: UserData
    @EnvironmentObject var router: Router

    static let featuredIDs = ["BBCNews.uk", "AlJazeera.qa", "DW.de", "France24.fr", "SkyNewsInternational.uk",
                              "Euronews.fr", "NASATV.us", "Bloomberg.us", "CNA.sg", "CGTN.cn", "RedBullTV.at",
                              "TRTWorld.tr", "NHKWorldJapan.jp", "WION.in", "AlArabiya.ae", "ABCNewsLive.us"]
    static let rowCategories = ["news", "sports", "movies", "kids", "music", "documentary", "entertainment",
                                "series", "comedy", "education", "science", "cooking", "travel", "lifestyle",
                                "weather", "business", "family", "animation"]

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 20) {
                    header
                    if let last = store.byID[user.lastChannelID ?? ""] { resumeBanner(last) }
                    let recents = store.channels(ids: user.recents).filter(user.isVisible)
                    if !recents.isEmpty { ChannelRow(title: "Continue Watching", channels: recents, seeAll: false) }
                    let favs = store.channels(ids: user.favorites)
                    if !favs.isEmpty { ChannelRow(title: "My Favorites", channels: favs) }
                    let featured = store.channels(ids: Self.featuredIDs)
                    if !featured.isEmpty { ChannelRow(title: "Featured Channels", channels: featured) }
                    ForEach(Self.rowCategories.filter { !user.hiddenCategories.contains($0) }, id: \.self) { id in
                        if let chs = store.byCategory[id], chs.count >= 3,
                           let name = store.categories.first(where: { $0.id == id })?.name {
                            ChannelRow(title: name, channels: chs.filter(user.isVisible))
                        }
                    }
                    ForEach(popularCountries, id: \.code) { c in
                        ChannelRow(title: "\(c.flag) \(c.name)", channels: (store.byCountry[c.code] ?? []).filter(user.isVisible))
                    }
                    Text("Live TV doesn't host or own any streams. Availability isn't guaranteed.")
                        .font(.system(size: 22)).foregroundStyle(Theme.secondary)
                        .padding(.horizontal, Theme.margin).padding(.vertical, 30)
                }
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationDestination(for: ChannelListRoute.self) { ChannelListScreen(title: $0.title, channels: $0.channels) }
        }
    }

    private var popularCountries: [Country] {
        let ranked = store.countries.sorted { (store.byCountry[$0.code]?.count ?? 0) > (store.byCountry[$1.code]?.count ?? 0) }
        return Array(ranked.prefix(8))
    }

    private var header: some View {
        HStack(spacing: 14) {
            Image(systemName: "dot.radiowaves.left.and.right").foregroundStyle(Theme.accent)
            Text("LIVE TV").font(.system(size: 44, weight: .black)).tracking(2)
            Spacer()
            if let n = store.offlineNotice {
                Label(n, systemImage: "wifi.slash").font(.system(size: 22)).foregroundStyle(.orange)
            }
            Text("\(store.allChannels.count) live channels").font(.title3).foregroundStyle(Theme.secondary)
        }
        .font(.system(size: 44))
        .padding(.horizontal, Theme.margin).padding(.top, 10)
    }

    private func resumeBanner(_ ch: Channel) -> some View {
        Button { router.play(ch, in: store.channels(ids: user.recents)) } label: {
            HStack(spacing: 24) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14).fill(Color(white: 0.2))
                    LogoView(url: ch.logo, name: ch.name).padding(14)
                }.frame(width: 160, height: 90)
                VStack(alignment: .leading, spacing: 6) {
                    Text("Resume last channel").font(.system(size: 22)).foregroundStyle(Theme.secondary)
                    Text(ch.name).font(.system(size: 36, weight: .bold))
                }
                Spacer()
                Image(systemName: "play.circle.fill").font(.system(size: 64)).foregroundStyle(Theme.accent)
            }
            .padding(24)
            .background(RoundedRectangle(cornerRadius: 22).fill(Theme.surface))
            .padding(.horizontal, Theme.margin)
        }
        .buttonStyle(FocusLiftStyle(scale: 1.03))
    }
}

// MARK: - Browse

struct BrowseScreen: View {
    enum Mode: String, CaseIterable { case categories = "Categories", countries = "Countries", languages = "Languages" }
    @EnvironmentObject var store: CatalogStore
    @EnvironmentObject var user: UserData
    @State private var mode: Mode = .categories
    private let cols = [GridItem(.adaptive(minimum: 330, maximum: 380), spacing: 36)]

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Picker("Browse by", selection: $mode) {
                    ForEach(Mode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented).frame(maxWidth: 900).padding(.top, 10)
                ScrollView {
                    LazyVGrid(columns: cols, spacing: 36) {
                        switch mode {
                        case .categories:
                            ForEach(store.categories.filter { !user.hiddenCategories.contains($0.id) }) { c in
                                tile(c.name, icon: "square.grid.2.2", chs: store.byCategory[c.id] ?? [])
                            }
                        case .countries:
                            ForEach(store.countries) { c in
                                tile(c.name, icon: c.flag, chs: store.byCountry[c.code] ?? [])
                            }
                        case .languages:
                            ForEach(store.languages) { l in
                                tile(l.name, icon: "character.bubble", chs: store.byLanguage[l.code] ?? [])
                            }
                        }
                    }
                    .padding(.horizontal, Theme.margin).padding(.vertical, 40)
                }
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationDestination(for: ChannelListRoute.self) { ChannelListScreen(title: $0.title, channels: $0.channels) }
        }
    }

    private func tile(_ title: String, icon: String, chs: [Channel]) -> some View {
        NavigationLink(value: ChannelListRoute(title: title, channels: chs)) {
            VStack(spacing: 10) {
                if icon.count <= 4 && !icon.contains(".") { Text(icon).font(.system(size: 54)) }
                else { Image(systemName: icon).font(.system(size: 46)).foregroundStyle(Theme.accent) }
                Text(title).font(.system(size: 28, weight: .semibold)).lineLimit(1)
                Text("\(chs.count) channels").font(.system(size: 20)).foregroundStyle(Theme.secondary)
            }
            .frame(maxWidth: .infinity).frame(height: 170)
            .background(RoundedRectangle(cornerRadius: 18).fill(Theme.surface))
        }
        .buttonStyle(FocusLiftStyle(scale: 1.07))
    }
}

// MARK: - Search

struct SearchScreen: View {
    @EnvironmentObject var store: CatalogStore
    @EnvironmentObject var user: UserData
    @State private var query = ""
    var body: some View {
        NavigationStack {
            let results = store.search(query).filter(user.isVisible)
            Group {
                if query.trimmingCharacters(in: .whitespaces).isEmpty {
                    EmptyStateView(symbol: "magnifyingglass", title: "Search live channels",
                                   message: "Type a channel name, a country or a category — e.g. BBC, Pakistan, sports.")
                } else if results.isEmpty {
                    EmptyStateView(symbol: "tv.slash", title: "No results for “\(query)”",
                                   message: "Try a shorter name or a different spelling.")
                } else {
                    ChannelGrid(channels: Array(results.prefix(300)))
                }
            }
            .background(Theme.background.ignoresSafeArea())
            .searchable(text: $query, prompt: "Channels, countries, categories")
        }
    }
}

// MARK: - Favorites

struct FavoritesScreen: View {
    @EnvironmentObject var store: CatalogStore
    @EnvironmentObject var user: UserData
    var body: some View {
        NavigationStack {
            let favs = store.channels(ids: user.favorites)
            VStack(alignment: .leading) {
                Text("Favorites").font(.system(size: 52, weight: .bold)).padding(.horizontal, Theme.margin).padding(.top, 20)
                if favs.isEmpty {
                    EmptyStateView(symbol: "heart", title: "No favorites yet",
                                   message: "Press and hold a channel, or use the heart button in the player, to add it here.")
                } else {
                    ChannelGrid(channels: favs)
                }
            }
            .background(Theme.background.ignoresSafeArea())
        }
    }
}

// MARK: - Settings

struct SettingsScreen: View {
    @EnvironmentObject var store: CatalogStore
    @EnvironmentObject var user: UserData
    enum Confirm: String, Identifiable { case favs, recents, all; var id: String { rawValue } }
    @State private var confirm: Confirm?

    var body: some View {
        NavigationStack {
            Form {
                Section("Channel Data") {
                    HStack { Text("Channels"); Spacer(); Text("\(store.allChannels.count)").foregroundStyle(Theme.secondary) }
                    HStack {
                        Text("Last updated"); Spacer()
                        Text(store.catalog.map { $0.updatedAt.formatted(date: .abbreviated, time: .shortened) } ?? "—")
                            .foregroundStyle(Theme.secondary)
                    }
                    Button { Task { await store.refresh() } } label: {
                        HStack { Text(store.isRefreshing ? "Refreshing…" : "Refresh Channel List")
                            if store.isRefreshing { Spacer(); ProgressView() } }
                    }.disabled(store.isRefreshing)
                    if let n = store.offlineNotice { Text(n).foregroundStyle(.orange) }
                }
                Section("Categories") {
                    NavigationLink("Hide Categories (\(user.hiddenCategories.count) hidden)") { HiddenCategoriesScreen() }
                }
                Section("Your Data") {
                    Button("Clear Favorites (\(user.favorites.count))") { confirm = .favs }
                    Button("Clear Recently Watched (\(user.recents.count))") { confirm = .recents }
                    Button("Reset Everything & Re-download", role: .destructive) { confirm = .all }
                }
                Section("About") {
                    Text("Live TV is a free player for publicly available live streams. It does not host, own or control any streams or channels. Availability is not guaranteed: some streams are geo-blocked in your region or go offline without notice. Channels marked GEO are likely region-locked.")
                    Text("Channel and stream lists come from the open-source iptv-org project (github.com/iptv-org/iptv, iptv-org.github.io/api). Channel names and logos belong to their respective owners. No account or API key is needed.")
                    HStack { Text("Version"); Spacer(); Text(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0").foregroundStyle(Theme.secondary) }
                }
            }
            .navigationTitle("Settings")
            .background(Theme.background.ignoresSafeArea())
            .confirmationDialog("Are you sure?", isPresented: Binding(get: { confirm != nil }, set: { if !$0 { confirm = nil } }), titleVisibility: .visible) {
                Button("Yes, clear", role: .destructive) {
                    switch confirm {
                    case .favs: user.clearFavorites()
                    case .recents: user.clearRecents()
                    case .all: user.clearAll(); Task { await store.resetAndReload() }
                    case .none: break
                    }
                    confirm = nil
                }
                Button("Cancel", role: .cancel) { confirm = nil }
            }
        }
    }
}

struct HiddenCategoriesScreen: View {
    @EnvironmentObject var store: CatalogStore
    @EnvironmentObject var user: UserData
    var body: some View {
        Form {
            Section("Turn off categories you don't want to see") {
                ForEach(store.categories) { c in
                    Toggle(isOn: Binding(get: { !user.hiddenCategories.contains(c.id) },
                                         set: { _ in user.toggleCategory(c.id) })) {
                        Text("\(c.name)  ·  \(store.byCategory[c.id]?.count ?? 0)")
                    }
                }
            }
        }
        .navigationTitle("Categories")
    }
}
