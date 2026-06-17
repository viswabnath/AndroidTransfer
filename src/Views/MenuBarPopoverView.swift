// src/Views/MenuBarPopoverView.swift
import SwiftUI

public struct MenuBarPopoverView: View {
    @ObservedObject var appState: AppState
    var openWindowAction: () -> Void
    
    public init(appState: AppState, openWindowAction: @escaping () -> Void) {
        self.appState = appState
        self.openWindowAction = openWindowAction
    }
    
    public var body: some View {
        VStack(spacing: 0) {
            // Status Header
            HStack {
                Circle()
                    .fill(appState.connectionManager.selectedDevice != nil ? Color.green : Color.red)
                    .frame(width: 8, height: 8)
                
                Text(appState.connectionManager.selectedDevice != nil ? "Connected" : "Disconnected")
                    .font(.subheadline)
                    .fontWeight(.semibold)
                
                Spacer()
                
                Toggle("Demo Mode", isOn: Binding(
                    get: { appState.connectionManager.demoMode },
                    set: { appState.connectionManager.demoMode = $0 }
                ))
                .toggleStyle(.switch)
                .controlSize(.small)
            }
            .padding()
            .background(Color(NSColor.windowBackgroundColor))
            
            Divider()
            
            // Connected Device card
            if let dev = appState.connectionManager.selectedDevice {
                VStack(spacing: 12) {
                    HStack(spacing: 12) {
                        Image(systemName: iconForTransport(dev.transport))
                            .font(.system(size: 32))
                            .foregroundColor(.accentColor)
                        
                        VStack(alignment: .leading, spacing: 2) {
                            Text(dev.displayName)
                                .font(.body)
                                .fontWeight(.bold)
                                .lineLimit(1)
                            Text("Android \(dev.androidVersion ?? "14") (\(dev.transport.rawValue.uppercased()))")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        Spacer()
                    }
                    
                    // Storage Ring Meter
                    if let s = appState.storages.first {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Shared Storage")
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                                Text("\(ByteCountFormatter.string(fromByteCount: Int64(s.freeSpace), countStyle: .file)) free of \(ByteCountFormatter.string(fromByteCount: Int64(s.maxCapacity), countStyle: .file))")
                                    .font(.caption)
                                    .fontWeight(.medium)
                            }
                            Spacer()
                            
                            // Circular gauge meter
                            ZStack {
                                Circle()
                                    .stroke(Color.secondary.opacity(0.15), lineWidth: 4.5)
                                Circle()
                                    .trim(from: 0.0, to: CGFloat(s.usedSpacePercentage))
                                    .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 4.5, lineCap: .round))
                                    .rotationEffect(.degrees(-90))
                            }
                            .frame(width: 28, height: 28)
                        }
                        .padding(8)
                        .background(Color.secondary.opacity(0.04))
                        .cornerRadius(6)
                    }
                }
                .padding()
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "cable.connector.slash")
                        .font(.system(size: 28))
                        .foregroundColor(.secondary)
                    Text("No USB device detected")
                        .font(.body)
                        .fontWeight(.medium)
                        .foregroundColor(.secondary)
                    Text("Plug in your Android device or toggle Demo Mode above to test in-app features.")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                }
                .frame(height: 100)
                .padding()
            }
            
            Divider()
            
            // Actions List
            VStack(spacing: 1) {
                Button(action: {
                    openWindowAction()
                }) {
                    HStack {
                        Image(systemName: "folder.fill")
                            .frame(width: 20)
                        Text("Open File Manager")
                        Spacer()
                        Text("⌘O")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    .padding(.vertical, 6)
                    .padding(.horizontal, 15)
                    .contentShape(Rectangle())
                }
                .buttonStyle(MenuRowStyle())
                .disabled(appState.connectionManager.selectedDevice == nil)
                
                Button(action: {
                    Task {
                        await ConnectionManager.shared.scanDevices()
                    }
                }) {
                    HStack {
                        Image(systemName: "arrow.clockwise")
                            .frame(width: 20)
                        Text("Scan USB Ports")
                        Spacer()
                    }
                    .padding(.vertical, 6)
                    .padding(.horizontal, 15)
                    .contentShape(Rectangle())
                }
                .buttonStyle(MenuRowStyle())
                
                Button(action: {
                    NSApplication.shared.terminate(nil)
                }) {
                    HStack {
                        Image(systemName: "power")
                            .frame(width: 20)
                        Text("Quit AndroidTransfer")
                        Spacer()
                        Text("⌘Q")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    .padding(.vertical, 6)
                    .padding(.horizontal, 15)
                    .contentShape(Rectangle())
                }
                .buttonStyle(MenuRowStyle())
            }
            .padding(.vertical, 3)
            .background(Color(NSColor.controlBackgroundColor))
            
            // Mini Recent Transfers Panel
            if !appState.transfers.isEmpty {
                Divider()
                
                VStack(alignment: .leading, spacing: 4) {
                    Text("ACTIVE / RECENT TRANSFERS")
                        .font(.system(size: 8))
                        .fontWeight(.bold)
                        .foregroundColor(.secondary)
                        .padding(.horizontal, 15)
                        .padding(.top, 8)
                    
                    ScrollView {
                        VStack(spacing: 3) {
                            ForEach(appState.transfers.suffix(3).reversed()) { item in
                                HStack {
                                    Image(systemName: item.isUpload ? "arrow.up.circle.fill" : "arrow.down.circle.fill")
                                        .foregroundColor(item.state == .completed ? .green : (item.state == .failed ? .red : .blue))
                                    
                                    VStack(alignment: .leading, spacing: 0) {
                                        Text(URL(fileURLWithPath: item.remotePath).lastPathComponent)
                                            .font(.caption)
                                            .lineLimit(1)
                                        Text(item.state.rawValue.uppercased())
                                            .font(.system(size: 8))
                                            .foregroundColor(.secondary)
                                    }
                                    Spacer()
                                    
                                    if item.state == .running || item.state == .retrying {
                                        ProgressView(value: item.progress)
                                            .progressViewStyle(.circular)
                                            .controlSize(.small)
                                    }
                                }
                                .padding(.horizontal, 15)
                                .padding(.vertical, 3)
                            }
                        }
                    }
                    .frame(height: 65)
                }
                .background(Color(NSColor.underPageBackgroundColor))
            }
        }
        .frame(width: 280)
        .background(Color(NSColor.underPageBackgroundColor))
    }
    
    private func iconForTransport(_ transport: DeviceTransport) -> String {
        switch transport {
        case .adb: return "command"
        case .mtp: return "usb.and.pc"
        case .mock: return "laptopcomputer"
        }
    }
}

struct MenuRowStyle: ButtonStyle {
    @State private var isHovering = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(isHovering ? Color.secondary.opacity(0.08) : Color.clear)
            .onHover { hover in
                isHovering = hover
            }
    }
}
