// src/Services/MockDeviceService.swift
import Foundation
import AppKit

public class MockDeviceService: DeviceServiceProtocol {
    public let device: ConnectedDevice
    private var virtualNodes: [DeviceNode] = []
    
    public init(device: ConnectedDevice) {
        self.device = device
        setupDefaultMockFilesystem()
    }
    
    private func setupDefaultMockFilesystem() {
        let date = Date()
        
        // Root folders (Parent ID is nil)
        virtualNodes = [
            DeviceNode(id: "root_dcim", name: "DCIM", fullPath: "/storage/emulated/0/DCIM", parentID: nil, size: 0, modificationDate: date, isDirectory: true),
            DeviceNode(id: "root_docs", name: "Documents", fullPath: "/storage/emulated/0/Documents", parentID: nil, size: 0, modificationDate: date, isDirectory: true),
            DeviceNode(id: "root_downloads", name: "Downloads", fullPath: "/storage/emulated/0/Downloads", parentID: nil, size: 0, modificationDate: date, isDirectory: true),
            DeviceNode(id: "root_music", name: "Music", fullPath: "/storage/emulated/0/Music", parentID: nil, size: 0, modificationDate: date, isDirectory: true),
            DeviceNode(id: "root_movies", name: "Movies", fullPath: "/storage/emulated/0/Movies", parentID: nil, size: 0, modificationDate: date, isDirectory: true),
            
            // Subfolders
            DeviceNode(id: "sub_camera", name: "Camera", fullPath: "/storage/emulated/0/DCIM/Camera", parentID: "root_dcim", size: 0, modificationDate: date, isDirectory: true),
            DeviceNode(id: "sub_work", name: "Work", fullPath: "/storage/emulated/0/Documents/Work", parentID: "root_docs", size: 0, modificationDate: date, isDirectory: true),
            
            // Files in Camera
            DeviceNode(id: "file_img1", name: "IMG_20260617_01.jpg", fullPath: "/storage/emulated/0/DCIM/Camera/IMG_20260617_01.jpg", parentID: "sub_camera", size: 2450000, modificationDate: date, isDirectory: false),
            DeviceNode(id: "file_img2", name: "IMG_20260617_02.jpg", fullPath: "/storage/emulated/0/DCIM/Camera/IMG_20260617_02.jpg", parentID: "sub_camera", size: 3120000, modificationDate: date, isDirectory: false),
            DeviceNode(id: "file_img3", name: "IMG_20260617_03.jpg", fullPath: "/storage/emulated/0/DCIM/Camera/IMG_20260617_03.jpg", parentID: "sub_camera", size: 1850000, modificationDate: date, isDirectory: false),
            
            // Files in Documents
            DeviceNode(id: "file_pdf", name: "Project_Proposal.pdf", fullPath: "/storage/emulated/0/Documents/Work/Project_Proposal.pdf", parentID: "sub_work", size: 4500000, modificationDate: date, isDirectory: false),
            DeviceNode(id: "file_sheet", name: "Budget_2026.xlsx", fullPath: "/storage/emulated/0/Documents/Work/Budget_2026.xlsx", parentID: "sub_work", size: 850000, modificationDate: date, isDirectory: false),
            DeviceNode(id: "file_readme", name: "Readme.txt", fullPath: "/storage/emulated/0/Documents/Readme.txt", parentID: "root_docs", size: 350, modificationDate: date, isDirectory: false),
            
            // Files in Downloads
            DeviceNode(id: "file_zip", name: "AndroidTransfer_v3_Release.zip", fullPath: "/storage/emulated/0/Downloads/AndroidTransfer_v3_Release.zip", parentID: "root_downloads", size: 48000000, modificationDate: date, isDirectory: false),
            DeviceNode(id: "file_apk", name: "Termux_0.118.apk", fullPath: "/storage/emulated/0/Downloads/Termux_0.118.apk", parentID: "root_downloads", size: 92000000, modificationDate: date, isDirectory: false),
            
            // Files in Music / Movies
            DeviceNode(id: "file_song", name: "Epic_Chill_Vibes.mp3", fullPath: "/storage/emulated/0/Music/Epic_Chill_Vibes.mp3", parentID: "root_music", size: 7500000, modificationDate: date, isDirectory: false),
            DeviceNode(id: "file_movie", name: "Tokyo_Vlog_4K.mp4", fullPath: "/storage/emulated/0/Movies/Tokyo_Vlog_4K.mp4", parentID: "root_movies", size: 145000000, modificationDate: date, isDirectory: false),
        ]
    }
    
