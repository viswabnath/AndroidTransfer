// src/Views/TransferPanelView.swift
import SwiftUI

public struct TransferPanelView: View {
    @ObservedObject var appState: AppState
    
    public init(appState: AppState) {
        self.appState = appState
    }
    
    public var body: some View {
        VStack(spacing: 0) {
            // Header Action Pane
            HStack {
                Text("Transfers")
                    .font(.headline)
                Spacer()
                
                Button(action: {
                    Task {
                        await TransferManager.shared.clearCompletedAndFailed()
                        appState.transfers = await TransferManager.shared.getQueue()
                    }
                }) {
                    Text("Clear Finished")
                        .font(.caption)
                        .foregroundColor(.accentColor)
                }
                .buttonStyle(.plain)
                
                Button(action: {
                    appState.showTransfersPanel = false
                }) {
                    Image(systemName: "chevron.right")
                        .font(.body)
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
                .padding(.leading, 8)
            }
            .padding()
            .background(Color(NSColor.windowBackgroundColor))
            
            Divider()
            
            // Queue View
            ScrollView {
                VStack(spacing: 0) {
                    if appState.transfers.isEmpty {
                        VStack(spacing: 12) {
                            Image(systemName: "arrow.up.and.down.circle")
                                .font(.system(size: 32))
                                .foregroundColor(.secondary)
                            Text("No transfers queued")
                                .foregroundColor(.secondary)
                        }
                        .frame(maxWidth: .infinity, minHeight: 250)
                    } else {
                        ForEach(appState.transfers.reversed()) { item in
                            TransferRow(item: item, appState: appState)
                            Divider()
                        }
                    }
                }
            }
        }
        .frame(width: 250)
        .background(VisualEffectView(material: .sidebar, blendingMode: .withinWindow))
    }
}

struct TransferRow: View {
    let item: TransferItem
    @ObservedObject var appState: AppState
    
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Image(systemName: item.isUpload ? "arrow.up.circle.fill" : "arrow.down.circle.fill")
                    .foregroundColor(colorForState(item.state))
                    .font(.title2)
                
                VStack(alignment: .leading, spacing: 1) {
                    Text(URL(fileURLWithPath: item.remotePath).lastPathComponent)
                        .font(.body)
                        .fontWeight(.medium)
                        .lineLimit(1)
                    
                    Text(stateText())
                        .font(.system(size: 9))
                        .foregroundColor(item.state == .failed ? .red : .secondary)
                        .lineLimit(1)
                }
                Spacer()
                
                // Show cancel button if active
                if item.state == .running || item.state == .queued || item.state == .retrying {
                    Button(action: {
                        Task {
                            await TransferManager.shared.cancelTransfer(id: item.id)
                        }
                    }) {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            
            // Progress details
            if item.state == .running || item.state == .retrying {
                ProgressView(value: item.progress)
                    .progressViewStyle(.linear)
                    .tint(item.state == .retrying ? .orange : .accentColor)
                
                HStack {
                    Text("\(ByteCountFormatter.string(fromByteCount: Int64(item.bytesTransferred), countStyle: .file)) of \(ByteCountFormatter.string(fromByteCount: Int64(item.totalBytes), countStyle: .file))")
                    Spacer()
                    Text(formatSpeed(item.speedBytesPerSecond))
                }
                .font(.system(size: 9))
                .foregroundColor(.secondary)
            }
        }
        .padding()
        .background(Color.secondary.opacity(0.01))
    }
    
    private func colorForState(_ state: TransferState) -> Color {
        switch state {
        case .completed: return .green
        case .failed: return .red
        case .running: return .blue
        case .retrying: return .orange
        default: return .secondary
        }
    }
    
    private func stateText() -> String {
        switch item.state {
        case .running: return "Transferring..."
        case .queued: return "Queued"
        case .retrying: return "Retrying (attempt \(item.retryCount)/3)..."
        case .failed: return item.lastError ?? "Failed"
        case .completed: return "Completed"
        default: return ""
        }
    }
    
    private func formatSpeed(_ bytesPerSec: Double) -> String {
        guard bytesPerSec > 0 else { return "0 B/s" }
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        return "\(formatter.string(fromByteCount: Int64(bytesPerSec)))/s"
    }
}
