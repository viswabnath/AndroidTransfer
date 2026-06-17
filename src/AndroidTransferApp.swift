// src/AndroidTransferApp.swift
import SwiftUI

@main
struct AndroidTransferApp: App {
    @StateObject private var appState = AppState()
    @Environment(\.openWindow) private var openWindow
    
    init() {
        // Start device monitoring services on application launch
        ConnectionManager.shared.start()
    }
    
    var body: some Scene {
        // Menu Bar dropdown popover
        MenuBarExtra {
            MenuBarPopoverView(appState: appState) {
                openWindow(id: "main-window")
                // Activating NSApp pulls the hidden agent window to the absolute foreground
                NSApp.activate(ignoringOtherApps: true)
            }
        } label: {
            Image(systemName: "iphone.and.arrow.forward")
        }
        .menuBarExtraStyle(.window)
        
        // Main Explorer window
        Window("AndroidTransfer File Manager", id: "main-window") {
            MainWindowView(appState: appState)
                .frame(minWidth: 850, minHeight: 520)
        }
        .windowStyle(.titleBar)
    }
}