    // MARK: - DeviceServiceProtocol
    
    public func getStorageDevices() async throws -> [MTPStorage] {
        return [
            MTPStorage(id: 0, name: "Internal Storage", maxCapacity: 128_000_000_000, freeSpace: 78_500_000_000, storageDescription: "Internal shared storage"),
            MTPStorage(id: 1, name: "SD Card", maxCapacity: 512_000_000_000, freeSpace: 420_000_000_000, storageDescription: "Samsung EVO Plus SD Card")
        ]
    }
    
    public func listDirectory(storageID: UInt32, parentNode: DeviceNode?) async throws -> [DeviceNode] {
        // Filter nodes by parent ID
        let targetParentID = parentNode?.id
        return virtualNodes.filter { $0.parentID == targetParentID }
    }
    
    public func downloadFile(node: DeviceNode, to localURL: URL, progress: @escaping (UInt64, UInt64) -> Int) async throws {
        // Create actual renderable preview payload locally
        if node.name.hasSuffix(".txt") {
            let mockText = """
            ==================================================
            AndroidTransfer macOS Application (Demo Mode)
            ==================================================
            
            This is a mock text file served from:
            Device: \(device.displayName)
            OS: Android 14 (API 34)
            Transport: \(device.transport.rawValue.uppercased())
            
            File Properties:
            - Name: \(node.name)
            - Path: \(node.fullPath)
            - Size: \(node.size) bytes
            - Date: \(node.modificationDate ?? Date())
            
            You can verify text previews, search files using ⌘K,
            create and delete folders, and test transfers!
            
            Enjoy the smooth, premium interface of AndroidTransfer.
            """
            try? mockText.write(to: localURL, atomically: true, encoding: .utf8)
        } else if node.fileType == .image {
            // Draw a high-quality preview image using AppKit
            let size = NSSize(width: 800, height: 600)
            let img = NSImage(size: size)
            img.lockFocus()
            
            // Draw background gradient
            let startColor = NSColor(red: 34/255, green: 193/255, blue: 195/255, alpha: 1.0)
            let endColor = NSColor(red: 253/255, green: 187/255, blue: 45/255, alpha: 1.0)
            let gradient = NSGradient(starting: startColor, ending: endColor)
            gradient?.draw(in: NSRect(origin: .zero, size: size), angle: 45.0)
            
            // Draw file info text overlay
            let text = "AndroidTransfer Mock Image\nFile: \(node.name)\nDevice: \(device.displayName)\nSize: \(node.size / 1024) KB"
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.boldSystemFont(ofSize: 36),
                .foregroundColor: NSColor.white
            ]
            text.draw(at: NSPoint(x: 50, y: 240), withAttributes: attrs)
            img.unlockFocus()
            
            if let tiff = img.tiffRepresentation,
               let bitmap = NSBitmapImageRep(data: tiff),
               let pngData = bitmap.representation(using: .png, properties: [:]) {
                try? pngData.write(to: localURL)
            }
        } else {
            // Write standard dummy data block
            let size = min(Int(node.size), 1024 * 1024)
            let dummyData = Data(repeating: 0xCC, count: size)
            try? dummyData.write(to: localURL)
        }
        
        // Simulate progress iterations
        let total = UInt64(node.size)
        var sent: UInt64 = 0
        // chunk represents ~500KB per 30ms step (approx 16 MB/s transfer speed)
        let chunk: UInt64 = 500 * 1024
        
