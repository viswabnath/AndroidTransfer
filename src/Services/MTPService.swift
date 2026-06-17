// src/Services/MTPService.swift
import Foundation

public class MTPProgressContext {
    let closure: (UInt64, UInt64) -> Int
    
    public init(closure: @escaping (UInt64, UInt64) -> Int) {
        self.closure = closure
    }
}

public class MTPService: DeviceServiceProtocol {
    public let device: ConnectedDevice
    
    public init(device: ConnectedDevice) {
        self.device = device
    }
    
    public func getStorageDevices() async throws -> [MTPStorage] {
        var cStorages = [CStorageInfo](repeating: CStorageInfo(), count: 16)
        let count = mtp_get_storages(&cStorages, 16)
        guard count >= 0 else {
            throw DeviceServiceError.readFailed("MTP: Failed to fetch storage devices")
        }
        
        var list: [MTPStorage] = []
        for i in 0..<Int(count) {
            let s = cStorages[i]
            // Safe C string conversions
            let desc: String = withUnsafeBytes(of: s.description) { rawBuffer in
                let ptr = rawBuffer.baseAddress!.assumingMemoryBound(to: CChar.self)
                return String(cString: ptr)
            }
            list.append(MTPStorage(
                id: s.id,
                name: desc.isEmpty ? "Internal Storage" : desc,
                maxCapacity: s.max_capacity,
                freeSpace: s.free_space,
                storageDescription: desc
            ))
        }
        return list
    }
    
    public func listDirectory(storageID: UInt32, parentNode: DeviceNode?) async throws -> [DeviceNode] {
        // Root folder ID in MTP is LIBMTP_FILES_AND_FOLDERS_ROOT (0xffffffff)
        let parentID: UInt32 = parentNode != nil ? (UInt32(parentNode!.id) ?? 0xffffffff) : 0xffffffff
        
        var cFiles = [CFileInfo](repeating: CFileInfo(), count: 1024)
        let count = mtp_list_directory(storageID, parentID, &cFiles, 1024)
        guard count >= 0 else {
            throw DeviceServiceError.readFailed("MTP: Failed to list directory ID \(parentID)")
        }
        
        var list: [DeviceNode] = []
        for i in 0..<Int(count) {
            let f = cFiles[i]
            let name: String = withUnsafeBytes(of: f.name) { rawBuffer in
                let ptr = rawBuffer.baseAddress!.assumingMemoryBound(to: CChar.self)
                return String(cString: ptr)
            }
            
            let parentPath = parentNode?.fullPath ?? ""
            let fullPath = parentPath.hasSuffix("/") ? "\(parentPath)\(name)" : "\(parentPath)/\(name)"
            
            list.append(DeviceNode(
                id: String(f.id),
                name: name,
                fullPath: fullPath,
                parentID: parentNode?.id,
                size: Int64(f.size),
                modificationDate: Date(timeIntervalSince1970: TimeInterval(f.modification_time)),
                isDirectory: f.is_directory
            ))
        }
        return list
    }
    
    public func downloadFile(node: DeviceNode, to localURL: URL, progress: @escaping (UInt64, UInt64) -> Int) async throws {
        guard let fileID = UInt32(node.id) else {
            throw DeviceServiceError.fileNotFound
        }
        
        // Pass Swift progress closure context to C
        let context = MTPProgressContext(closure: progress)
        let contextPtr = UnsafeMutableRawPointer(Unmanaged.passRetained(context).toOpaque())
        
        let cCallback: CProgressCallback = { (sent, total, userData) -> Int32 in
            guard let userData = userData else { return 0 }
            let ctx = Unmanaged<MTPProgressContext>.fromOpaque(userData).takeUnretainedValue()
            return Int32(ctx.closure(sent, total))
        }
        
        let success = mtp_download_file(fileID, localURL.path, cCallback, contextPtr)
        
        // Release retained Swift context
        Unmanaged<MTPProgressContext>.fromOpaque(contextPtr).release()
        
        if !success {
            // Check if file was deleted due to cancellation
            if !FileManager.default.fileExists(atPath: localURL.path) {
                throw DeviceServiceError.transferCancelled
            }
            throw DeviceServiceError.readFailed("MTP: Download of file ID \(fileID) failed")
        }
    }
    
