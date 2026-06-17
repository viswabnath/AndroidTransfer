// src/Managers/LoggingManager.swift
import Foundation

public actor LoggingManager {
    public static let shared = LoggingManager()
    
    private let fileManager = FileManager.default
    private var logFileURL: URL?
    
    private init() {
        guard let appSupportURL = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return
        }
        let logDir = appSupportURL.appendingPathComponent("AndroidTransfer/logs")
        do {
            try fileManager.createDirectory(at: logDir, withIntermediateDirectories: true)
            let fileURL = logDir.appendingPathComponent("app.log")
            if !fileManager.fileExists(atPath: fileURL.path) {
                fileManager.createFile(atPath: fileURL.path, contents: nil)
            }
            self.logFileURL = fileURL
        } catch {
            print("Failed to create log directory: \(error)")
        }
    }
    
    public func log(level: String, component: String, message: String) {
        let timestamp = ISO8601DateFormatter().string(from: Date())
        let logEntry = [
            "timestamp": timestamp,
            "level": level,
            "component": component,
            "message": message
        ]
        
        guard let jsonData = try? JSONSerialization.data(withJSONObject: logEntry, options: []),
              let jsonString = String(data: jsonData, encoding: .utf8) else {
            return
        }
        
        let logLine = jsonString + "\n"
        print("[\(timestamp)] [\(level)] [\(component)] \(message)")
        
        guard let logFileURL = logFileURL else { return }
        
        do {
            let fileHandle = try FileHandle(forWritingTo: logFileURL)
            defer { try? fileHandle.close() }
            fileHandle.seekToEndOfFile()
            if let data = logLine.data(using: .utf8) {
                fileHandle.write(data)
            }
        } catch {
            print("Failed to write to log file: \(error)")
        }
    }
    
    public func info(component: String, message: String) {
        log(level: "INFO", component: component, message: message)
    }
    
    public func warn(component: String, message: String) {
        log(level: "WARN", component: component, message: message)
    }
    
    public func error(component: String, message: String) {
        log(level: "ERROR", component: component, message: message)
    }
    
    public func getRecentLogs(limit: Int = 100) -> [String] {
        guard let logFileURL = logFileURL,
              let content = try? String(contentsOf: logFileURL, encoding: .utf8) else {
            return []
        }
        let lines = content.components(separatedBy: "\n").filter { !$0.isEmpty }
        return Array(lines.suffix(limit))
    }
    
    public func clearLogs() {
        guard let logFileURL = logFileURL else { return }
        try? "".write(to: logFileURL, atomically: true, encoding: .utf8)
    }
}
