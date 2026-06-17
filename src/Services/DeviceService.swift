// src/Services/DeviceService.swift
import Foundation

/// Protocol that abstracts operations on a connected Android device.
/// All implementations (ADB, MTP, Mock) must conform to this protocol.
public protocol DeviceServiceProtocol: AnyObject {
    /// The associated device info
    var device: ConnectedDevice { get }
    
    /// Fetches all storage spaces (e.g. Internal vs SD Card)
    func getStorageDevices() async throws -> [MTPStorage]
    
    /// Lists the contents of a directory node. If parentNode is nil, lists the root.
    func listDirectory(storageID: UInt32, parentNode: DeviceNode?) async throws -> [DeviceNode]
    
    /// Downloads a file from the device to local storage.
    /// The progress callback receives (sent, total) bytes and should return 0 to continue or non-zero to cancel.
    func downloadFile(node: DeviceNode, to localURL: URL, progress: @escaping (UInt64, UInt64) -> Int) async throws
    
    /// Uploads a file from Mac to the device.
    /// The progress callback receives (sent, total) bytes and should return 0 to continue or non-zero to cancel.
    func uploadFile(from localURL: URL, filename: String, parentNode: DeviceNode?, storageID: UInt32, progress: @escaping (UInt64, UInt64) -> Int) async throws -> DeviceNode
    
    /// Deletes a file or directory node from the device.
    func deleteObject(node: DeviceNode) async throws
    
    /// Creates a folder on the device under the specified parent and storage.
    func createFolder(name: String, parentNode: DeviceNode?, storageID: UInt32) async throws -> DeviceNode
    
    /// Renames a file or directory node.
    func renameObject(node: DeviceNode, newName: String) async throws -> DeviceNode
}

/// Custom error types for device operations
public enum DeviceServiceError: Error, LocalizedError, CustomStringConvertible {
    case notConnected
    case transferCancelled
    case readFailed(String)
    case writeFailed(String)
    case commandFailed(String)
    case fileNotFound
    case unsupportedOperation
    
    public var description: String {
        return errorDescription ?? "Unknown device error"
    }
    
    public var localizedDescription: String {
        return errorDescription ?? "Unknown device error"
    }
    
    public var errorDescription: String? {
        switch self {
        case .notConnected:
            return "Device is not connected."
        case .transferCancelled:
            return "File transfer was cancelled by the user."
        case .readFailed(let msg):
            return "Read operation failed: \(msg)"
        case .writeFailed(let msg):
            return "Write operation failed: \(msg)"
        case .commandFailed(let msg):
            return "Command execution failed: \(msg)"
        case .fileNotFound:
            return "File or folder was not found on the device."
        case .unsupportedOperation:
            return "This transport does not support this operation."
        }
    }
}
