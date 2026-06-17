// src/Managers/DiagnosticsManager.swift
import Foundation

public struct DiagnosticPayload: Codable {
    public let timestamp: Date
    public let macosVersion: String
    public let swiftVersion: String
    public let hasHomebrew: Bool
    public let brewPath: String?
    public let hasLibMtp: Bool
    public let hasLibUsb: Bool
    public let adbPath: String?
    public let adbVersion: String?
    public let connectedDevicesCount: Int
    public let recentLogs: [String]
}

public class DiagnosticsManager {
    public static let shared = DiagnosticsManager()
    
    private init() {}
    
    public func generateReport(connectedDevicesCount: Int) async -> DiagnosticPayload {
        let processInfo = ProcessInfo.processInfo
        let macosVer = processInfo.operatingSystemVersionString
        
        let hasHomebrew = FileManager.default.fileExists(atPath: "/opt/homebrew/bin/brew") || FileManager.default.fileExists(atPath: "/usr/local/bin/brew")
        let brewPath: String? = {
            if FileManager.default.fileExists(atPath: "/opt/homebrew/bin/brew") {
                return "/opt/homebrew"
            } else if FileManager.default.fileExists(atPath: "/usr/local/bin/brew") {
                return "/usr/local"
            }
            return nil
        }()
        
        let hasLibMtp = brewPath != nil && FileManager.default.fileExists(atPath: "\(brewPath!)/lib/libmtp.dylib")
        let hasLibUsb = brewPath != nil && FileManager.default.fileExists(atPath: "\(brewPath!)/lib/libusb-1.0.dylib")
        
        // Find adb
        let (adbPath, adbVer) = checkAdb()
        
        // Read logs
        let recentLogs = await LoggingManager.shared.getRecentLogs(limit: 50)
        
        return DiagnosticPayload(
            timestamp: Date(),
            macosVersion: macosVer,
            swiftVersion: "Swift 6.x",
            hasHomebrew: hasHomebrew,
            brewPath: brewPath,
            hasLibMtp: hasLibMtp,
            hasLibUsb: hasLibUsb,
            adbPath: adbPath,
            adbVersion: adbVer,
            connectedDevicesCount: connectedDevicesCount,
            recentLogs: recentLogs
        )
    }
    
    private func checkAdb() -> (String?, String?) {
        let paths = [
            "/opt/homebrew/bin/adb",
            "/usr/local/bin/adb",
            "\(NSHomeDirectory())/Library/Android/sdk/platform-tools/adb"
        ]
        
        for path in paths {
            if FileManager.default.fileExists(atPath: path) {
                let task = Process()
                task.executableURL = URL(fileURLWithPath: path)
                task.arguments = ["version"]
                let pipe = Pipe()
                task.standardOutput = pipe
                do {
                    try task.run()
                    task.waitUntilExit()
                    let data = pipe.fileHandleForReading.readDataToEndOfFile()
                    if let output = String(data: data, encoding: .utf8) {
                        let ver = output.components(separatedBy: "\n").first ?? "Unknown"
                        return (path, ver)
                    }
                } catch {}
                return (path, "Found, version execution failed")
            }
        }
        return (nil, nil)
    }
    
    public func exportReport(payload: DiagnosticPayload, to url: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .prettyPrinted
        let data = try encoder.encode(payload)
        try data.write(to: url)
    }
}
