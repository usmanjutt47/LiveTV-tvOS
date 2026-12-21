import Foundation

/// Favorites, recents, last channel and hidden categories.
/// Stored in UserDefaults (tvOS has no persistent Documents folder; ids only, so it stays tiny).
@MainActor
final class UserData: ObservableObject {
    @Published private(set) var favorites: [String] { didSet { save(favorites, "favorites") } }
    @Published private(set) var recents: [String] { didSet { save(recents, "recents") } }
    @Published private(set) var hiddenCategories: Set<String> {
        didSet { save(Array(hiddenCategories), "hiddenCategories") }
    }
    @Published var lastChannelID: String? {
        didSet { UserDefaults.standard.set(lastChannelID, forKey: "lastChannel") }
    }

    init() {
        let d = UserDefaults.standard
        favorites = d.stringArray(forKey: "favorites") ?? []
        recents = d.stringArray(forKey: "recents") ?? []
        hiddenCategories = Set(d.stringArray(forKey: "hiddenCategories") ?? [])
        lastChannelID = d.string(forKey: "lastChannel")
    }

    private func save(_ v: [String], _ key: String) { UserDefaults.standard.set(v, forKey: key) }

    func isFavorite(_ id: String) -> Bool { favorites.contains(id) }
    func toggleFavorite(_ id: String) {
        if let i = favorites.firstIndex(of: id) { favorites.remove(at: i) } else { favorites.insert(id, at: 0) }
    }
    func markWatched(_ id: String) {
        recents.removeAll { $0 == id }
        recents.insert(id, at: 0)
        if recents.count > 30 { recents.removeLast(recents.count - 30) }
        lastChannelID = id
    }
    func removeRecent(_ id: String) { recents.removeAll { $0 == id } }
    func toggleCategory(_ id: String) {
        if hiddenCategories.contains(id) { hiddenCategories.remove(id) } else { hiddenCategories.insert(id) }
    }
    func clearFavorites() { favorites = [] }
    func clearRecents() { recents = []; lastChannelID = nil }
    func clearAll() { clearFavorites(); clearRecents(); hiddenCategories = [] }
}
