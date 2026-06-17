// src/Views/MainWindowView.swift
import SwiftUI

public struct MainWindowView: View {
    @ObservedObject var appState: AppState
    
    // New folder overlay dialog state
    @State private var showNewFolderDialog = false
    @State private var newFolderName = ""
    
    public init(appState: AppState) {
        self.appState = appState
    }
    
    public var body: some View {
        ZStack {
            // Main App HSplitView Workspace
            HSplitView {
                // Sidebar Selection Panel
                SidebarView(appState: appState)
                    .background(VisualEffectView(material: .sidebar, blendingMode: .behindWindow))
                    .frame(minWidth: 180, idealWidth: 200, maxWidth: 250)
                
                // Browser Content Frame
                VStack(spacing: 0) {
                    // Navigation & Actions Toolbar
                    HStack(spacing: 8) {
                        // Folder history navigation
                        HStack(spacing: 6) {
                            Button(action: {
                                appState.navigateBack()
                            }) {
                                Image(systemName: "chevron.left")
                                    .font(.title3)
                            }
                            .buttonStyle(.plain)
                            .disabled(appState.navigationStack.isEmpty)
                            
                            Button(action: {
                                appState.navigateToRoot()
                            }) {
                                Image(systemName: "house")
                                    .font(.title3)
                            }
                            .buttonStyle(.plain)
                            .disabled(appState.currentFolder == nil)
                        }
                        .padding(.trailing, 8)
                        
                        // Path Breadcrumbs navigation
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 4) {
                                Button(action: {
                                    appState.navigateToRoot()
                                }) {
                                    Text(appState.selectedStorage?.name ?? "Device")
                                        .font(.body)
                                        .foregroundColor(.secondary)
                                }
                                .buttonStyle(.plain)
                                
                                ForEach(appState.navigationStack) { folder in
                                    Text("/")
                                        .font(.body)
                                        .foregroundColor(.secondary)
                                    Button(action: {
                                        if let index = appState.navigationStack.firstIndex(of: folder) {
                                            appState.navigationStack = Array(appState.navigationStack.prefix(index))
                                            appState.currentFolder = folder
                                            Task {
                                                await appState.loadFiles()
                                            }
                                        }
                                    }) {
                                        Text(folder.name)
                                            .font(.body)
                                            .foregroundColor(.secondary)
                                    }
                                    .buttonStyle(.plain)
                                }
                                
                                if let current = appState.currentFolder {
                                    Text("/")
                                        .font(.body)
                                        .foregroundColor(.secondary)
                                    Text(current.name)
                                        .font(.body)
                                        .fontWeight(.semibold)
                                }
                            }
                        }
                        
                        Spacer()
                        
                        // Search bar input
                        HStack(spacing: 4) {
                            Image(systemName: "magnifyingglass")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            TextField("Search...", text: $appState.searchQuery)
                                .textFieldStyle(.plain)
                                .frame(width: 130)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.secondary.opacity(0.1))
                        .cornerRadius(6)
                        
                        // Command Palette (⌘K) trigger
                        Button(action: {
                            appState.showCommandPalette = true
                        }) {
                            HStack(spacing: 3) {
                                Image(systemName: "terminal")
                                Text("⌘K")
                                    .font(.system(size: 9, weight: .semibold))
                                    .padding(.horizontal, 4)
                                    .padding(.vertical, 1)
                                    .background(Color.secondary.opacity(0.18))
                                    .cornerRadius(3)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.accentColor.opacity(0.08))
                            .cornerRadius(6)
                        }
                        .buttonStyle(.plain)
                        .padding(.horizontal, 2)
                        
                        // Grid/List toggle picker
                        Picker("", selection: $appState.viewMode) {
                            Image(systemName: "square.grid.2x2.fill").tag(AppState.ViewMode.grid)
                            Image(systemName: "list.bullet").tag(AppState.ViewMode.list)
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 60)
                        
                        // Transfers sliding drawer trigger
                        Button(action: {
                            withAnimation {
                                appState.showTransfersPanel.toggle()
                            }
                        }) {
                            ZStack {
                                Image(systemName: "arrow.up.and.down.circle")
                                    .font(.title3)
                                
                                let activeCount = appState.transfers.filter {
                                    $0.state == .running || $0.state == .queued || $0.state == .retrying
                                }.count
                                
                                if activeCount > 0 {
                                    Text("\(activeCount)")
                                        .font(.system(size: 8, weight: .bold))
                                        .foregroundColor(.white)
                                        .padding(4)
                                        .background(Color.red)
                                        .clipShape(Circle())
                                        .offset(x: 10, y: -10)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                        .padding(.leading, 6)
                    }
                    .padding()
                    .background(Color(NSColor.windowBackgroundColor))
                    
                    Divider()
                    
                    // Browser content layout split (File list vs Sliding Transfer Drawer)
                    HStack(spacing: 0) {
                        Group {
                            if appState.isLoadingFiles {
                                VStack(spacing: 12) {
                                    ProgressView()
                                        .controlSize(.large)
                                    Text("Syncing files with Android...")
                                        .font(.body)
                                        .foregroundColor(.secondary)
                                }
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                            } else {
                                if appState.viewMode == .grid {
                                    FileGridView(appState: appState)
                                } else {
                                    FileListView(appState: appState)
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        
                        if appState.showTransfersPanel {
                            Divider()
                            TransferPanelView(appState: appState)
                                .transition(.move(edge: .trailing))
                        }
                    }
                }
                .frame(minWidth: 460)
            }
            
            // Dimmed backdrops & overlay elements
            if appState.showCommandPalette {
                Color.black.opacity(0.12)
                    .edgesIgnoringSafeArea(.all)
                    .onTapGesture {
                        appState.showCommandPalette = false
                    }
                
                CommandPalette(appState: appState)
                    .transition(.scale)
            }
            
            if let preview = appState.previewNode {
                Color.black.opacity(0.2)
                    .edgesIgnoringSafeArea(.all)
                
                FilePreviewView(node: preview, appState: appState)
                    .transition(.scale)
            }
            
            if showNewFolderDialog {
                Color.black.opacity(0.15)
                    .edgesIgnoringSafeArea(.all)
                
                VStack(spacing: 15) {
                    Text("Create Folder")
                        .font(.headline)
                    
                    TextField("Folder Name", text: $newFolderName)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 240)
                        .onSubmit {
                            submitNewFolder()
                        }
                    
                    HStack(spacing: 12) {
                        Button("Cancel") {
                            showNewFolderDialog = false
                        }
                        .buttonStyle(.bordered)
                        
                        Button("Create") {
                            submitNewFolder()
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
                .padding()
                .frame(width: 280, height: 140)
                .background(Color(NSColor.underPageBackgroundColor))
                .cornerRadius(12)
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.primary.opacity(0.1), lineWidth: 1)
                )
                .shadow(color: Color.black.opacity(0.15), radius: 10, x: 0, y: 5)
            }
        }
        .onAppear {
            setupNotificationObservers()
        }
        .onDisappear {
            removeNotificationObservers()
        }
    }
    
    private func setupNotificationObservers() {
        NotificationCenter.default.addObserver(
            forName: NSNotification.Name("TriggerNewFolder"),
            object: nil,
            queue: .main
        ) { _ in
            self.newFolderName = ""
            self.showNewFolderDialog = true
        }
        
        NotificationCenter.default.addObserver(
            forName: NSNotification.Name("TriggerExportDiagnostics"),
            object: nil,
            queue: .main
        ) { _ in
            triggerExportDiagnostics()
        }
    }
    
    private func removeNotificationObservers() {
        NotificationCenter.default.removeObserver(self, name: NSNotification.Name("TriggerNewFolder"), object: nil)
        NotificationCenter.default.removeObserver(self, name: NSNotification.Name("TriggerExportDiagnostics"), object: nil)
    }
    
    private func submitNewFolder() {
        showNewFolderDialog = false
        let cleanName = newFolderName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanName.isEmpty {
            Task {
                await appState.createFolder(name: cleanName)
            }
        }
    }
    
    private func triggerExportDiagnostics() {
        let panel = NSSavePanel()
        panel.title = "Save Diagnostics JSON"
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "AndroidTransfer_Diagnostics.json"
        
        if panel.runModal() == .OK, let url = panel.url {
            Task {
                let devCount = appState.connectionManager.connectedDevices.count
                let report = await DiagnosticsManager.shared.generateReport(connectedDevicesCount: devCount)
                do {
                    try DiagnosticsManager.shared.exportReport(payload: report, to: url)
                } catch {
                    print("[MainWindowView] Failed to write diagnostics report: \(error.localizedDescription)")
                }
            }
        }
    }
}
