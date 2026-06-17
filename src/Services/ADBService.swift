// src/Services/ADBService.swift
import Foundation

public class ADBService: DeviceServiceProtocol {
    public let device: ConnectedDevice
    private let adbPath: String
    
    public init(device: ConnectedDevice, adbPath: String) {
        self.device = device
        self.adbPath = adbPath
    }
    
    public static func findADB() -> String? {
        let paths = [
            "/opt/homebrew/bin/adb",
            "/usr/local/bin/adb",
            "\(NSHomeDirectory())/Library/Android/sdk/platform-tools/adb"
        ]
        for path in paths {
            if FileManager.default.fileExists(atPath: path) {
                return path
            }
        }
        return nil
    }
    
    private func runCommand(_ args: [String]) async throws -> String {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: adbPath)
        // Add device serial argument to direct command to this specific device
        task.arguments = ["-s", device.id] + args
        
        let outPipe = Pipe()
        let errPipe = Pipe()
        task.standardOutput = outPipe
        task.standardError = errPipe
        
        try task.run()
        task.waitUntilExit()
        
        let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
        let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
        
        if task.terminationStatus != 0 {
            let errorMsg = String(data: errData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "Unknown error"
            throw DeviceServiceError.commandFailed("adb exit \(task.terminationStatus): \(errorMsg)")
        }
        
        return String(data: outData, encoding: .utf8) ?? ""
    }
    
    // MARK: - DeviceServiceProtocol
    
    public func getStorageDevices() async throws -> [MTPStorage] {
        // Run df to find external storages, or list /storage
        // Typically, /storage/emulated/0 is internal.
        // Let's run `adb shell ls /storage` to see what storage devices are mounted.
        let storageListOutput = try await runCommand(["shell", "ls", "-1", "/storage"])
        let lines = storageListOutput.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        
        var storages: [MTPStorage] = []
        
        // Always include Internal Storage representing /storage/emulated/0
        // We fetch its capacity details via df /storage/emulated/0
        let (intMax, intFree) = try await getDiskSpace("/storage/emulated/0")
        storages.append(MTPStorage(
            id: 0,
            name: "Internal Storage",
            maxCapacity: intMax,
            freeSpace: intFree,
            storageDescription: "Internal shared storage"
        ))
        
        // Look for external SD Cards (directories inside /storage other than emulated, self, usbotg)
        var sdCardId: UInt32 = 1
        for name in lines {
            if name != "emulated" && name != "self" && name != "usbotg" && name != "knox-emulated" {
                let fullPath = "/storage/\(name)"
                if let (max, free) = try? await getDiskSpace(fullPath), max > 0 {
                    storages.append(MTPStorage(
                        id: sdCardId,
                        name: "SD Card (\(name))",
                        maxCapacity: max,
                        freeSpace: free,
                        storageDescription: "External SD Card storage"
                    ))
                    sdCardId += 1
                }
            }
        }
        
        return storages;
    }
    
    private func getDiskSpace(_ path: String) async throws -> (UInt64, UInt64) {
        // Run df <path>
        // Output looks like:
        // Filesystem     1K-blocks     Used Available Use% Mounted on
        // /dev/block/xyz  60000000 20000000  40000000  34% /storage/emulated/0
        let dfOutput = try await runCommand(["shell", "df", path])
        let lines = dfOutput.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard lines.count >= 2 else { return (0, 0) }
        
        // Find the line that lists metrics
        for line in lines.dropFirst() {
            let tokens = line.components(separatedBy: .whitespaces).filter { !$0.isEmpty }
            if tokens.count >= 4 {
                // block size is usually 1K, but toybox df prints in bytes or blocks.
                // Modern Android df displays in 1K blocks (or bytes depending on version).
                // Let's analyze if column 1 contains capacity numbers.
                let capacityBlocks = UInt64(tokens[1]) ?? 0
                let freeBlocks = UInt64(tokens[3]) ?? 0
                // Convert 1K blocks to bytes
                return (capacityBlocks * 1024, freeBlocks * 1024)
            }
        }
        return (0, 0)
    }
    