    public func uploadFile(from localURL: URL, filename: String, parentNode: DeviceNode?, storageID: UInt32, progress: @escaping (UInt64, UInt64) -> Int) async throws -> DeviceNode {
        let parentID: UInt32 = parentNode != nil ? (UInt32(parentNode!.id) ?? 0xffffffff) : 0xffffffff
        
        // Pass Swift progress closure context to C
        let context = MTPProgressContext(closure: progress)
        let contextPtr = UnsafeMutableRawPointer(Unmanaged.passRetained(context).toOpaque())
        
        let cCallback: CProgressCallback = { (sent, total, userData) -> Int32 in
            guard let userData = userData else { return 0 }
            let ctx = Unmanaged<MTPProgressContext>.fromOpaque(userData).takeUnretainedValue()
            return Int32(ctx.closure(sent, total))
        }
        
        let success = mtp_upload_file(localURL.path, filename, parentID, storageID, cCallback, contextPtr)
        
        Unmanaged<MTPProgressContext>.fromOpaque(contextPtr).release()
        
        if !success {
            throw DeviceServiceError.writeFailed("MTP: Upload of '\(filename)' failed")
        }
        
        // Return a temporary descriptor since MTP doesn't return the full struct instantly.
        // We will fetch real ID during directory refresh.
        let parentPath = parentNode?.fullPath ?? ""
        let fullPath = parentPath.hasSuffix("/") ? "\(parentPath)\(filename)" : "\(parentPath)/\(filename)"
        return DeviceNode(
            id: "temp_uploaded_\(UUID().uuidString)",
            name: filename,
            fullPath: fullPath,
            parentID: parentNode?.id,
            size: Int64((try? FileManager.default.attributesOfItem(atPath: localURL.path)[.size] as? UInt64) ?? 0),
            modificationDate: Date(),
            isDirectory: false
        )
    }
    
    public func deleteObject(node: DeviceNode) async throws {
        guard let objectID = UInt32(node.id) else {
            throw DeviceServiceError.fileNotFound
        }
        let success = mtp_delete_object(objectID)
        if !success {
            throw DeviceServiceError.commandFailed("MTP: Failed to delete object ID \(objectID)")
        }
    }
    
    public func createFolder(name: String, parentNode: DeviceNode?, storageID: UInt32) async throws -> DeviceNode {
        let parentID: UInt32 = parentNode != nil ? (UInt32(parentNode!.id) ?? 0xffffffff) : 0xffffffff
        let folderID = mtp_create_folder(name, parentID, storageID)
        guard folderID != 0 else {
            throw DeviceServiceError.writeFailed("MTP: Failed to create folder '\(name)'")
        }
        
        let parentPath = parentNode?.fullPath ?? ""
        let fullPath = parentPath.hasSuffix("/") ? "\(parentPath)\(name)" : "\(parentPath)/\(name)"
        return DeviceNode(
            id: String(folderID),
            name: name,
            fullPath: fullPath,
            parentID: parentNode?.id,
            size: 0,
            modificationDate: Date(),
            isDirectory: true
        )
    }
    
    public func renameObject(node: DeviceNode, newName: String) async throws -> DeviceNode {
        guard let objectID = UInt32(node.id) else {
            throw DeviceServiceError.fileNotFound
        }
        let success = mtp_rename_object(objectID, newName)
        if !success {
            throw DeviceServiceError.writeFailed("MTP: Failed to rename object ID \(objectID)")
        }
        
        let parentPath = URL(fileURLWithPath: node.fullPath).deletingLastPathComponent().path
        let fullPath = parentPath.hasSuffix("/") ? "\(parentPath)\(newName)" : "\(parentPath)/\(newName)"
        return DeviceNode(
            id: node.id,
            name: newName,
            fullPath: fullPath,
            parentID: node.parentID,
            size: node.size,
            modificationDate: Date(),
            isDirectory: node.isDirectory
        )
    }
}
