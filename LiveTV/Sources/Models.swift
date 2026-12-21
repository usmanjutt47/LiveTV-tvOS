import Foundation

struct StreamSource: Codable, Hashable {
    var url: String
    var quality: String?
    var userAgent: String?
    var referrer: String?
    var geoBlocked: Bool
    var not247: Bool

    var qualityRank: Int {
        guard let q = quality else { return 0 }
        return Int(q.filter(\.isNumber)) ?? 0
    }
}

struct Channel: Codable, Identifiable, Hashable {
    let id: String
    var name: String
    var country: String
    var categories: [String]
    var languages: [String]
    var logo: String?
    var website: String?
    var streams: [StreamSource]

    var hasReliableStream: Bool { streams.contains { !$0.geoBlocked } }
    var bestQuality: Int { streams.map(\.qualityRank).max() ?? 0 }
    var is247: Bool { streams.contains { !$0.not247 } }
}

struct ChannelCategory: Codable, Identifiable, Hashable {
    let id: String
    var name: String
}

struct Country: Codable, Identifiable, Hashable {
    var id: String { code }
    let code: String
    var name: String
    var flag: String
}

struct Language: Codable, Identifiable, Hashable {
    var id: String { code }
    let code: String
    var name: String
}

struct Catalog: Codable {
    var channels: [Channel]
    var categories: [ChannelCategory]
    var countries: [Country]
    var languages: [Language]
    var updatedAt: Date
}

// MARK: - Raw iptv-org API shapes (https://iptv-org.github.io/api/)

enum RawAPI {
    struct Channel: Decodable {
        let id: String
        let name: String
        let country: String
        let categories: [String]
        let is_nsfw: Bool
        let closed: String?
        let website: String?
    }
    struct Stream: Decodable {
        let channel: String?
        let url: String
        let quality: String?
        let labels: [String]
        let user_agent: String?
        let referrer: String?
    }
    struct Feed: Decodable {
        let channel: String
        let is_main: Bool
        let languages: [String]
    }
    struct Logo: Decodable {
        let channel: String
        let in_use: Bool
        let width: Int
        let format: String?
        let url: String
    }
    struct Category: Decodable { let id: String; let name: String }
    struct Country: Decodable { let code: String; let name: String; let flag: String }
    struct Language: Decodable { let code: String; let name: String }
}
