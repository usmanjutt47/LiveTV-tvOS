import Foundation

/// Downloads the public iptv-org API and builds a compact, playable catalog.
/// The app only uses these files as playlist metadata; it hosts nothing.
enum CatalogService {
    static let base = URL(string: "https://iptv-org.github.io/api/")!

    static var cacheURL: URL {
        let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        return dir.appendingPathComponent("catalog-v1.json")
    }

    static func loadCache() async -> Catalog? {
        await Task.detached(priority: .userInitiated) { () -> Catalog? in
            guard let data = try? Data(contentsOf: cacheURL) else { return nil }
            let dec = JSONDecoder()
            dec.dateDecodingStrategy = .secondsSince1970
            return try? dec.decode(Catalog.self, from: data)
        }.value
    }

    static func clearCache() {
        try? FileManager.default.removeItem(at: cacheURL)
    }

    static func fetchFresh() async throws -> Catalog {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 45
        cfg.waitsForConnectivity = false
        let session = URLSession(configuration: cfg)

        async let channelsData = download("channels.json", session)
        async let streamsData = download("streams.json", session)
        async let feedsData = download("feeds.json", session)
        async let logosData = download("logos.json", session)
        async let categoriesData = download("categories.json", session)
        async let countriesData = download("countries.json", session)
        async let languagesData = download("languages.json", session)

        let blobs = try await (channelsData, streamsData, feedsData, logosData,
                               categoriesData, countriesData, languagesData)
        let catalog = try await Task.detached(priority: .userInitiated) {
            try build(channels: blobs.0, streams: blobs.1, feeds: blobs.2, logos: blobs.3,
                      categories: blobs.4, countries: blobs.5, languages: blobs.6)
        }.value
        try? save(catalog)
        return catalog
    }

    private static func download(_ file: String, _ session: URLSession) async throws -> Data {
        let (data, resp) = try await session.data(from: base.appendingPathComponent(file))
        guard let http = resp as? HTTPURLResponse, http.statusCode == 200 else {
            throw URLError(.badServerResponse)
        }
        return data
    }

    private static func save(_ catalog: Catalog) throws {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .secondsSince1970
        try enc.encode(catalog).write(to: cacheURL, options: .atomic)
    }

    // MARK: - Join channels <-> streams

    static func build(channels: Data, streams: Data, feeds: Data, logos: Data,
                      categories: Data, countries: Data, languages: Data) throws -> Catalog {
        let dec = JSONDecoder()
        let rawChannels = try dec.decode([RawAPI.Channel].self, from: channels)
        let rawStreams = try dec.decode([RawAPI.Stream].self, from: streams)
        let rawFeeds = try dec.decode([RawAPI.Feed].self, from: feeds)
        let rawLogos = try dec.decode([RawAPI.Logo].self, from: logos)
        let rawCategories = try dec.decode([RawAPI.Category].self, from: categories)
        let rawCountries = try dec.decode([RawAPI.Country].self, from: countries)
        let rawLanguages = try dec.decode([RawAPI.Language].self, from: languages)

        // Streams per channel. AVPlayer only plays HLS, so DASH (.mpd) etc. are dropped.
        var streamsByChannel: [String: [StreamSource]] = [:]
        for s in rawStreams {
            guard let ch = s.channel, s.url.lowercased().contains(".m3u8"),
                  URL(string: s.url) != nil else { continue }
            streamsByChannel[ch, default: []].append(StreamSource(
                url: s.url, quality: s.quality,
                userAgent: s.user_agent, referrer: s.referrer,
                geoBlocked: s.labels.contains("Geo-blocked"),
                not247: s.labels.contains("Not 24/7")))
        }

        // Languages from the main feed (fallback: any feed).
        var langsByChannel: [String: [String]] = [:]
        var mainSeen = Set<String>()
        for f in rawFeeds {
            if f.is_main { langsByChannel[f.channel] = f.languages; mainSeen.insert(f.channel) }
            else if !mainSeen.contains(f.channel), langsByChannel[f.channel] == nil {
                langsByChannel[f.channel] = f.languages
            }
        }

        // Best logo per channel: in use, not SVG (UIKit can't render it), widest up to 800px.
        var logoByChannel: [String: (score: Int, url: String)] = [:]
        for l in rawLogos where (l.format ?? "").uppercased() != "SVG" && !l.url.lowercased().hasSuffix(".svg") {
            let score = (l.in_use ? 10_000 : 0) + min(l.width, 800)
            if let cur = logoByChannel[l.channel], cur.score >= score { continue }
            logoByChannel[l.channel] = (score, l.url)
        }

        var out: [Channel] = []
        for c in rawChannels where c.closed == nil && !c.is_nsfw && !c.categories.contains("xxx") {
            guard var list = streamsByChannel[c.id], !list.isEmpty else { continue }
            // Working-looking streams first (not geo-blocked), then higher quality.
            list.sort {
                if $0.geoBlocked != $1.geoBlocked { return !$0.geoBlocked }
                return $0.qualityRank > $1.qualityRank
            }
            var seen = Set<String>()
            list = list.filter { seen.insert($0.url).inserted }
            out.append(Channel(id: c.id, name: c.name, country: c.country.uppercased(),
                               categories: c.categories, languages: langsByChannel[c.id] ?? [],
                               logo: logoByChannel[c.id]?.url, website: c.website, streams: list))
        }
        out.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }

        let cats = rawCategories.filter { $0.id != "xxx" }.map { ChannelCategory(id: $0.id, name: $0.name) }
        let ctrs = rawCountries.map { Country(code: $0.code.uppercased(), name: $0.name, flag: $0.flag) }
        let usedLangs = Set(out.flatMap(\.languages))
        let langs = rawLanguages.filter { usedLangs.contains($0.code) }.map { Language(code: $0.code, name: $0.name) }
        return Catalog(channels: out, categories: cats, countries: ctrs, languages: langs, updatedAt: Date())
    }
}
