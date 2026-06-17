// src/AppState.swift
import Foundation
import SwiftUI
import Combine

@MainActor
public class AppState: ObservableObject {
    // Shared managers
    @ObservedObject public var connectionManager = ConnectionManager.shared
    
    // Navigation & Browser State
    @Published public var storages: [MTPStorage] = []
    @Published public var selectedStorage: MTPStorage? = nil {
        didSet {
            currentFolder = nil
            navigationStack = []
            Task {
                await loadFiles()
            }
        }
    }
    @Published public var currentFolder: DeviceNode? = nil {
        didSet {
            if let folder = currentFolder {
                BookmarkManager.shared.addRecentLocation(
                    pathId: folder.id,
                    name: folder.name,
                    fullPath: folder.fullPath
                )
                self.recents = BookmarkManager.shared.getRecentLocations()
            }
        }
    }
    @Published public var navigationStack: [DeviceNode] = []
    @Published public var currentFiles: [DeviceNode] = []
    @Published public var isLoadingFiles = false
    @Published public var searchQuery = ""
    @Published public var viewMode: ViewMode = .grid
    
    public enum ViewMode: String, Codable {
        case grid, list
    }
    
    public var filteredFiles: [DeviceNode] {
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        if query.isEmpty {
            return currentFiles
        }
        return currentFiles.filter { $0.name.localizedCaseInsensitiveContains(query) }
    }
    
    // Bookmarks
    @Published public var favorites: [String: String] = [:]
    @Published public var recents: [BookmarkManager.RecentLocation] = []
    
    // Transfer Queue
    @Published public var transfers: [TransferItem] = []
    @Published public var showTransfersPanel = false
    
    // Selection & Dialog overlays
    @Published public var selectedFile: DeviceNode? = nil
    @Published public var previewNode: DeviceNode? = nil
    @Published public var showCommandPalette = false
    
    private var cancellables = Set<AnyCancellable>()
    
    public init() {
        self.favorites = BookmarkManager.shared.getFavorites()
        self.recents = BookmarkManager.shared.getRecentLocations()
        
        // Listen to device selection changes
        connectionManager.$selectedDevice
            .sink { [weak self] _ in
                guard let self = self else { return }
                Task {
                    await self.handleDeviceChange()
                }
            }
            .store(in: &cancellables)
            
        // Subscribe to TransferManager updates
        Task {
            await TransferManager.shared.setUpdateCallback { [weak self] item in
                guard let self = self else { return }
                Task { @MainActor in
                    self.updateTransferItem(item)
                }
            }
        }
    }
    
    public func handleDeviceChange() async {
        guard let service = connectionManager.activeService else {
            self.storages = []
            self.selectedStorage = nil
            self.currentFiles = []
            return
        }
        
        do {
            let list = try await service.getStorageDevices()
            self.storages = list
            self.selectedStorage = list.first
        } catch {
            await LoggingManager.shared.error(component: "AppState", message: "Failed to fetch device storage devices: \(error.localizedDescription)")
            self.storages = []
            self.selectedStorage = nil
        }
    }
    
    public func loadFiles() async {
        guard let service = connectionManager.activeService,
              let storage = selectedStorage else {
            self.currentFiles = []
            return
        }
        
        self.isLoadingFiles = true
        do {
            let files = try await service.listDirectory(storageID: storage.id, parentNode: currentFolder)
            // Sort folders first, then files alphabetically
            self.currentFiles = files.sorted { (a, b) -> Bool in
                if a.isDirectory != b.isDirectory {
                    return a.isDirectory
                }
                return a.name.localizedStandardCompare(b.name) == .orderedAscending
            }
        } catch {
            await LoggingManager.shared.error(component: "AppState", message: "Failed to list directory: \(error.localizedDescription)")
            self.currentFiles = []
        }
        self.isLoadingFiles = false
    }
    
    // MARK: - Navigation Methods
    
    public func navigateTo(folder: DeviceNode) {
        if let current = currentFolder {
            navigationStack.append(current)
        }
        currentFolder = folder
        Task {
            await loadFiles()
        }
    }
    
    public func navigateBack() {
        guard !navigationStack.isEmpty else { return }
        currentFolder = navigationStack.removeLast()
        Task {
            await loadFiles()
        }
    }
    
