import AVFoundation
import Combine
import SwiftUI

/// Maximum resolution the player may pick from an HLS master playlist.
enum QualityOption: String, CaseIterable, Identifiable {
    case auto, p2160, p1080, p720, p480, p360
    var id: String { rawValue }
    var title: String {
        switch self {
        case .auto: return "Auto (best)"
        case .p2160: return "2160p (4K)"
        case .p1080: return "1080p"
        case .p720: return "720p"
        case .p480: return "480p"
        case .p360: return "360p (data saver)"
        }
    }
    var shortTitle: String { self == .auto ? "Auto" : title.components(separatedBy: " ")[0] }
    var maxResolution: CGSize {
        switch self {
        case .auto: return .zero
        case .p2160: return CGSize(width: 3840, height: 2160)
        case .p1080: return CGSize(width: 1920, height: 1080)
        case .p720: return CGSize(width: 1280, height: 720)
        case .p480: return CGSize(width: 854, height: 480)
        case .p360: return CGSize(width: 640, height: 360)
        }
    }
}

/// Drives AVPlayer for one channel at a time, with stream fallback + retry.
@MainActor
final class PlayerModel: ObservableObject {
    enum State: Equatable {
        case loading
        case playing
        case failed(String)
    }

    let player = AVPlayer()
    @Published private(set) var channel: Channel
    @Published private(set) var state: State = .loading
    @Published private(set) var streamIndex = 0
    @Published private(set) var attempt = 1
    @Published private(set) var videoSize: CGSize = .zero
    @Published private(set) var quality: QualityOption =
        QualityOption(rawValue: UserDefaults.standard.string(forKey: "quality") ?? "") ?? .auto
    private var sizeObs: NSKeyValueObservation?
    private var sizeTimer: Timer?
    /// Source indices already tried (and failed) in the current round.
    private var tried = Set<Int>()

    private(set) var playlist: [Channel]
    private var index: Int
    private var statusObs: NSKeyValueObservation?
    private var bufferObs: NSKeyValueObservation?
    private var timeoutTask: Task<Void, Never>?
    private var endObs: [NSObjectProtocol] = []
    private var generation = 0
    var onChannelChange: ((Channel) -> Void)?

    init(channel: Channel, playlist: [Channel]) {
        self.channel = channel
        self.playlist = playlist.isEmpty ? [channel] : playlist
        self.index = self.playlist.firstIndex(of: channel) ?? 0
        player.automaticallyWaitsToMinimizeStalling = true
        player.allowsExternalPlayback = true
        // presentationSize KVO can miss in-stream HLS variant switches: poll too.
        sizeTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, let item = self.player.currentItem, self.state == .playing else { return }
                let size = item.presentationSize
                if size != self.videoSize { self.videoSize = size }
            }
        }
        play(streamAt: 0)
        onChannelChange?(channel)
    }

    deinit { timeoutTask?.cancel() }

    var streamCount: Int { channel.streams.count }
    var currentQuality: String? { channel.streams[safe: streamIndex]?.quality }
    var previousChannel: Channel? { playlist.count > 1 ? playlist[(index - 1 + playlist.count) % playlist.count] : nil }
    var nextChannel: Channel? { playlist.count > 1 ? playlist[(index + 1) % playlist.count] : nil }

    func setQuality(_ q: QualityOption) {
        quality = q
        UserDefaults.standard.set(q.rawValue, forKey: "quality")
        if let item = player.currentItem { item.preferredMaximumResolution = q.maxResolution }
    }

    func next() { zap(by: 1) }
    func previous() { zap(by: -1) }

    private func zap(by delta: Int) {
        guard playlist.count > 1 else { return }
        index = (index + delta + playlist.count) % playlist.count
        channel = playlist[index]
        attempt = 1
        tried = []
        play(streamAt: 0)
        onChannelChange?(channel)
    }

    /// Start over from the best stream of this channel.
    func retry() { attempt = 1; tried = []; play(streamAt: 0) }

    /// Manually pick another source (the "next source" button).
    func nextSource() {
        guard streamCount > 1 else { retry(); return }
        tried = []   // a manual switch starts a fresh round: wrap around, don't dead-end at the last source
        play(streamAt: (streamIndex + 1) % streamCount)
    }

    func stop() {
        sizeTimer?.invalidate(); sizeTimer = nil
        generation += 1
        timeoutTask?.cancel()
        statusObs = nil; bufferObs = nil
        endObs.forEach(NotificationCenter.default.removeObserver)
        endObs = []
        player.pause()
        player.replaceCurrentItem(with: nil)
    }

    private func play(streamAt i: Int) {
        generation += 1
        let gen = generation
        timeoutTask?.cancel()
        statusObs = nil; bufferObs = nil; sizeObs = nil
        videoSize = .zero
        endObs.forEach(NotificationCenter.default.removeObserver)
        endObs = []
        streamIndex = i
        state = .loading

        guard let src = channel.streams[safe: i], let url = URL(string: src.url) else {
            fail(gen); return
        }
        // Apply the per-stream User-Agent / Referer from the iptv-org data.
        var headers: [String: String] = [:]
        if let ua = src.userAgent, !ua.isEmpty { headers["User-Agent"] = ua }
        if let ref = src.referrer, !ref.isEmpty { headers["Referer"] = ref }
        let asset: AVURLAsset
        if headers.isEmpty {
            asset = AVURLAsset(url: url)
        } else {
            asset = AVURLAsset(url: url, options: ["AVURLAssetHTTPHeaderFieldsKey": headers])
        }
        let item = AVPlayerItem(asset: asset)
        item.preferredForwardBufferDuration = 6
        item.preferredMaximumResolution = quality.maxResolution
        sizeObs = item.observe(\.presentationSize, options: [.new]) { [weak self] item, _ in
            Task { @MainActor in
                guard let self, gen == self.generation else { return }
                self.videoSize = item.presentationSize
            }
        }
        player.replaceCurrentItem(with: item)

        statusObs = item.observe(\.status, options: [.new]) { [weak self] item, _ in
            Task { @MainActor in
                guard let self, gen == self.generation else { return }
                switch item.status {
                case .readyToPlay:
                    self.state = .playing
                    self.timeoutTask?.cancel()
                    self.player.play()
                case .failed: self.fail(gen)
                default: break
                }
            }
        }
        let center = NotificationCenter.default
        endObs.append(center.addObserver(forName: .AVPlayerItemFailedToPlayToEndTime, object: item, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.fail(gen) }
        })
        player.play()

        // A dead host often never reports failure: give each stream 15 s to start.
        timeoutTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 15_000_000_000)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                guard let self, gen == self.generation, self.state == .loading else { return }
                self.fail(gen)
            }
        }
    }

    private func fail(_ gen: Int) {
        guard gen == generation else { return }
        timeoutTask?.cancel()
        tried.insert(streamIndex)
        // Next untried source, wrapping around (so a manual jump to a dead source falls back
        // to the ones before it instead of showing an error while earlier sources still work).
        let nextIdx = (1...max(streamCount, 1)).map { (streamIndex + $0) % max(streamCount, 1) }
            .first { !tried.contains($0) }
        if let nextIdx, streamCount > 0 {
            attempt += 1
            play(streamAt: nextIdx)
        } else {
            generation += 1
            statusObs = nil
            player.pause()
            state = .failed("This channel isn't available right now. Its stream may be offline or blocked in your region. (Tried \(streamCount) source\(streamCount == 1 ? "" : "s").)")
        }
    }
}

extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}
