// src/Views/SidebarView.swift
import SwiftUI

public struct SidebarView: View {
    @ObservedObject var appState: AppState
    
    public init(appState: AppState) {
        self.appState = appState
    }
    
    public var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            // Devices Section
            VStack(alignment: .leading, spacing: 5) {
                Text("DEVICES")
                    .font(.caption2)
                    .fontWeight(.bold)
                    .foregroundColor(.secondary)
                    .padding(.horizontal, 10)
                
                ForEach(appState.connectionManager.connectedDevices) { dev in
                    Button(action: {
                        Task {
                            await appState.connectionManager.selectDevice(dev)
                        }
                    }) {
                        HStack(spacing: 8) {
                            Image(systemName: iconForTransport(dev.transport))
                                .font(.body)
                                .foregroundColor(appState.connectionManager.selectedDevice?.id == dev.id ? .accentColor : .primary)
                            
                            VStack(alignment: .leading, spacing: 1) {
                                Text(dev.displayName)
                                    .font(.body)
                                    .fontWeight(appState.connectionManager.selectedDevice?.id == dev.id ? .semibold : .regular)
                                    .foregroundColor(appState.connectionManager.selectedDevice?.id == dev.id ? .accentColor : .primary)
                                    .lineLimit(1)
                                Text(dev.transport.rawValue.uppercased())
                                    .font(.system(size: 9))
                                    .foregroundColor(.secondary)
                            }
                            Spacer()
                            
                            if appState.connectionManager.selectedDevice?.id == dev.id {
                                Circle()
                                    .fill(Color.green)
                                    .frame(width: 6, height: 6)
                            }
                        }
                        .padding(.vertical, 6)
                        .padding(.horizontal, 10)
                        .background(
                            RoundedRectangle(cornerRadius: 6)
                                .fill(appState.connectionManager.selectedDevice?.id == dev.id ? Color.accentColor.opacity(0.12) : Color.clear)
                        )
                    }
                    .buttonStyle(.plain)
                }
                
                if appState.connectionManager.connectedDevices.isEmpty {
                    Text("No connected devices")
                        .font(.body)
                        .foregroundColor(.secondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                }
            }
            
            // Storage Volumes Section
            if !appState.storages.isEmpty {
                VStack(alignment: .leading, spacing: 5) {
                    Text("STORAGE VOLUMES")
                        .font(.caption2)
                        .fontWeight(.bold)
                        .foregroundColor(.secondary)
                        .padding(.horizontal, 10)
                    
                    ForEach(appState.storages) { s in
                        Button(action: {
                            appState.selectedStorage = s
                        }) {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 8) {
                                    Image(systemName: s.name.contains("SD") ? "sdcard.fill" : "ipad.internaldrive.fill")
                                        .foregroundColor(appState.selectedStorage?.id == s.id ? .accentColor : .secondary)
                                    Text(s.name)
                                        .font(.body)
                                        .fontWeight(appState.selectedStorage?.id == s.id ? .semibold : .regular)
                                        .foregroundColor(appState.selectedStorage?.id == s.id ? .accentColor : .primary)
                                        .lineLimit(1)
                                    Spacer()
                                }
                                
                                // Free Space Meter
                                ProgressView(value: s.usedSpacePercentage)
                                    .progressViewStyle(.linear)
                                    .tint(s.freeSpacePercentage < 0.12 ? .red : .accentColor)
                                
                                HStack {
                                    Text("Free: \(ByteCountFormatter.string(fromByteCount: Int64(s.freeSpace), countStyle: .file))")
                                    Spacer()
                                    Text("Total: \(ByteCountFormatter.string(fromByteCount: Int64(s.maxCapacity), countStyle: .file))")
                                }
                                .font(.system(size: 9))
                                .foregroundColor(.secondary)
                            }
                            .padding(.vertical, 8)
                            .padding(.horizontal, 10)
                            .background(
                                RoundedRectangle(cornerRadius: 6)
                                    .fill(appState.selectedStorage?.id == s.id ? Color.accentColor.opacity(0.08) : Color.clear)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            
            // Bookmarks / Favorites Section
            VStack(alignment: .leading, spacing: 5) {
                Text("BOOKMARKS")
                    .font(.caption2)
                    .fontWeight(.bold)
                    .foregroundColor(.secondary)
                    .padding(.horizontal, 10)
                
                ForEach(appState.favorites.sorted(by: { $0.key < $1.key }), id: \.key) { key, val in
                    Button(action: {
                        appState.navigateToId(key)
                    }) {
                        HStack(spacing: 10) {
                            Image(systemName: "star.fill")
                                .foregroundColor(.yellow)
                            Text(val)
                                .font(.body)
                            Spacer()
                        }
                        .padding(.vertical, 6)
                        .padding(.horizontal, 10)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(SidebarRowStyle())
                }
            }
            
            // Recent Locations Section
            if !appState.recents.isEmpty {
                VStack(alignment: .leading, spacing: 5) {
                    Text("RECENTS")
                        .font(.caption2)
                        .fontWeight(.bold)
                        .foregroundColor(.secondary)
                        .padding(.horizontal, 10)
                    
                    ForEach(appState.recents) { rec in
                        Button(action: {
                            appState.navigateToId(rec.pathId)
                        }) {
                            HStack(spacing: 10) {
                                Image(systemName: "clock.arrow.2.circlepath")
                                    .foregroundColor(.secondary)
                                Text(rec.name)
                                    .font(.body)
                                    .lineLimit(1)
                                Spacer()
                            }
                            .padding(.vertical, 6)
                            .padding(.horizontal, 10)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(SidebarRowStyle())
                    }
                }
            }
            
            Spacer()
        }
        .padding()
        .frame(width: 200)
    }
    
    private func iconForTransport(_ transport: DeviceTransport) -> String {
        switch transport {
        case .adb: return "command"
        case .mtp: return "usb.and.pc"
        case .mock: return "laptopcomputer"
        }
    }
}

struct SidebarRowStyle: ButtonStyle {
    @State private var isHovering = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(isHovering ? Color.secondary.opacity(0.08) : Color.clear)
            .cornerRadius(6)
            .onHover { hover in
                isHovering = hover
            }
    }
}