    public func listDirectory(storageID: UInt32, parentNode: DeviceNode?) async throws -> [DeviceNode] {
        let targetPath: String
        if let parent = parentNode {
            targetPath = parent.fullPath
        } else {
            // Root path for ADB
            if storageID == 0 {
                targetPath = "/storage/emulated/0"
            } else {
                // Find SD card path
                let storages = try await getStorageDevices()
                if let matching = storages.first(where: { $0.id == storageID }), matching.name.contains("SD Card") {
                    // Extract SD card folder name from "SD Card (name)"
                    if let start = matching.name.firstIndex(of: "("), let end = matching.name.firstIndex(of: ")") {
                        let sdName = matching.name[matching.name.index(after: start)..<end]
                        targetPath = "/storage/\(sdName)"
                    } else {
                        targetPath = "/storage/emulated/0"
                    }
                } else {
                    targetPath = "/storage/emulated/0"
                }
            }
        }
        
        let output = try await runCommand(["shell", "ls", "-la", targetPath])
        let lines = output.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        
        var nodes: [DeviceNode] = []
        for line in lines {
            if let node = parseLSLine(line, parentPath: targetPath) {
                nodes.append(node)
            }
        }
        
        return nodes
    }
    
    private func parseLSLine(_ line: String, parentPath: String) -> DeviceNode? {
        let tokens = line.components(separatedBy: .whitespaces).filter { !$0.isEmpty }
        guard tokens.count >= 7 else { return nil }
        
        let perms = tokens[0]
        let isDir = perms.hasPrefix("d") || perms.hasPrefix("l") // treat symlinks as folders/files accordingly
        
        // Find date/time pattern (YYYY-MM-DD and HH:MM)
        var dateIdx = -1
        for i in 0..<(tokens.count - 1) {
            if tokens[i].contains("-") && tokens[i].count == 10 && tokens[i+1].contains(":") && tokens[i+1].count == 5 {
                dateIdx = i
                break
            }
        }
        
        guard dateIdx > 0 else { return nil }
        
        let sizeString = tokens[dateIdx - 1]
        let size = Int64(sizeString) ?? 0
        
        let dateString = tokens[dateIdx]
        let timeString = tokens[dateIdx + 1]
        
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        let modDate = formatter.date(from: "\(dateString) \(timeString)")
        
        // Filename re-join
        let nameTokens = tokens[(dateIdx + 2)...]
        let name = nameTokens.joined(separator: " ")
        
        if name == "." || name == ".." { return nil }
        
        // For symlinks, format is sometimes "name -> link"
        var cleanName = name
        if perms.hasPrefix("l"), let arrowIndex = name.range(of: " -> ") {
            cleanName = String(name[..<arrowIndex.lowerBound])
        }
        
        cleanName = cleanName.hasSuffix("/") ? String(cleanName.dropLast()) : cleanName
        let nodePath = parentPath.hasSuffix("/") ? "\(parentPath)\(cleanName)" : "\(parentPath)/\(cleanName)"
        
        return DeviceNode(
            id: nodePath,
            name: cleanName,
            fullPath: nodePath,
            parentID: parentPath,
            size: size,
            modificationDate: modDate,
            isDirectory: isDir
        )
    }
    
    public func downloadFile(node: DeviceNode, to localURL: URL, progress: @escaping (UInt64, UInt64) -> Int) async throws {
        // Start adb pull in the background
        let task = Process()
        task.executableURL = URL(fileURLWithPath: adbPath)
        task.arguments = ["-s", device.id, "pull", node.fullPath, localURL.path]
        
        let outPipe = Pipe()
        task.standardOutput = outPipe
        task.standardError = outPipe
        
        try task.run()
        
        // Poll local file size in a background loop to report progress
        let fileManager = FileManager.default
        let totalBytes = UInt64(node.size)
        var cancelled = false
        
        while task.isRunning {
            try await Task.sleep(nanoseconds: 500_000_000) // 500ms
            
            if fileManager.fileExists(atPath: localURL.path) {
                if let attrs = try? fileManager.attributesOfItem(atPath: localURL.path),
                   let currentSize = attrs[.size] as? UInt64 {
                    if progress(currentSize, totalBytes) != 0 {
                        // User cancelled! Kill task
                        task.terminate()
                        cancelled = true
                        break
                    }
                }
            }
        }
        
        if cancelled {
            // Clean up partial local file
            try? fileManager.removeItem(at: localURL)
            throw DeviceServiceError.transferCancelled
        }
        
        if task.terminationStatus != 0 {
            throw DeviceServiceError.readFailed("adb pull completed with error \(task.terminationStatus)")
        }
        
        // Report final progress
        _ = progress(totalBytes, totalBytes)
    }
    
