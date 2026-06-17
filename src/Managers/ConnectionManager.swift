// src/Managers/ConnectionManager.swift
import Foundation

@MainActor
public class ConnectionManager: ObservableObject {
    public static let shared = ConnectionManager()
    
    @Published public var connectedDevices: [ConnectedDevice] = []
    @Published public var selectedDevice: ConnectedDevice? = nil
    @Published public var activeService: DeviceServiceProtocol? = nil
    @Published public var isScanning = false
    @Published public var demoMode = false {
        didSet {
            UserDefaults.standard.set(demoMode, forKey: "com.androidtransfer.demomode")
            Task {
                await scanDevices()
            }
        }
    }
    
    private init() {
        self.demoMode = UserDefaults.standard.bool(forKey: "com.androidtransfer.demomode")
        setupUSBObserver()
    }
    
    private func setupUSBObserver() {
        USBMonitor.shared.onDeviceChange = {
            Task { @MainActor in
                await self.scanDevices()
            }
        }
    }
    
    public func start() {
        USBMonitor.shared.start()
        mtp_init() // Initialize C libmtp library
        Task {
            await scanDevices()
        }
    }
    
    public func stop() {
        USBMonitor.shared.stop()
        mtp_disconnect_device()
    }
    
    public func selectDevice(_ device: ConnectedDevice) async {
        selectedDevice = device
        
        switch device.transport {
        case .adb:
            if let adbPath = ADBService.findADB() {
                activeService = ADBService(device: device, adbPath: adbPath)
                await LoggingManager.shared.info(component: "ConnectionManager", message: "Switched active service to ADB for device \(device.displayName)")
            } else {
                activeService = nil
            }
        case .mtp:
            // Attempt to connect via C MTP wrapper only if not already connected
            let connected = mtp_is_connected() ? true : mtp_connect_device()
            if connected {
                activeService = MTPService(device: device)
                await LoggingManager.shared.info(component: "ConnectionManager", message: "Switched active service to MTP for device \(device.displayName)")
            } else {
                activeService = nil
                await LoggingManager.shared.error(component: "ConnectionManager", message: "Failed to establish MTP connection for device \(device.displayName)")
            }
        case .mock:
            activeService = MockDeviceService(device: device)
            await LoggingManager.shared.info(component: "ConnectionManager", message: "Switched active service to Mock Device for \(device.displayName)")
        }
    }
    
    public func scanDevices() async {
        guard !isScanning else { return }
        isScanning = true
        defer { isScanning = false }
        
        await LoggingManager.shared.info(component: "ConnectionManager", message: "Scanning USB ports for devices...")
        
        if demoMode {
            let mock1 = ConnectedDevice(
                id: "mock_pixel_8",
                name: "Pixel 8",
                manufacturer: "Google",
                androidVersion: "14",
                transport: .mock,
                capabilities: .mockDefault
            )
            let mock2 = ConnectedDevice(
                id: "mock_galaxy_s24",
                name: "Galaxy S24",
                manufacturer: "Samsung",
                androidVersion: "14",
                transport: .mock,
                capabilities: .mockDefault
            )
            
            self.connectedDevices = [mock1, mock2]
            
            // Auto-select if none selected or the previous selection was a real device
            if selectedDevice == nil || selectedDevice?.transport != .mock {
                await selectDevice(mock1)
            }
            return
        }
        
        var foundDevices: [ConnectedDevice] = []
        
        // 1. Scan via ADB first
        if let adbPath = ADBService.findADB() {
            do {
                let devicesOutput = try await runAdbCommand(adbPath: adbPath, args: ["devices"])
                let lines = devicesOutput.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                
                for line in lines {
                    let tokens = line.components(separatedBy: .whitespaces).filter { !$0.isEmpty }
                    if tokens.count == 2 && tokens[1] == "device" {
                        let serial = tokens[0]
                        let model = try await runAdbCommand(adbPath: adbPath, args: ["-s", serial, "shell", "getprop", "ro.product.model"]).trimmingCharacters(in: .whitespacesAndNewlines)
                        let manufacturer = try await runAdbCommand(adbPath: adbPath, args: ["-s", serial, "shell", "getprop", "ro.product.manufacturer"]).trimmingCharacters(in: .whitespacesAndNewlines)
                        let version = try await runAdbCommand(adbPath: adbPath, args: ["-s", serial, "shell", "getprop", "ro.build.version.release"]).trimmingCharacters(in: .whitespacesAndNewlines)
                        
                        let device = ConnectedDevice(
                            id: serial,
                            name: model.isEmpty ? "Android Device" : model,
                            manufacturer: manufacturer.isEmpty ? "Android" : manufacturer.capitalized,
                            androidVersion: version.isEmpty ? nil : version,
                            transport: .adb,
                            capabilities: .adbDefault
                        )
                        foundDevices.append(device)
                    }
                }
            } catch {
                await LoggingManager.shared.warn(component: "ConnectionManager", message: "ADB Scan failed: \(error.localizedDescription)")
            }
        }
        
        // 2. Scan via MTP if no ADB devices are found
        if foundDevices.isEmpty {
            let connected = mtp_connect_device()
            if connected {
                let nameBuf = UnsafeMutablePointer<CChar>.allocate(capacity: Int(MTP_MAX_STR_LEN))
                let modelBuf = UnsafeMutablePointer<CChar>.allocate(capacity: Int(MTP_MAX_STR_LEN))
                let manufacturerBuf = UnsafeMutablePointer<CChar>.allocate(capacity: Int(MTP_MAX_STR_LEN))
                let serialBuf = UnsafeMutablePointer<CChar>.allocate(capacity: Int(MTP_MAX_STR_LEN))
                let versionBuf = UnsafeMutablePointer<CChar>.allocate(capacity: Int(MTP_MAX_STR_LEN))
                
                let ok = mtp_get_device_details(nameBuf, modelBuf, manufacturerBuf, serialBuf, versionBuf)
                
                if ok {
                    let device = ConnectedDevice(
                        id: String(cString: serialBuf),
                        name: String(cString: modelBuf),
                        manufacturer: String(cString: manufacturerBuf),
                        androidVersion: String(cString: versionBuf),
                        transport: .mtp,
                        capabilities: .mtpDefault
                    )
                    foundDevices.append(device)
                }
                
                nameBuf.deallocate()
                modelBuf.deallocate()
                manufacturerBuf.deallocate()
                serialBuf.deallocate()
                versionBuf.deallocate()
            }
        }
        
        self.connectedDevices = foundDevices
        
        // Handle current device selection
        if let current = selectedDevice, foundDevices.contains(where: { $0.id == current.id }) {
            // Keep selection, but let's make sure MTP service re-connects
            if current.transport == .mtp {
                await selectDevice(current)
            }
        } else {
            if let first = foundDevices.first {
                await selectDevice(first)
            } else {
                selectedDevice = nil
                activeService = nil
                mtp_disconnect_device()
            }
        }
    }
    
    private func runAdbCommand(adbPath: String, args: [String]) async throws -> String {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: adbPath)
        task.arguments = args
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = Pipe()
        try task.run()
        task.waitUntilExit()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        return String(data: data, encoding: .utf8) ?? ""
    }
}
