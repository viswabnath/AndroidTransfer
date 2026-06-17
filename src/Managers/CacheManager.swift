// src/Managers/CacheManager.swift
import Foundation

public actor CacheManager {
    public static let shared = CacheManager()
    
    private let fileManager = FileManager.default
    private var cacheDirectoryURL: URL?
    
    private init() {
        guard let systemCacheURL = fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first else {
            return
        }
        let appCacheDir = systemCacheURL.appendingPathComponent("com.androidtransfer.AndroidTransfer")
        do {
            try fileManager.createDirectory(at: appCacheDir, withIntermediateDirectories: true)
            self.cacheDirectoryURL = appCacheDir
        } catch {
            print("Failed to create cache directory: \(error)")
        }
    }
    
    public func getCacheDirectory() -> URL? {
        return cacheDirectoryURL
    }
    
    public func getCachedFileURL(forNodeID nodeID: String, filename: String) -> URL? {
        guard let cacheDir = cacheDirectoryURL else { return nil }
        // Clean special characters from ID to make a safe directory name
        let escapedID = nodeID
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: ":", with: "_")
            .replacingOccurrences(of: " ", with: "_")
        
        let folder = cacheDir.appendingPathComponent(escapedID)
        do {
            try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
            return folder.appendingPathComponent(filename)
        } catch {
            return nil
        }
    }
    
    public func isCached(nodeID: String, filename: String) -> Bool {
        guard let url = getCachedFileURL(forNodeID: nodeID, filename: filename) else { return false }
        return fileManager.fileExists(atPath: url.path)
    }
    
    public func clearCache() {
        guard let cacheDir = cacheDirectoryURL else { return }
        do {
            let urls = try fileManager.contentsOfDirectory(at: cacheDir, includingPropertiesForKeys: nil)
            for url in urls {
                try? fileManager.removeItem(at: url)
            }
        } catch {
            print("Failed to clear cache contents: \(error)")
        }
    }
}
