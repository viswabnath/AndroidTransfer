// src/Views/FilePreviewView.swift
import SwiftUI

public struct FilePreviewView: View {
    let node: DeviceNode
    @ObservedObject var appState: AppState
    
    @State private var localURL: URL? = nil
    @State private var loadingProgress: Double = 0.0
    @State private var isDownloading = false
    @State private var textContent: String? = nil
    @State private var uiImage: NSImage? = nil
    @State private var errorMessage: String? = nil
    
    public init(node: DeviceNode, appState: AppState) {
        self.node = node
        self.appState = appState
    }
    
    public var body: some View {
        VStack(spacing: 0) {
            // Header details
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(node.name)
                        .font(.headline)
                        .lineLimit(1)
                    Text(node.fullPath)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                Button(action: {
                    appState.previewNode = nil
                }) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title2)
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
            }
            .padding()
            .background(Color(NSColor.windowBackgroundColor))
            
            Divider()
            
            // Content Renderer Area
            Group {
                if isDownloading {
                    VStack(spacing: 16) {
                        ProgressView(value: loadingProgress)
                            .progressViewStyle(.linear)
                            .frame(width: 240)
                        Text("Downloading from Android... \(Int(loadingProgress * 100))%")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let error = errorMessage {
                    VStack(spacing: 16) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 40))
                            .foregroundColor(.red)
                        Text(error)
                            .font(.body)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal)
                        Button("Retry Load") {
                            startLoadingPreview()
                        }
                        .buttonStyle(.bordered)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        if let img = uiImage {
                            Image(nsImage: img)
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .padding()
                                .frame(maxWidth: 500, maxHeight: 340)
                                .shadow(radius: 4)
                        } else if let txt = textContent {
                            Text(txt)
                                .font(.system(.body, design: .monospaced))
                                .padding()
                                .frame(maxWidth: .infinity, alignment: .leading)
                        } else {
                            VStack(spacing: 16) {
                                Image(systemName: fileSystemIconName())
                                    .font(.system(size: 72))
                                    .foregroundColor(.accentColor)
                                
                                Text("In-app preview not available for this format.")
                                    .font(.headline)
                                    .foregroundColor(.secondary)
                                
                                Text(ByteCountFormatter.string(fromByteCount: node.size, countStyle: .file))
                                    .font(.subheadline)
                                    .foregroundColor(.secondary)
                                
                                Button("Open with External Mac App") {
                                    if let url = localURL {
                                        NSWorkspace.shared.open(url)
                                    }
                                }
                                .buttonStyle(.bordered)
                            }
                            .frame(maxWidth: .infinity, minHeight: 320)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .background(Color(NSColor.underPageBackgroundColor))
            
            Divider()
            
            // Bottom Action Footer
            HStack {
                Button(action: {
                    let openPanel = NSOpenPanel()
                    openPanel.canChooseFiles = false
                    openPanel.canChooseDirectories = true
                    openPanel.canCreateDirectories = true
                    openPanel.allowsMultipleSelection = false
                    openPanel.title = "Select Download Directory"
                    
                    if openPanel.runModal() == .OK, let targetDir = openPanel.url {
                        appState.startDownload(nodes: [node], to: targetDir)
                        appState.previewNode = nil
                    }
                }) {
                    HStack {
                        Image(systemName: "arrow.down.doc.fill")
                        Text("Download to Mac...")
                    }
                }
                .buttonStyle(.borderedProminent)
                
                Spacer()
                
                Button("Done") {
                    appState.previewNode = nil
                }
                .buttonStyle(.bordered)
            }
            .padding()
            .background(Color(NSColor.windowBackgroundColor))
        }
        .frame(width: 540, height: 460)
        .background(Color(NSColor.underPageBackgroundColor))
        .cornerRadius(12)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.primary.opacity(0.12), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.2), radius: 10, x: 0, y: 5)
        .onAppear {
            startLoadingPreview()
        }
    }
    
    private func fileSystemIconName() -> String {
        switch node.fileType {
        case .video: return "video.fill"
        case .audio: return "music.note.house.fill"
        case .archive: return "doc.zipper"
        default: return "doc.richtext"
        }
    }
    
    private func startLoadingPreview() {
        guard let service = appState.connectionManager.activeService else {
            errorMessage = "No connected Android device."
            return
        }
        
        isDownloading = true
        errorMessage = nil
        textContent = nil
        uiImage = nil
        loadingProgress = 0.0
        
        Task {
            guard let cacheURL = await CacheManager.shared.getCachedFileURL(forNodeID: node.id, filename: node.name) else {
                errorMessage = "Failed to initialize cache directory."
                isDownloading = false
                return
            }
            self.localURL = cacheURL
            
            do {
                if !FileManager.default.fileExists(atPath: cacheURL.path) {
                    try await service.downloadFile(node: node, to: cacheURL) { sent, total in
                        Task { @MainActor in
                            self.loadingProgress = total > 0 ? Double(sent) / Double(total) : 0.0
                        }
                        return 0
                    }
                }
                
                // Parse data depending on mock/real contents
                if node.fileType == .image {
                    if let img = NSImage(contentsOf: cacheURL) {
                        self.uiImage = img
                    } else {
                        throw DeviceServiceError.readFailed("Invalid image binary data.")
                    }
                } else if node.name.hasSuffix(".txt") || node.name.hasSuffix(".md") || node.name.hasSuffix(".json") || node.name.hasSuffix(".html") || node.name.hasSuffix(".xml") || node.name.hasSuffix(".log") {
                    let content = try String(contentsOf: cacheURL, encoding: .utf8)
                    self.textContent = content
                }
            } catch {
                self.errorMessage = "Download preview failed: \(error.localizedDescription)"
            }
            self.isDownloading = false
        }
    }
}