    public func uploadFile(from localURL: URL, filename: String, parentNode: DeviceNode?, storageID: UInt32, progress: @escaping (UInt64, UInt64) -> Int) async throws -> DeviceNode {
        // Resolve parent path
        let parentPath: String
        if let parent = parentNode {
            parentPath = parent.fullPath
        } else if storageID == 0 {
            parentPath = "/storage/emulated/0"
        } else {
            // Get SD card path
            let storages = try await getStorageDevices()
            if let matching = storages.first(where: { $0.id == storageID }), matching.name.contains("SD Card") {
                if let start = matching.name.firstIndex(of: "("), let end = matching.name.firstIndex(of: ")") {
                    let sdName = matching.name[matching.name.index(after: start)..<end]
                    parentPath = "/storage/\(sdName)"
                } else {
                    parentPath = "/storage/emulated/0"
                }
            } else {
                parentPath = "/storage/emulated/0"
            }
        }
        
        let destinationPath = parentPath.hasSuffix("/") ? "\(parentPath)\(filename)" : "\(parentPath)/\(filename)"
        let attrs = try FileManager.default.attributesOfItem(atPath: localURL.path)
        let totalBytes = attrs[.size] as? UInt64 ?? 0
        
        // Start adb push
        let task = Process()
        task.executableURL = URL(fileURLWithPath: adbPath)
        task.arguments = ["-s", device.id, "push", localURL.path, destinationPath]
        
        let outPipe = Pipe()
        task.standardOutput = outPipe
        task.standardError = outPipe
        
        try task.run()
        
        var cancelled = false
        while task.isRunning {
            try await Task.sleep(nanoseconds: 1_000_000_000) // 1.0s
            
            // Poll remote file size from Android
            let sizeStr = try? await runCommand(["shell", "stat", "-c", "%s", destinationPath])
            let currentSize = UInt64(sizeStr?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "") ?? 0
            
            if progress(currentSize, totalBytes) != 0 {
                task.terminate()
                cancelled = true
                break
            }
        }
        
        if cancelled {
            // Delete partial remote upload
            _ = try? await runCommand(["shell", "rm", "-f", destinationPath])
            throw DeviceServiceError.transferCancelled
        }
        
        if task.terminationStatus != 0 {
            throw DeviceServiceError.writeFailed("adb push completed with error \(task.terminationStatus)")
        }
        
        // Report final progress
        _ = progress(totalBytes, totalBytes)
        
        // Return new DeviceNode details
        return DeviceNode(
            id: destinationPath,
            name: filename,
            fullPath: destinationPath,
            parentID: parentPath,
            size: Int64(totalBytes),
            modificationDate: Date(),
            isDirectory: false
        )
    }
    
    public func deleteObject(node: DeviceNode) async throws {
        _ = try await runCommand(["shell", "rm", "-rf", node.fullPath])
    }
    
    public func createFolder(name: String, parentNode: DeviceNode?, storageID: UInt32) async throws -> DeviceNode {
        let parentPath: String
        if let parent = parentNode {
            parentPath = parent.fullPath
        } else {
            parentPath = "/storage/emulated/0"
        }
        
        let folderPath = parentPath.hasSuffix("/") ? "\(parentPath)\(name)" : "\(parentPath)/\(name)"
        _ = try await runCommand(["shell", "mkdir", "-p", folderPath])
        
        return DeviceNode(
            id: folderPath,
            name: name,
            fullPath: folderPath,
            parentID: parentPath,
            size: 0,
            modificationDate: Date(),
            isDirectory: true
        )
    }
    
    public func renameObject(node: DeviceNode, newName: String) async throws -> DeviceNode {
        // Extract parent directory path
        let parentPath = URL(fileURLWithPath: node.fullPath).deletingLastPathComponent().path
        let newPath = parentPath.hasSuffix("/") ? "\(parentPath)\(newName)" : "\(parentPath)/\(newName)"
        
        _ = try await runCommand(["shell", "mv", node.fullPath, newPath])
        
        return DeviceNode(
            id: newPath,
            name: newName,
            fullPath: newPath,
            parentID: parentPath,
            size: node.size,
            modificationDate: Date(),
            isDirectory: node.isDirectory
        )
    }
}
