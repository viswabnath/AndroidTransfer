// src/Models/MTPModels.swift
import Foundation

// MARK: - Device Abstraction
public enum DeviceTransport: String, Codable, CaseIterable {
    case adb
    case mtp
    case mock
}

public struct DeviceCapabilities: Codable, Equatable {
    public let canUpload: Bool
    public let canDelete: Bool
    public let canRename: Bool
    public let canPreview: Bool
    public let canSync: Bool
    
    public static let adbDefault = DeviceCapabilities(canUpload: true, canDelete: true, canRename: true, canPreview: true, canSync: true)
    public static let mtpDefault = DeviceCapabilities(canUpload: true, canDelete: true, canRename: true, canPreview: true, canSync: false)
    public static let mockDefault = DeviceCapabilities(canUpload: true, canDelete: true, canRename: true, canPreview: true, canSync: true)
}

public struct ConnectedDevice: Identifiable, Equatable, Codable {
    public let id: String // Serial number or unique mock UUID
    public let name: String
    public let manufacturer: String
    public let androidVersion: String?
    public let transport: DeviceTransport
    public let capabilities: DeviceCapabilities
    
    public var displayName: String {
        return "\(manufacturer) \(name)"
    }
}

// MARK: - Storage Abstraction
public struct MTPStorage: Identifiable, Equatable, Codable {
    public let id: UInt32
    public let name: String
    public let maxCapacity: UInt64
    public let freeSpace: UInt64
    public let storageDescription: String?
    
    public var freeSpacePercentage: Double {
        guard maxCapacity > 0 else { return 0.0 }
        return Double(freeSpace) / Double(maxCapacity)
    }
    
    public var usedSpacePercentage: Double {
        return 1.0 - freeSpacePercentage
    }
}

// MARK: - File Node Abstraction
public enum MTPFileType: String, Codable {
    case folder
    case image
    case video
    case audio
    case document
    case archive
    case unknown
    
    public static func from(filename: String) -> MTPFileType {
        let ext = filename.lowercased().components(separatedBy: ".").last ?? ""
        switch ext {
        case "jpg", "jpeg", "png", "gif", "bmp", "heic", "webp":
            return .image
        case "mp4", "mkv", "avi", "mov", "wmv", "flv", "webm":
            return .video
        case "mp3", "wav", "m4a", "ogg", "flac", "aac":
            return .audio
        case "txt", "pdf", "doc", "docx", "xls", "xlsx", "ppt", "pptx", "md", "json", "html":
            return .document
        case "zip", "tar", "gz", "rar", "7z":
            return .archive
        default:
            return .unknown
        }
    }
}

public struct DeviceNode: Identifiable, Hashable, Codable {
    public let id: String           // MTP Object ID (uint32 as string) or ADB Absolute Path
    public let name: String
    public let fullPath: String     // Absolute path on Android filesystem
    public let parentID: String?    // Parent folder's ID
    public let size: Int64
    public let modificationDate: Date?
    public let isDirectory: Bool
    public let fileType: MTPFileType
    
    public init(id: String, name: String, fullPath: String, parentID: String?, size: Int64, modificationDate: Date?, isDirectory: Bool) {
        self.id = id
        self.name = name
        self.fullPath = fullPath
        self.parentID = parentID
        self.size = size
        self.modificationDate = modificationDate
        self.isDirectory = isDirectory
        self.fileType = isDirectory ? .folder : MTPFileType.from(filename: name)
    }
}

// MARK: - Transfer Structs
public enum TransferState: String, Codable {
    case queued
    case running
    case paused
    case retrying
    case failed
    case completed
}

public struct TransferItem: Identifiable, Equatable, Codable {
    public let id: UUID
    public let isUpload: Bool // true: Mac -> Android, false: Android -> Mac
    public let localURL: URL
    public let remoteNode: DeviceNode? // nil when uploading to a new path
    public let remotePath: String      // Destination path on Android
    public let storageID: UInt32       // Target storage
    
    // Status metrics
    public var state: TransferState
    public var progress: Double        // 0.0 to 1.0
    public var bytesTransferred: UInt64
    public var totalBytes: UInt64
    public var speedBytesPerSecond: Double
    public var retryCount: Int
    public var lastError: String?
    public var dateStarted: Date
    
    public init(id: UUID = UUID(), isUpload: Bool, localURL: URL, remoteNode: DeviceNode?, remotePath: String, storageID: UInt32, totalBytes: UInt64) {
        self.id = id
        self.isUpload = isUpload
        self.localURL = localURL
        self.remoteNode = remoteNode
        self.remotePath = remotePath
        self.storageID = storageID
        self.state = .queued
        self.progress = 0.0
        self.bytesTransferred = 0
        self.totalBytes = totalBytes
        self.speedBytesPerSecond = 0.0
        self.retryCount = 0
        self.lastError = nil
        self.dateStarted = Date()
    }
}

// MARK: - File Watcher & Sync Skeleton
public protocol FileWatcher {
    func startWatching(localPath: String, onChange: @escaping () -> Void)
    func stopWatching()
}

public enum SyncDirection: String, Codable {
    case toAndroid
    case toMac
    case bidirectional
}

public struct SyncProfile: Codable, Identifiable, Equatable {
    public let id: UUID
    public var localPath: String
    public var remotePath: String
    public var direction: SyncDirection
    public var lastSyncDate: Date?
    
    public init(id: UUID = UUID(), localPath: String, remotePath: String, direction: SyncDirection, lastSyncDate: Date? = nil) {
        self.id = id
        self.localPath = localPath
        self.remotePath = remotePath
        self.direction = direction
        self.lastSyncDate = lastSyncDate
    }
}
