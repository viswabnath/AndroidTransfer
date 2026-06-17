// src/Managers/BookmarkManager.swift
import Foundation

public class BookmarkManager {
    public static let shared = BookmarkManager()
    
    private let favoritesKey = "com.androidtransfer.favorites"
    private let recentsKey = "com.androidtransfer.recents"
    private let maxRecents = 8
    
    private init() {}
    
    public func getFavorites() -> [String: String] {
        if let dict = UserDefaults.standard.dictionary(forKey: favoritesKey) as? [String: String] {
            return dict
        }
        // Return default folders on first launch
        let defaults = [
            "DCIM": "DCIM / Photos",
            "Download": "Downloads",
            "Documents": "Documents",
            "Music": "Music"
        ]
        UserDefaults.standard.set(defaults, forKey: favoritesKey)
        return defaults
    }
    
    public func addFavorite(id: String, name: String) {
        var favs = getFavorites()
        favs[id] = name
        UserDefaults.standard.set(favs, forKey: favoritesKey)
    }
    
    public func removeFavorite(id: String) {
        var favs = getFavorites()
        favs.removeValue(forKey: id)
        UserDefaults.standard.set(favs, forKey: favoritesKey)
    }
    
    public func isFavorite(id: String) -> Bool {
        return getFavorites()[id] != nil
    }
    
    public struct RecentLocation: Codable, Equatable, Identifiable {
        public var id: String { pathId }
        public let pathId: String
        public let name: String
        public let fullPath: String
    }
    
    public func getRecentLocations() -> [RecentLocation] {
        guard let data = UserDefaults.standard.data(forKey: recentsKey),
              let list = try? JSONDecoder().decode([RecentLocation].self, from: data) else {
            return []
        }
        return list
    }
    
    public func addRecentLocation(pathId: String, name: String, fullPath: String) {
        var list = getRecentLocations()
        let recent = RecentLocation(pathId: pathId, name: name, fullPath: fullPath)
        
        list.removeAll { $0.pathId == pathId }
        list.insert(recent, at: 0)
        
        if list.count > maxRecents {
            list = Array(list.prefix(maxRecents))
        }
        
        if let data = try? JSONEncoder().encode(list) {
            UserDefaults.standard.set(data, forKey: recentsKey)
        }
    }
    
    public func clearRecents() {
        UserDefaults.standard.removeObject(forKey: recentsKey)
    }
}
