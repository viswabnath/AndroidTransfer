// src/Views/CommandPalette.swift
import SwiftUI

public struct CommandPalette: View {
    @ObservedObject var appState: AppState
    @State private var searchText = ""
    @FocusState private var isFocused: Bool
    
    struct CommandItem: Identifiable {
        let id = UUID()
        let title: String
        let description: String
        let systemImage: String
        let action: () -> Void
    }
    
    public init(appState: AppState) {
        self.appState = appState
    }
    
    public var body: some View {
        VStack(spacing: 0) {
            // Header Search Input
            HStack {
                Image(systemName: "magnifyingglass")
                    .font(.title3)
                    .foregroundColor(.secondary)
                
                TextField("Search files, folders or type a command...", text: $searchText)
                    .textFieldStyle(.plain)
                    .font(.title3)
                    .focused($isFocused)
                    .onSubmit {
                        // Submit first matching command or file
                        let cmds = filteredCommands()
                        let files = filteredFiles()
                        if let firstCmd = cmds.first {
                            firstCmd.action()
                        } else if let firstFile = files.first {
                            appState.showCommandPalette = false
                            if firstFile.isDirectory {
                                appState.navigateTo(folder: firstFile)
                            } else {
                                appState.selectedFile = firstFile
                                appState.previewNode = firstFile
                            }
                        }
                    }
                
                Button(action: {
                    appState.showCommandPalette = false
                }) {
                    Text("ESC")
                        .font(.caption)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.secondary.opacity(0.15))
                        .cornerRadius(4)
                }
                .buttonStyle(.plain)
            }
            .padding()
            .background(Color(NSColor.windowBackgroundColor))
            
            Divider()
            
            // Matches Area
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    let cmdMatches = filteredCommands()
                    let fileMatches = filteredFiles()
                    
                    if !cmdMatches.isEmpty {
                        Text("QUICK COMMANDS")
                            .font(.caption2)
                            .fontWeight(.bold)
                            .foregroundColor(.secondary)
                            .padding(.horizontal)
                            .padding(.top, 8)
                            .padding(.bottom, 2)
                        
                        ForEach(cmdMatches) { cmd in
                            Button(action: cmd.action) {
                                HStack(spacing: 12) {
                                    Image(systemName: cmd.systemImage)
                                        .font(.title3)
                                        .foregroundColor(.accentColor)
                                        .frame(width: 24, height: 24)
                                    
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(cmd.title)
                                            .font(.body)
                                            .fontWeight(.medium)
                                        Text(cmd.description)
                                            .font(.caption)
                                            .foregroundColor(.secondary)
                                    }
                                    Spacer()
                                }
                                .padding(.vertical, 6)
                                .padding(.horizontal)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(CommandPaletteRowStyle())
                        }
                    }
                    
                    if !fileMatches.isEmpty {
                        Text("FILES & FOLDERS")
                            .font(.caption2)
                            .fontWeight(.bold)
                            .foregroundColor(.secondary)
                            .padding(.horizontal)
                            .padding(.top, 8)
                            .padding(.bottom, 2)
                        
                        ForEach(fileMatches) { node in
                            Button(action: {
                                appState.showCommandPalette = false
                                if node.isDirectory {
                                    appState.navigateTo(folder: node)
                                } else {
                                    appState.selectedFile = node
                                    appState.previewNode = node
                                }
                            }) {
                                HStack(spacing: 12) {
                                    Image(systemName: node.isDirectory ? "folder.fill" : "doc.fill")
                                        .font(.title3)
                                        .foregroundColor(node.isDirectory ? .yellow : .blue)
                                        .frame(width: 24, height: 24)
                                    
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(node.name)
                                            .font(.body)
                                            .fontWeight(.medium)
                                        Text(node.fullPath)
                                            .font(.caption2)
                                            .foregroundColor(.secondary)
                                            .lineLimit(1)
                                    }
                                    Spacer()
                                    
                                    if !node.isDirectory {
                                        Text(ByteCountFormatter.string(fromByteCount: node.size, countStyle: .file))
                                            .font(.caption)
                                            .foregroundColor(.secondary)
                                    }
                                }
                                .padding(.vertical, 6)
                                .padding(.horizontal)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(CommandPaletteRowStyle())
                        }
                    }
                    
                    if cmdMatches.isEmpty && fileMatches.isEmpty {
                        VStack(spacing: 8) {
                            Image(systemName: "magnifyingglass.circle")
                                .font(.system(size: 32))
                                .foregroundColor(.secondary)
                            Text("No match for \"\(searchText)\"")
                                .foregroundColor(.secondary)
                        }
                        .frame(maxWidth: .infinity, minHeight: 180)
                    }
                }
            }
            .frame(maxHeight: 280)
        }
        .frame(width: 480)
        .background(Color(NSColor.underPageBackgroundColor))
        .cornerRadius(12)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.primary.opacity(0.15), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.25), radius: 15, x: 0, y: 10)
        .onAppear {
            isFocused = true
        }
    }
    
    private func filteredCommands() -> [CommandItem] {
        let commands = [
            CommandItem(title: "New Folder", description: "Create a new folder in current directory", systemImage: "folder.badge.plus") {
                appState.showCommandPalette = false
                NotificationCenter.default.post(name: NSNotification.Name("TriggerNewFolder"), object: nil)
            },
            CommandItem(title: "Toggle View Layout", description: "Toggle between grid and list views", systemImage: "square.grid.2x2") {
                appState.showCommandPalette = false
                appState.viewMode = appState.viewMode == .grid ? .list : .grid
            },
            CommandItem(title: "Clear Preview Caches", description: "Wipe all downloaded previews to free up space", systemImage: "trash") {
                appState.showCommandPalette = false
                Task {
                    await CacheManager.shared.clearCache()
                    await ThumbnailService.shared.clearThumbnails()
                }
            },
            CommandItem(title: "Export Diagnostics Report", description: "Save application environmental parameters to a JSON report", systemImage: "doc.text.magnifyingglass") {
                appState.showCommandPalette = false
                NotificationCenter.default.post(name: NSNotification.Name("TriggerExportDiagnostics"), object: nil)
            },
            CommandItem(title: "Trigger USB Port Scan", description: "Scan connected devices", systemImage: "arrow.clockwise") {
                appState.showCommandPalette = false
                Task {
                    await ConnectionManager.shared.scanDevices()
                }
            }
        ]
        
        if searchText.isEmpty { return commands }
        return commands.filter {
            $0.title.localizedCaseInsensitiveContains(searchText) ||
            $0.description.localizedCaseInsensitiveContains(searchText)
        }
    }
    
    private func filteredFiles() -> [DeviceNode] {
        if searchText.isEmpty {
            return Array(appState.currentFiles.prefix(6))
        }
        return appState.currentFiles.filter { $0.name.localizedCaseInsensitiveContains(searchText) }
    }
}

// Custom highlight style on hover
struct CommandPaletteRowStyle: ButtonStyle {
    @State private var isHovering = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(isHovering ? Color.accentColor.opacity(0.12) : Color.clear)
            .cornerRadius(6)
            .padding(.horizontal, 6)
            .onHover { hovering in
                isHovering = hovering
            }
    }
}
