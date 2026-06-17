// src/Views/FileListView.swift
import SwiftUI
import UniformTypeIdentifiers

public struct FileListView: View {
    @ObservedObject var appState: AppState
    
    public init(appState: AppState) {
        self.appState = appState
    }
    
    public var body: some View {
        VStack(spacing: 0) {
            // Header columns
            HStack {
                Text("Name")
                    .fontWeight(.medium)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("Size")
                    .fontWeight(.medium)
                    .frame(width: 80, alignment: .trailing)
                Text("Date Modified")
                    .fontWeight(.medium)
                    .frame(width: 140, alignment: .trailing)
            }
            .font(.caption)
            .foregroundColor(.secondary)
            .padding(.horizontal, 20)
            .padding(.vertical, 8)
            .background(Color(NSColor.windowBackgroundColor))
            
            Divider()
            
            List {
                ForEach(appState.filteredFiles) { node in
                    ListRow(node: node, appState: appState)
                        .listRowInsets(EdgeInsets())
                }
            }
            .listStyle(.plain)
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

struct ListRow: View {
    let node: DeviceNode
    @ObservedObject var appState: AppState
    @State private var isHovering = false
    @State private var showRenameSheet = false
    @State private var renameText = ""
    
    var isSelected: Bool {
        appState.selectedFile?.id == node.id
    }
    
    var body: some View {
        HStack {
            // Icon + Title
            HStack(spacing: 10) {
                Image(systemName: iconName())
                    .font(.title3)
                    .foregroundColor(iconColor())
                    .frame(width: 24, height: 24)
                
                Text(node.name)
                    .lineLimit(1)
                    .foregroundColor(isSelected ? .accentColor : .primary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            
            // Size Column
            Text(node.isDirectory ? "--" : ByteCountFormatter.string(fromByteCount: node.size, countStyle: .file))
                .font(.body)
                .foregroundColor(.secondary)
                .frame(width: 80, alignment: .trailing)
            
            // Date Column
            Text(formattedDate(node.modificationDate))
                .font(.body)
                .foregroundColor(.secondary)
                .frame(width: 140, alignment: .trailing)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 6)
        .background(
            Rectangle()
                .fill(isSelected ? Color.accentColor.opacity(0.12) : (isHovering ? Color.secondary.opacity(0.06) : Color.clear))
        )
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
            let tempDir = FileManager.default.temporaryDirectory
            let tempFile = tempDir.appendingPathComponent(node.name)
            if !FileManager.default.fileExists(atPath: tempFile.path) {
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
    
    private func formattedDate(_ date: Date?) -> String {
        guard let d = date else { return "--" }
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .short
        return formatter.string(from: d)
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