    public func navigateToRoot() {
        currentFolder = nil
        navigationStack = []
        Task {
            await loadFiles()
        }
    }
    
    public func navigateToId(_ folderId: String) {
        // Find folder recursively or query device service.
        // For standard sidebar favorites / recents:
        if folderId == "DCIM" || folderId == "Download" || folderId == "Documents" || folderId == "Music" {
            // Find in current files or root
            if let matchingNode = currentFiles.first(where: { $0.name.lowercased() == folderId.lowercased() && $0.isDirectory }) {
                navigateTo(folder: matchingNode)
                return
            }
        }
        
        // Fallback: search virtual tree
        // In MTP/ADB, we reconstruct nodes. Let's find if the folder is in the root list
        Task {
            if currentFolder != nil {
                currentFolder = nil
                navigationStack = []
                await loadFiles()
            }
            if let node = currentFiles.first(where: { $0.id == folderId || $0.name.lowercased() == folderId.lowercased() }) {
                navigateTo(folder: node)
            }
        }
    }
    
    // MARK: - File Operations wrapper
    
    public func createFolder(name: String) async {
        guard let service = connectionManager.activeService,
              let storage = selectedStorage else { return }
              
        do {
            _ = try await service.createFolder(name: name, parentNode: currentFolder, storageID: storage.id)
            await LoggingManager.shared.info(component: "AppState", message: "Created folder '\(name)'")
            await loadFiles()
        } catch {
            await LoggingManager.shared.error(component: "AppState", message: "Failed to create folder: \(error.localizedDescription)")
        }
    }
    
    public func deleteNode(_ node: DeviceNode) async {
        guard let service = connectionManager.activeService else { return }
        do {
            try await service.deleteObject(node: node)
            await LoggingManager.shared.info(component: "AppState", message: "Deleted file/folder '\(node.name)'")
            if selectedFile?.id == node.id {
                selectedFile = nil
            }
            await loadFiles()
        } catch {
            await LoggingManager.shared.error(component: "AppState", message: "Failed to delete item: \(error.localizedDescription)")
        }
    }
    
    public func renameNode(_ node: DeviceNode, to newName: String) async {
        guard let service = connectionManager.activeService else { return }
        do {
            let updated = try await service.renameObject(node: node, newName: newName)
            await LoggingManager.shared.info(component: "AppState", message: "Renamed '\(node.name)' to '\(newName)'")
            if selectedFile?.id == node.id {
                selectedFile = updated
            }
            await loadFiles()
        } catch {
            await LoggingManager.shared.error(component: "AppState", message: "Failed to rename item: \(error.localizedDescription)")
        }
    }
    
    // MARK: - Bookmark wrappers
    
    public func toggleFavorite(node: DeviceNode) {
        if BookmarkManager.shared.isFavorite(id: node.id) {
            BookmarkManager.shared.removeFavorite(id: node.id)
        } else {
            BookmarkManager.shared.addFavorite(id: node.id, name: node.name)
        }
        self.favorites = BookmarkManager.shared.getFavorites()
    }
    
    public func isFavorite(id: String) -> Bool {
        return BookmarkManager.shared.isFavorite(id: id)
    }
    
    // MARK: - Queue update receiver
    
    private func updateTransferItem(_ item: TransferItem) {
        if let idx = transfers.firstIndex(where: { $0.id == item.id }) {
            transfers[idx] = item
        } else {
            transfers.append(item)
        }
        
        // Auto-show panel on active transfer
        if item.state == .running && !showTransfersPanel {
            showTransfersPanel = true
        }
    }
    
    public func startUpload(localURLs: [URL]) {
        guard let service = connectionManager.activeService,
              let storage = selectedStorage else { return }
              
        for url in localURLs {
            Task {
                await TransferManager.shared.queueUpload(
                    localURL: url,
                    filename: url.lastPathComponent,
                    parentNode: currentFolder,
                    storageID: storage.id,
                    deviceService: service
                )
            }
        }
    }
    
    public func startDownload(nodes: [DeviceNode], to localDirURL: URL) {
        guard let service = connectionManager.activeService else { return }
        
        for node in nodes {
            let localURL = localDirURL.appendingPathComponent(node.name)
            Task {
                await TransferManager.shared.queueDownload(
                    remoteNode: node,
                    localURL: localURL,
                    deviceService: service
                )
            }
        }
    }
}
