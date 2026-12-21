import SwiftUI
import AVFoundation

struct PlayerScreen: View {
    @StateObject private var model: PlayerModel
    @EnvironmentObject var user: UserData
    @EnvironmentObject var store: CatalogStore
    @Environment(\.dismiss) private var dismiss

    enum Field: Hashable { case surface, prev, fav, quality, source, next, retry }
    @FocusState private var focus: Field?
    @State private var showControls = false
    @State private var showInfo = true
    @State private var hideTask: Task<Void, Never>?
    @State private var paused = false

    init(channel: Channel, playlist: [Channel]) {
        _model = StateObject(wrappedValue: PlayerModel(channel: channel, playlist: playlist))
    }

    private var failed: Bool { if case .failed = model.state { return true } else { return false } }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            PlayerSurface(player: model.player).ignoresSafeArea()

            // Remote-control capture layer. Up/down = zap, left/right or click = controls.
            Color.clear
                .contentShape(Rectangle())
                .focusable(!showControls && !failed)
                .focused($focus, equals: .surface)
                .onMoveCommand { dir in
                    switch dir {
                    case .up: model.next(); flashInfo()
                    case .down: model.previous(); flashInfo()
                    default: revealControls()
                    }
                }
                .onTapGesture { revealControls() }
                .onPlayPauseCommand {
                    paused.toggle()
                    paused ? model.player.pause() : model.player.play()
                    flashInfo()
                }
                .ignoresSafeArea()

            if case .loading = model.state { loadingOverlay }
            if case .failed(let msg) = model.state { errorOverlay(msg) }

