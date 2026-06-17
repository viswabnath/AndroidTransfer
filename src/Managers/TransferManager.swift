// src/Managers/TransferManager.swift
import Foundation

public actor TransferManager {
    public static let shared = TransferManager()
    
    private var queue: [TransferItem] = []
    private var activeTasks: [UUID: Task<Void, Never>] = [:]
    
    // Callback to notify AppState (MainActor) of any item changes
    private var onUpdate: (@Sendable (TransferItem) -> Void)?
    
    private init() {}
    
    public func setUpdateCallback(_ callback: @escaping @Sendable (TransferItem) -> Void) {
        self.onUpdate = callback
    }
    
    public func getQueue() -> [TransferItem] {
        return queue
    }
    
    public func clearCompletedAndFailed() {
        queue.removeAll { $0.state == .completed || $0.state == .failed }
    }
    
    private func notifyUpdate(for item: TransferItem) {
        onUpdate?(item)
    }
    
    // MARK: - Queue Operations
    
    public func queueUpload(localURL: URL, filename: String, parentNode: DeviceNode?, storageID: UInt32, deviceService: DeviceServiceProtocol) {
        let fileManager = FileManager.default
        let attrs = try? fileManager.attributesOfItem(atPath: localURL.path)
        let size = attrs?[.size] as? UInt64 ?? 0
        
        let destinationPath = parentNode != nil 
            ? (parentNode!.fullPath.hasSuffix("/") ? "\(parentNode!.fullPath)\(filename)" : "\(parentNode!.fullPath)/\(filename)")
            : "/storage/emulated/0/\(filename)"
            
        let item = TransferItem(
            isUpload: true,
            localURL: localURL,
            remoteNode: nil,
            remotePath: destinationPath,
            storageID: storageID,
            totalBytes: size
        )
        
        queue.append(item)
        notifyUpdate(for: item)
        
        // Auto-run transfer
        runTransfer(itemID: item.id, deviceService: deviceService)
    }
    
    public func queueDownload(remoteNode: DeviceNode, localURL: URL, deviceService: DeviceServiceProtocol) {
        let item = TransferItem(
            isUpload: false,
            localURL: localURL,
            remoteNode: remoteNode,
            remotePath: remoteNode.fullPath,
            storageID: 0, // Storage ID is not critical for download
            totalBytes: UInt64(remoteNode.size)
        )
        
        queue.append(item)
        notifyUpdate(for: item)
        
        runTransfer(itemID: item.id, deviceService: deviceService)
    }
    
    public func cancelTransfer(id: UUID) {
        if let idx = queue.firstIndex(where: { $0.id == id }) {
            queue[idx].state = .failed
            queue[idx].lastError = "Cancelled by user"
            notifyUpdate(for: queue[idx])
        }
        
        if let task = activeTasks[id] {
            task.cancel()
            activeTasks.removeValue(forKey: id)
        }
    }
    
    // MARK: - Executor
    
    private func runTransfer(itemID: UUID, deviceService: DeviceServiceProtocol) {
        guard activeTasks[itemID] == nil else { return }
        
        let task = Task.detached { [weak self] in
            guard let self = self else { return }
            
            var shouldRetry = true
            while shouldRetry {
                // Fetch the transfer details
                guard let item = await self.getQueueItem(itemID), item.state != .completed && item.state != .failed else {
                    break
                }
                
                await self.updateState(itemID: itemID, state: item.retryCount > 0 ? .retrying : .running)
                
                // Track transfer speed calculations
                var lastBytes: UInt64 = 0
                var lastTime = Date()
                
                let progressCallback: (UInt64, UInt64) -> Int = { (sent, total) in
                    let now = Date()
                    let timeDiff = now.timeIntervalSince(lastTime)
                    var speed: Double = 0.0
                    
                    if timeDiff >= 0.5 { // Compute speed every 500ms
                        let bytesDiff = sent - lastBytes
                        speed = Double(bytesDiff) / timeDiff
                        lastBytes = sent
                        lastTime = now
                    }
                    
                    Task { [lastBytes, speed] in
                        await self.updateProgress(
                            itemID: itemID,
                            progress: total > 0 ? Double(sent) / Double(total) : 1.0,
                            bytes: sent,
                            speed: speed > 0 ? speed : Double(lastBytes) // fallback to previous speed if timeDiff < 500ms
                        )
                    }
                    
                    // Return 0 if not cancelled, 1 if cancelled
                    // We check if the task has been cancelled via swift cancellation
                    if Task.isCancelled {
                        return 1
                    }
                    return 0
                }
                
                do {
                    if item.isUpload {
                        // Execute Upload
                        _ = try await deviceService.uploadFile(
                            from: item.localURL,
                            filename: URL(fileURLWithPath: item.remotePath).lastPathComponent,
                            parentNode: item.remoteNode,
                            storageID: item.storageID,
                            progress: progressCallback
                        )
                    } else {
                        // Execute Download
                        guard let remoteNode = item.remoteNode else {
                            throw DeviceServiceError.fileNotFound
                        }
                        try await deviceService.downloadFile(
                            node: remoteNode,
                            to: item.localURL,
                            progress: progressCallback
                        )
                    }
                    
                    // Success!
                    await self.updateState(itemID: itemID, state: .completed)
                    shouldRetry = false
                } catch {
                    // Check for cancel error
                    if Task.isCancelled || (error as? DeviceServiceError) == .transferCancelled {
                        await self.updateState(itemID: itemID, state: .failed, error: "Cancelled by user")
                        shouldRetry = false
                    } else {
                        // Retry logic
                        let currentRetry = item.retryCount
                        if currentRetry < 2 { // 3 total attempts
                            await self.incrementRetryCount(itemID: itemID, error: error.localizedDescription)
                            try? await Task.sleep(nanoseconds: 1_500_000_000) // Sleep 1.5 seconds before retrying
                        } else {
                            // Max retries exceeded
                            await self.updateState(itemID: itemID, state: .failed, error: error.localizedDescription)
                            shouldRetry = false
                        }
                    }
                }
            }
            
            await self.removeActiveTask(itemID)
        }
        
        activeTasks[itemID] = task
    }
    
    // MARK: - Safe Thread Sync Helpers (called inside Task)
    
    private func getQueueItem(_ id: UUID) -> TransferItem? {
        return queue.first { $0.id == id }
    }
    
    private func removeActiveTask(_ id: UUID) {
        activeTasks.removeValue(forKey: id)
    }
    
    private func updateState(itemID: UUID, state: TransferState, error: String? = nil) {
        if let idx = queue.firstIndex(where: { $0.id == itemID }) {
            queue[idx].state = state
            queue[idx].lastError = error
            if state == .failed || state == .completed {
                queue[idx].speedBytesPerSecond = 0
            }
            notifyUpdate(for: queue[idx])
        }
    }
    
    private func updateProgress(itemID: UUID, progress: Double, bytes: UInt64, speed: Double) {
        if let idx = queue.firstIndex(where: { $0.id == itemID }) {
            queue[idx].progress = progress
            queue[idx].bytesTransferred = bytes
            queue[idx].speedBytesPerSecond = speed
            notifyUpdate(for: queue[idx])
        }
    }
    
    private func incrementRetryCount(itemID: UUID, error: String) {
        if let idx = queue.firstIndex(where: { $0.id == itemID }) {
            queue[idx].retryCount += 1
            queue[idx].lastError = "Attempt \(queue[idx].retryCount) failed: \(error)"
            notifyUpdate(for: queue[idx])
        }
    }
}
extension DeviceServiceError: Equatable {
    public static func == (lhs: DeviceServiceError, rhs: DeviceServiceError) -> Bool {
        switch (lhs, rhs) {
        case (.transferCancelled, .transferCancelled): return true
        case (.notConnected, .notConnected): return true
        case (.fileNotFound, .fileNotFound): return true
        case (.unsupportedOperation, .unsupportedOperation): return true
        default: return false
        }
    }
}
