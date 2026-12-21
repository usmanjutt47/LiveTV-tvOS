import SwiftUI
import AVFoundation

/// Wraps a request to play `channel` while zapping through `playlist`.
struct PlaybackRequest: Identifiable {
    let id = UUID()
    let channel: Channel
    let playlist: [Channel]
}

@MainActor
final class Router: ObservableObject {
    @Published var request: PlaybackRequest?
    func play(_ channel: Channel, in playlist: [Channel]) {
        request = PlaybackRequest(channel: channel, playlist: playlist)
    }
}

extension UserData {
    func isVisible(_ c: Channel) -> Bool {
        c.categories.isEmpty || !c.categories.allSatisfy { hiddenCategories.contains($0) }
    }
}

struct ChannelCard: View {
    let channel: Channel
    let playlist: [Channel]
    @EnvironmentObject var router: Router
    @EnvironmentObject var user: UserData
    @EnvironmentObject var store: CatalogStore
    static let size = CGSize(width: 320, height: 180)

    var body: some View {
        Button { router.play(channel, in: playlist) } label: {
            VStack(alignment: .leading, spacing: 10) {
                ZStack(alignment: .topTrailing) {
                    RoundedRectangle(cornerRadius: 16)
                        .fill(LinearGradient(colors: [Color(white: 0.22), Color(white: 0.12)],
                                             startPoint: .top, endPoint: .bottom))
                    LogoView(url: channel.logo, name: channel.name)
                        .padding(26)
                    if user.isFavorite(channel.id) {
                        Image(systemName: "heart.fill").foregroundStyle(Theme.accent)
                            .font(.system(size: 22)).padding(12)
                    }
                    if !channel.hasReliableStream {
                        Text("GEO").font(.system(size: 16, weight: .bold)).padding(.horizontal, 8).padding(.vertical, 3)
                            .background(Capsule().fill(.orange)).foregroundStyle(.black)
                            .padding(10).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    }
                }
                .frame(width: Self.size.width, height: Self.size.height)
                Text(channel.name).font(.system(size: 24, weight: .semibold)).lineLimit(1)
                    .foregroundStyle(.white).frame(width: Self.size.width, alignment: .leading)
                Text(subtitle).font(.system(size: 20)).lineLimit(1)
                    .foregroundStyle(Theme.secondary).frame(width: Self.size.width, alignment: .leading)
            }
        }
        .buttonStyle(FocusLiftStyle())
        .contextMenu {
            Button(user.isFavorite(channel.id) ? "Remove from Favorites" : "Add to Favorites") {
                user.toggleFavorite(channel.id)
            }
            if user.recents.contains(channel.id) {
                Button("Remove from Recently Watched", role: .destructive) { user.removeRecent(channel.id) }
            }
        }
    }

    private var subtitle: String {
        let c = store.country(channel.country)
        let cat = channel.categories.first?.capitalized ?? ""
        return [c.map { "\($0.flag) \($0.name)" }, cat.isEmpty ? nil : cat].compactMap { $0 }.joined(separator: " · ")
    }
}

struct LogoView: View {
    let url: String?
    let name: String
    var body: some View {
        if let url, let u = URL(string: url) {
            AsyncImage(url: u) { phase in
                switch phase {
                case .success(let img): img.resizable().scaledToFit().frame(maxWidth: .infinity, maxHeight: .infinity)
                case .failure: placeholder
                default: ProgressView().tint(.white.opacity(0.4))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            placeholder
        }
    }
    private var placeholder: some View {
        Text(String(name.split(separator: " ").prefix(2).compactMap(\.first)).uppercased())
            .font(.system(size: 54, weight: .heavy)).foregroundStyle(.white.opacity(0.55))
    }
}

struct ChannelRow: View {
    let title: String
    let channels: [Channel]
    var limit = 30
    var seeAll: Bool = true
    @EnvironmentObject var user: UserData

    var body: some View {
        let shown = Array(channels.prefix(limit))
        VStack(alignment: .leading, spacing: 18) {
            SectionTitle(text: title)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 36) {
                    ForEach(shown) { ch in ChannelCard(channel: ch, playlist: shown) }
                    if seeAll && channels.count > limit {
                        NavigationLink(value: ChannelListRoute(title: title, channels: channels)) {
                            VStack(spacing: 12) {
                                Image(systemName: "chevron.right.circle.fill").font(.system(size: 60))
                                Text("See All \(channels.count)").font(.system(size: 26, weight: .semibold))
                            }
                            .frame(width: ChannelCard.size.width, height: ChannelCard.size.height)
                            .background(RoundedRectangle(cornerRadius: 16).fill(Theme.surface))
                        }
                        .buttonStyle(FocusLiftStyle())
                    }
                }
                .padding(.horizontal, Theme.margin).padding(.vertical, 40)
            }
            .padding(.vertical, -30)
        }
    }
}

struct ChannelListRoute: Hashable {
    let title: String
    let channels: [Channel]
}

struct ChannelGrid: View {
    let channels: [Channel]
    private let columns = [GridItem(.adaptive(minimum: 320, maximum: 340), spacing: 40, alignment: .top)]
    var body: some View {
        ScrollView {
            LazyVGrid(columns: columns, alignment: .leading, spacing: 50) {
                ForEach(channels) { ChannelCard(channel: $0, playlist: channels) }
            }
            .padding(.horizontal, Theme.margin).padding(.vertical, 40)
        }
    }
}

struct ChannelListScreen: View {
    let title: String
    let channels: [Channel]
    @EnvironmentObject var user: UserData
    var body: some View {
        let list = channels.filter(user.isVisible)
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.system(size: 52, weight: .bold))
                Text("\(list.count) channels").font(.title3).foregroundStyle(Theme.secondary)
            }
            .padding(.horizontal, Theme.margin).padding(.top, 20)
            if list.isEmpty {
                EmptyStateView(symbol: "tv.slash", title: "No channels here",
                               message: "Nothing to show. Some categories may be hidden in Settings.")
            } else {
                ChannelGrid(channels: list)
            }
        }
        .background(Theme.background.ignoresSafeArea())
    }
}

/// Raw AVPlayerLayer host — keeps the video chrome-free so SwiftUI draws our own overlay.
struct PlayerSurface: UIViewRepresentable {
    let player: AVPlayer
    final class V: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var layer_: AVPlayerLayer { layer as! AVPlayerLayer }
    }
    func makeUIView(context: Context) -> V {
        let v = V(); v.layer_.player = player; v.layer_.videoGravity = .resizeAspect; v.backgroundColor = .black
        return v
    }
    func updateUIView(_ uiView: V, context: Context) { uiView.layer_.player = player }
}
