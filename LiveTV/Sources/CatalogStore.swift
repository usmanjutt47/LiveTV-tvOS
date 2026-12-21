import Foundation
import SwiftUI

@MainActor
final class CatalogStore: ObservableObject {
    enum Phase: Equatable {
        case loading
        case ready
        case failed(String)
    }

    @Published private(set) var phase: Phase = .loading
    @Published private(set) var isRefreshing = false
    /// Set when fresh data couldn't be fetched and cached data is shown instead.
    @Published private(set) var offlineNotice: String?
    @Published private(set) var catalog: Catalog?

    // Indices, built once per load.
    private(set) var byID: [String: Channel] = [:]
    private(set) var byCategory: [String: [Channel]] = [:]
    private(set) var byCountry: [String: [Channel]] = [:]
    private(set) var byLanguage: [String: [Channel]] = [:]

    static let maxAge: TimeInterval = 24 * 3600

    func start() async {
        guard catalog == nil else { return }
        if let cached = await CatalogService.loadCache() {
            apply(cached)
            if Date().timeIntervalSince(cached.updatedAt) < Self.maxAge { return }
            await refresh(silent: true)
        } else {
            await refresh(silent: false)
        }
    }

    func refresh(silent: Bool = false) async {
        guard !isRefreshing else { return }
        isRefreshing = true
        if catalog == nil { phase = .loading }
        defer { isRefreshing = false }
        do {
            let fresh = try await CatalogService.fetchFresh()
            offlineNotice = nil
            apply(fresh)
        } catch {
            if catalog != nil {
                offlineNotice = "Couldn't refresh the channel list. Showing saved data."
            } else {
                phase = .failed(Self.describe(error))
            }
        }
    }

    func resetAndReload() async {
        CatalogService.clearCache()
        catalog = nil
        byID = [:]; byCategory = [:]; byCountry = [:]; byLanguage = [:]
        await refresh()
    }

    private static func describe(_ error: Error) -> String {
        if let e = error as? URLError {
            switch e.code {
            case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed:
                return "You appear to be offline. Check your internet connection and try again."
            case .timedOut:
                return "The channel list took too long to download. Try again."
            default: break
            }
        }
        return "Couldn't load the channel list (\(error.localizedDescription))."
    }

    private func apply(_ c: Catalog) {
        // Rank: reliable streams, higher quality first — used for rows and lists.
        let ranked = c.channels.sorted { a, b in
            if a.hasReliableStream != b.hasReliableStream { return a.hasReliableStream }
            if a.logo != nil && b.logo == nil { return true }
            if a.logo == nil && b.logo != nil { return false }
            return a.bestQuality > b.bestQuality
        }
        var cat: [String: [Channel]] = [:], ctr: [String: [Channel]] = [:], lng: [String: [Channel]] = [:]
        for ch in ranked {
            for k in ch.categories { cat[k, default: []].append(ch) }
            ctr[ch.country, default: []].append(ch)
            for l in ch.languages { lng[l, default: []].append(ch) }
        }
        byID = Dictionary(uniqueKeysWithValues: c.channels.map { ($0.id, $0) })
        byCategory = cat; byCountry = ctr; byLanguage = lng
        catalog = c
        phase = .ready
    }

    // MARK: Lookups

    var allChannels: [Channel] { catalog?.channels ?? [] }
    var categories: [ChannelCategory] {
        (catalog?.categories ?? []).filter { !(byCategory[$0.id]?.isEmpty ?? true) }
    }
    var countries: [Country] {
        (catalog?.countries ?? []).filter { !(byCountry[$0.code]?.isEmpty ?? true) }
            .sorted { $0.name < $1.name }
    }
    var languages: [Language] {
        (catalog?.languages ?? []).filter { !(byLanguage[$0.code]?.isEmpty ?? true) }
            .sorted { $0.name < $1.name }
    }
    func country(_ code: String) -> Country? { catalog?.countries.first { $0.code == code } }
    func channels(ids: [String]) -> [Channel] { ids.compactMap { byID[$0] } }

    func search(_ q: String) -> [Channel] {
        let t = q.trimmingCharacters(in: .whitespaces).lowercased()
        guard !t.isEmpty else { return [] }
        let hits = allChannels.filter {
            $0.name.lowercased().contains(t) ||
            ($0.categories.contains { $0.contains(t) }) ||
            (country($0.country)?.name.lowercased().contains(t) ?? false)
        }
        return hits.sorted { a, b in
            let ap = a.name.lowercased().hasPrefix(t), bp = b.name.lowercased().hasPrefix(t)
            if ap != bp { return ap }
            return a.hasReliableStream && !b.hasReliableStream
        }
    }
}
