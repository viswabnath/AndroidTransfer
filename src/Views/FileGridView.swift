// src/Views/FileGridView.swift
import SwiftUI
import UniformTypeIdentifiers

public struct FileGridView: View {
    @ObservedObject var appState: AppState
    
    private let columns = [
        GridItem(.adaptive(minimum: 100, maximum: 120), spacing: 15)
    ]
    
    public init(appState: AppState) {
        self.appState = appState
    }
    
    public var body: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 15) {
                ForEach(appState.filteredFiles) { node in
                    GridCell(node: node, appState: appState)
                }
            }
            .padding()
        }
        .background(Color(NSColor.controlBackgroundColor))
        .onDrop(of: [UTType.fileURL], isTargeted: nil) { providers in
            var localURLs: [URL] = []
            let group = DispatchGroup()
            
            for provider in providers {
                group.enter()
                _ = provider.loadObject(ofClass: URL.self) { url, _ in
                    if let u = url {
                        localURLs.append(u)
                    }
                    group.leave()
                }
            }
            
            group.notify(queue: .main) {
                if !localURLs.isEmpty {
                    appState.startUpload(localURLs: localURLs)
                }
            }
            return true
        }
    }
}

struct GridCell: View {
    let node: DeviceNode
    @ObservedObject var appState: AppState
    @State private var isHovering = false
    @State private var showRenameSheet = false
    @State private var renameText = ""
    
    var isSelected: Bool {
        appState.selectedFile?.id == node.id
    }
    
    var body: some View {
        VStack(spacing: 8) {
            // Icon / Thumbnail Container
            ZCornerView(node: node, appState: appState)
                .frame(width: 80, height: 80)
                .background(
                    RoundedRectangle(cornerRadius: 10)
                        .fill(isSelected ? Color.accentColor.opacity(0.15) : (isHovering ? Color.secondary.opacity(0.08) : Color.clear))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(isSelected ? Color.accentColor : Color.clear, lineWidth: 1.5)
                )
            
            // Name label
            Text(node.name)
                .font(.subheadline)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .foregroundColor(isSelected ? .accentColor : .primary)
                .frame(width: 95)
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .onHover { hover in
            isHovering = hover
        }
        .onTapGesture {
            appState.selectedFile = node
        }
        .simultaneousGesture(
            TapGesture(count: 2).onEnded {
                if node.isDirectory {
                    appState.navigateTo(folder: node)
                } else {
                    appState.selectedFile = node
                    appState.previewNode = node
                }
            }
        )
        // Drag out support (Finder copy support)
        .onDrag {
            // Write a temporary file for dragging metadata
            let tempDir = FileManager.default.temporaryDirectory
            let tempFile = tempDir.appendingPathComponent(node.name)
            if !FileManager.default.fileExists(atPath: tempFile.path) {
                // Write dummy so drag accepts it
                try? "AndroidTransfer temporary drag item".write(to: tempFile, atomically: true, encoding: .utf8)
            }
            return NSItemProvider(item: tempFile as NSSecureCoding, typeIdentifier: UTType.fileURL.identifier)
        }
        .contextMenu {
            if !node.isDirectory {
                Button("Quick Preview") {
                    appState.selectedFile = node
                    appState.previewNode = node
                }
                Divider()
            }
            
            Button(appState.isFavorite(id: node.id) ? "Remove Favorite" : "Add to Favorites") {
                appState.toggleFavorite(node: node)
            }
            
            Button("Rename...") {
                renameText = node.name
                showRenameSheet = true
            }
            
            Button("Delete") {
                Task {
                    await appState.deleteNode(node)
                }
            }
            .foregroundColor(.red)
            
            if !node.isDirectory {
                Divider()
                Button("Download to Mac...") {
                    let openPanel = NSOpenPanel()
                    openPanel.canChooseFiles = false
                    openPanel.canChooseDirectories = true
                    openPanel.allowsMultipleSelection = false
                    openPanel.title = "Save File"
                    if openPanel.runModal() == .OK, let dir = openPanel.url {
                        appState.startDownload(nodes: [node], to: dir)
                    }
                }
            }
        }
        .sheet(isPresented: $showRenameSheet) {
            VStack(spacing: 16) {
                Text("Rename Item")
                    .font(.headline)
                
                TextField("New Name", text: $renameText)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 260)
                
                HStack(spacing: 12) {
                    Button("Cancel") {
                        showRenameSheet = false
                    }
                    .buttonStyle(.bordered)
                    
                    Button("Rename") {
                        showRenameSheet = false
                        let cleanName = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !cleanName.isEmpty && cleanName != node.name {
                            Task {
                                await appState.renameNode(node, to: cleanName)
                            }
                        }
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
            .padding()
            .frame(width: 300, height: 140)
        }
    }
}

struct ZCornerView: View {
    let node: DeviceNode
    @ObservedObject var appState: AppState
    @State private var thumbnailURL: URL? = nil
    
    var body: some View {
        Group {
            if let thumb = thumbnailURL, let nsImg = NSImage(contentsOf: thumb) {
                Image(nsImage: nsImg)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: 54, height: 54)
                    .cornerRadius(6)
                    .clipped()
            } else {
                Image(systemName: iconName())
                    .font(.system(size: 36))
                    .foregroundColor(iconColor())
            }
        }
        .onAppear {
            loadThumbnail()
        }
    }
    
    private func loadThumbnail() {
        guard node.fileType == .image,
              let service = appState.connectionManager.activeService else { return }
        
        Task {
            if let url = try? await ThumbnailService.shared.getThumbnailURL(for: node, deviceService: service) {
                self.thumbnailURL = url
            }
        }
    }
    
    private func iconName() -> String {
        switch node.fileType {
        case .folder: return "folder.fill"
        case .image: return "photo.fill"
        case .video: return "video.fill"
        case .audio: return "music.note"
        case .document: return "doc.text.fill"
        case .archive: return "doc.zipper"
        default: return "doc.fill"
        }
    }
    
    private func iconColor() -> Color {
        switch node.fileType {
        case .folder: return .yellow
        case .image: return .purple
        case .video: return .red
        case .audio: return .green
        case .document: return .blue
        case .archive: return .orange
        default: return .secondary
        }
    }
}