        while sent < total {
            try await Task.sleep(nanoseconds: 30_000_000) // 30ms
            sent += chunk
            if sent > total { sent = total }
            
            if progress(sent, total) != 0 {
                try? FileManager.default.removeItem(at: localURL)
                throw DeviceServiceError.transferCancelled
            }
        }
    }
    
    public func uploadFile(from localURL: URL, filename: String, parentNode: DeviceNode?, storageID: UInt32, progress: @escaping (UInt64, UInt64) -> Int) async throws -> DeviceNode {
        let fileManager = FileManager.default
        let attrs = try fileManager.attributesOfItem(atPath: localURL.path)
        let total = attrs[.size] as? UInt64 ?? 0
        
        // Progress simulation
        var sent: UInt64 = 0
        let chunk: UInt64 = 500 * 1024
        
        while sent < total {
            try await Task.sleep(nanoseconds: 30_000_000)
            sent += chunk
            if sent > total { sent = total }
            
            if progress(sent, total) != 0 {
                throw DeviceServiceError.transferCancelled
            }
        }
        
        // Add to virtual node list
        let parentID = parentNode?.id
        let parentPath = parentNode?.fullPath ?? "/storage/emulated/0"
        let fullPath = parentPath.hasSuffix("/") ? "\(parentPath)\(filename)" : "\(parentPath)/\(filename)"
        let nodeID = "mock_file_\(UUID().uuidString)"
        
        let newNode = DeviceNode(
            id: nodeID,
            name: filename,
            fullPath: fullPath,
            parentID: parentID,
            size: Int64(total),
            modificationDate: Date(),
            isDirectory: false
        )
        
        virtualNodes.append(newNode)
        return newNode
    }
    
    public func deleteObject(node: DeviceNode) async throws {
        // Recursive deletion
        func deleteRecursive(id: String) {
            let children = virtualNodes.filter { $0.parentID == id }
            for child in children {
                deleteRecursive(id: child.id)
            }
            virtualNodes.removeAll { $0.id == id }
        }
        
        deleteRecursive(id: node.id)
    }
    
    public func createFolder(name: String, parentNode: DeviceNode?, storageID: UInt32) async throws -> DeviceNode {
        let parentID = parentNode?.id
        let parentPath = parentNode?.fullPath ?? "/storage/emulated/0"
        let fullPath = parentPath.hasSuffix("/") ? "\(parentPath)\(name)" : "\(parentPath)/\(name)"
        let nodeID = "mock_folder_\(UUID().uuidString)"
        
        let newFolder = DeviceNode(
            id: nodeID,
            name: name,
            fullPath: fullPath,
            parentID: parentID,
            size: 0,
            modificationDate: Date(),
            isDirectory: true
        )
        
        virtualNodes.append(newFolder)
        return newFolder
    }
    
    public func renameObject(node: DeviceNode, newName: String) async throws -> DeviceNode {
        guard let idx = virtualNodes.firstIndex(where: { $0.id == node.id }) else {
            throw DeviceServiceError.fileNotFound
        }
        
        let parentPath = URL(fileURLWithPath: node.fullPath).deletingLastPathComponent().path
        let fullPath = parentPath.hasSuffix("/") ? "\(parentPath)\(newName)" : "\(parentPath)/\(newName)"
        
        let updatedNode = DeviceNode(
            id: node.id,
            name: newName,
            fullPath: fullPath,
            parentID: node.parentID,
            size: node.size,
            modificationDate: Date(),
            isDirectory: node.isDirectory
        )
        
        virtualNodes[idx] = updatedNode
        
        // Also update paths of children recursively if it was a directory
        if node.isDirectory {
            updateChildrenPaths(parentID: node.id, oldParentPath: node.fullPath, newParentPath: fullPath)
        }
        
        return updatedNode
    }
    
    private func updateChildrenPaths(parentID: String, oldParentPath: String, newParentPath: String) {
        for i in 0..<virtualNodes.count {
            if virtualNodes[i].parentID == parentID {
                let node = virtualNodes[i]
                let relativePath = node.fullPath.replacingOccurrences(of: oldParentPath, with: "")
                let cleanRel = relativePath.hasPrefix("/") ? String(relativePath.dropFirst()) : relativePath
                let newPath = newParentPath.hasSuffix("/") ? "\(newParentPath)\(cleanRel)" : "\(newParentPath)/\(cleanRel)"
                
                virtualNodes[i] = DeviceNode(
                    id: node.id,
                    name: node.name,
                    fullPath: newPath,
                    parentID: node.parentID,
                    size: node.size,
                    modificationDate: node.modificationDate,
                    isDirectory: node.isDirectory
                )
                
                if node.isDirectory {
                    updateChildrenPaths(parentID: node.id, oldParentPath: node.fullPath, newParentPath: newPath)
                }
            }
        }
    }
}
