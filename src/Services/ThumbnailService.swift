// src/Services/ThumbnailService.swift
import Foundation
import AppKit

public actor ThumbnailService {
    public static let shared = ThumbnailService()
    
    private let fileManager = FileManager.default
    private var thumbnailDirURL: URL?
    private var activeRequests: [String: Task<URL?, Error>] = [:]
    
    private init() {
        guard let systemCacheURL = fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first else {
            return
        }
        let dir = systemCacheURL.appendingPathComponent("com.androidtransfer.AndroidTransfer/thumbnails")
        do {
            try fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
            self.thumbnailDirURL = dir
        } catch {
            print("[ThumbnailService] Failed to create thumbnail directory: \(error)")
        }
    }
    
    /// Requests a thumbnail URL for an image node. Downloads full image if needed,
    /// scales it down to 80x80 pixels, caches it, and deletes the full download to save space.
    public func getThumbnailURL(for node: DeviceNode, deviceService: DeviceServiceProtocol) async throws -> URL? {
        guard node.fileType == .image else { return nil }
        guard let thumbDir = thumbnailDirURL else { return nil }
        
        let escapedID = node.id
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: ":", with: "_")
            .replacingOccurrences(of: " ", with: "_")
        
        let thumbFilename = "thumb_\(escapedID).png"
        let thumbURL = thumbDir.appendingPathComponent(thumbFilename)
        
        // 1. Check if cached thumbnail already exists
        if fileManager.fileExists(atPath: thumbURL.path) {
            return thumbURL
        }
        
        // 2. Check if a task is already executing for this thumbnail
        if let activeTask = activeRequests[node.id] {
            return try await activeTask.value
        }
        
        // 3. Spawn a new task to handle download & resizing
        let task = Task<URL?, Error> {
            guard let cacheURL = await CacheManager.shared.getCachedFileURL(forNodeID: node.id, filename: node.name) else {
                return nil
            }
            
            // Download full image if it doesn't exist in preview cache
            if !fileManager.fileExists(atPath: cacheURL.path) {
                try await deviceService.downloadFile(node: node, to: cacheURL) { _, _ in
                    return 0 // continue download
                }
            }
            
            // Create thumbnail from loaded image
            guard let image = NSImage(contentsOf: cacheURL) else {
                try? fileManager.removeItem(at: cacheURL)
                return nil
            }
            
            let thumbnail = resizeImage(image, to: NSSize(width: 80, height: 80))
            
            guard let tiff = thumbnail.tiffRepresentation,
                  let bitmap = NSBitmapImageRep(data: tiff),
                  let pngData = bitmap.representation(using: .png, properties: [:]) else {
                try? fileManager.removeItem(at: cacheURL)
                return nil
            }
            
            try pngData.write(to: thumbURL)
            
            // Delete full image from cache to conserve space
            try? fileManager.removeItem(at: cacheURL)
            
            return thumbURL
        }
        
        activeRequests[node.id] = task
        
        defer {
            activeRequests.removeValue(forKey: node.id)
        }
        
        return try await task.value
    }
    
    private func resizeImage(_ image: NSImage, to newSize: NSSize) -> NSImage {
        let newImage = NSImage(size: newSize)
        newImage.lockFocus()
        image.draw(
            in: NSRect(origin: .zero, size: newSize),
            from: NSRect(origin: .zero, size: image.size),
            operation: .copy,
            fraction: 1.0
        )
        newImage.unlockFocus()
        return newImage
    }
    
    public func clearThumbnails() {
        guard let dir = thumbnailDirURL else { return }
        do {
            let urls = try fileManager.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
            for url in urls {
                try? fileManager.removeItem(at: url)
            }
        } catch {
            print("[ThumbnailService] Failed to clear thumbnail directory: \(error)")
        }
    }
}