            if (showInfo || showControls) && !failed { infoOverlay }
        }
        .background(Color.black)
        .onExitCommand {
            if showControls { hideControls() } else { model.stop(); dismiss() }
        }
        .onAppear {
            focus = .surface
            user.markWatched(model.channel.id)
            flashInfo()
        }
        .onChange(of: model.channel) { ch in
            user.markWatched(ch.id)
            paused = false
        }
        .onChange(of: failed) { f in if f { focus = .retry } else if !showControls { focus = .surface } }
        .onDisappear { model.stop() }
    }

    // MARK: Overlays

    private var loadingOverlay: some View {
        VStack(spacing: 20) {
            ProgressView().scaleEffect(2)
            Text("Tuning to \(model.channel.name)…").font(.title2.bold())
            if model.streamCount > 1 {
                Text("Source \(model.streamIndex + 1) of \(model.streamCount)").font(.headline).foregroundStyle(.white.opacity(0.7))
            }
        }
        .padding(40)
        .background(RoundedRectangle(cornerRadius: 24).fill(.black.opacity(0.6)))
    }

    private func errorOverlay(_ msg: String) -> some View {
        VStack(spacing: 24) {
            Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 80)).foregroundStyle(.orange)
            Text("\(model.channel.name) can't be played").font(.largeTitle.bold())
            Text(msg).font(.title3).multilineTextAlignment(.center).frame(maxWidth: 900).foregroundStyle(.white.opacity(0.8))
            HStack(spacing: 30) {
                Button("Try Again") { model.retry() }
                    .buttonStyle(PillButtonStyle(prominent: true)).focused($focus, equals: .retry)
                if model.nextChannel != nil {
                    Button("Next Channel") { model.next(); flashInfo() }.buttonStyle(PillButtonStyle())
                }
                Button("Close") { model.stop(); dismiss() }.buttonStyle(PillButtonStyle())
            }
        }
        .padding(50)
        .background(RoundedRectangle(cornerRadius: 30).fill(.black.opacity(0.8)))
    }

    private var infoOverlay: some View {
        VStack {
            Spacer()
            VStack(alignment: .leading, spacing: 22) {
                HStack(spacing: 28) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 14).fill(Color(white: 0.2))
                        LogoView(url: model.channel.logo, name: model.channel.name).padding(10)
                    }.frame(width: 150, height: 90)
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 14) {
                            Text(model.channel.name).font(.system(size: 42, weight: .bold)).lineLimit(1)
                            Text("● LIVE").font(.system(size: 20, weight: .heavy)).padding(.horizontal, 12).padding(.vertical, 4)
                                .background(Capsule().fill(Theme.accent))
                            if model.videoSize.height > 0 { Text(String(Int(model.videoSize.height)) + "p").font(.system(size: 20, weight: .semibold)).foregroundStyle(.white.opacity(0.8)) }
                            else if let q = model.currentQuality { Text(q).font(.system(size: 20, weight: .semibold)).foregroundStyle(.white.opacity(0.8)) }
                        }
                        Text(detailLine).font(.system(size: 24)).foregroundStyle(.white.opacity(0.7)).lineLimit(1)
                    }
                    Spacer()
                    if model.streamCount > 1 {
                        Text("Source \(model.streamIndex + 1)/\(model.streamCount)").font(.system(size: 22)).foregroundStyle(.white.opacity(0.7))
                    }
                }
                if showControls {
                    HStack(spacing: 24) {
                        Button { model.previous(); flashInfo(); bump() } label: { Label("Previous", systemImage: "chevron.down") }
                            .buttonStyle(PillButtonStyle()).focused($focus, equals: .prev)
                        Button { user.toggleFavorite(model.channel.id); bump() } label: {
                            Label(user.isFavorite(model.channel.id) ? "Favorited" : "Favorite",
                                  systemImage: user.isFavorite(model.channel.id) ? "heart.fill" : "heart")
                        }.buttonStyle(PillButtonStyle(prominent: user.isFavorite(model.channel.id))).focused($focus, equals: .fav)
                        Menu {
                            ForEach(QualityOption.allCases) { q in
                                Button {
                                    model.setQuality(q); bump()
                                } label: {
                                    if q == model.quality { Label(q.title, systemImage: "checkmark") } else { Text(q.title) }
                                }
                            }
                        } label: { Label("Quality: \(model.quality.shortTitle)", systemImage: "slider.horizontal.3") }
                            .buttonStyle(PillButtonStyle()).focused($focus, equals: .quality)
                        Button { model.nextSource(); bump() } label: { Label("Next Source", systemImage: "arrow.triangle.2.circlepath") }
                            .buttonStyle(PillButtonStyle()).focused($focus, equals: .source)
                            .disabled(model.streamCount < 2)
                        Button { model.next(); flashInfo(); bump() } label: { Label("Next", systemImage: "chevron.up") }
                            .buttonStyle(PillButtonStyle()).focused($focus, equals: .next)
                    }
                    Text("Up / Down on the remote switches channel · Menu to go back")
                        .font(.system(size: 20)).foregroundStyle(.white.opacity(0.5))
                }
            }
            .padding(.horizontal, 70).padding(.vertical, 40)
            .background(LinearGradient(colors: [.clear, .black.opacity(0.85)], startPoint: .top, endPoint: .bottom).ignoresSafeArea())
        }
        .transition(.opacity)
        .animation(.easeInOut(duration: 0.2), value: showControls)
    }

    private var detailLine: String {
        let c = store.country(model.channel.country)
        let cats = model.channel.categories.map(\.capitalized).joined(separator: ", ")
        var parts = [c.map { "\($0.flag) \($0.name)" }, cats.isEmpty ? nil : cats].compactMap { $0 }
        if paused { parts.append("Paused") }
        return parts.joined(separator: " · ")
    }

    // MARK: Control visibility

    private func revealControls() {
        showControls = true
        focus = .next
        bump()
    }
    private func hideControls() {
        hideTask?.cancel()
        showControls = false
        focus = .surface
    }
    private func bump() {
        hideTask?.cancel()
        hideTask = Task {
            try? await Task.sleep(nanoseconds: 12_000_000_000)
            if !Task.isCancelled {
                await MainActor.run {
                    // Don't yank the controls away while the Quality menu is open.
                    if focus == .quality || focus == nil { bump() } else { hideControls() }
                }
            }
        }
    }
    private func flashInfo() {
        showInfo = true
        Task {
            try? await Task.sleep(nanoseconds: 4_500_000_000)
            await MainActor.run { if !showControls { showInfo = false } }
        }
    }
}
