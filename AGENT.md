# Agent Development Guide (AGENT.md)

Welcome, fellow Agent. This guide outlines the development constraints, compilation patterns, and code safety guardrails for the **AndroidTransfer** codebase. 

---

## 1. Project Build Pipeline (No `.xcodeproj`)

This project does **not** use Xcode project structures (`.xcodeproj` or `.xcworkspace`) or Swift Package Manager (SPM) manifests. It is orchestrated directly via CLI tools:

- **Compilation**: The compiler driver runs via [Makefile](Makefile) using standard `swiftc` and `clang`.
  - Do **not** run `xcodebuild` or try to resolve packages using SPM.
  - Adding a file to `src/` automatically includes it in the Swift compilation list (via `find src -name "*.swift"` inside the Makefile).
- **Linking**: System libraries (`libmtp` and `libusb`) are linked dynamically from Homebrew paths (`/opt/homebrew/lib` or `/usr/local/lib`).
- **Resource Bundling**: Non-code assets (e.g. `AppIcon.icns`) must be copied explicitly in the `Makefile` into the target bundle directory: `build/AndroidTransfer.app/Contents/Resources/`.
- **Process Management**: The app runs as a macOS menu bar agent (`LSUIElement = true` inside `Info.plist`).
  - To terminate the active application instance before building, run: `killall AndroidTransfer || true`.

---

## 2. Core Service Abstraction & Transports

Operations on connected Android devices are managed via the [DeviceServiceProtocol](src/Services/DeviceService.swift):

1. **MTPService**: Calls the native C wrapper `MTPManager.c` compiled object. It handles the raw MTP session pointers.
2. **ADBService**: Spawns ADB CLI commands as background shell tasks, parses output tokenizers, and feeds standard streams.
3. **MockDeviceService**: A local simulator that replicates Android folder structures and outputs dynamically generated NSImage assets to mimic real operations.

### Key Rule for Node Abstractions
* **`DeviceNode`** represents folders and files. 
  - For **MTP**, `id` represents the 32-bit integer Object ID.
  - For **ADB** and **Mock**, `id` represents the absolute path (e.g. `/storage/emulated/0/DCIM`).
  - Always write methods in your views and coordinators that consume the generalized `DeviceNode` rather than assuming paths or IDs.

---

## 3. Critical Code Guardrails & Known Quirks

Keep these constraints in mind to prevent regressions:

### A. ADB Polling Frequency (USB Bandwidth Starvation)
* **The Quirk**: Polling remote file sizes via `adb shell stat` in a tight loop (<500ms) will flood the USB bus and CPU, causing connections to drop.
* **The Rule**: In [ADBService.swift](src/Services/ADBService.swift), keep the `uploadFile` polling sleep at `1.0s` (`1_000_000_000` nanoseconds) and `downloadFile` at `500ms`. Do not decrease these values.

### B. Swift Runtime Demangling Bug (App Crashes)
* **The Quirk**: Calling `error.localizedDescription` on custom Swift Error types (like `DeviceServiceError`) causes a metadata demangling lookup inside the Swift compiler runtime which fails and throws a `SIGTRAP` crash, closing the application.
* **The Rule**: Every custom error type must:
  1. Conform to `CustomStringConvertible`.
  2. Implement `public var description: String` explicitly.
  3. Implement `public var localizedDescription: String` directly to override the default compiler bridging behavior.
  * *Example:*
    ```swift
    public enum MyError: Error, CustomStringConvertible {
        public var description: String { "Formatted Msg" }
        public var localizedDescription: String { description }
    }
    ```

### C. Native C-Bridge Thread Safety
* **The Quirk**: `libmtp` is not thread-safe. Initiating simultaneous operations on `active_device` will cause lockups.
* **The Rule**: The [TransferManager](src/Managers/TransferManager.swift) is implemented as a Swift `actor` to isolate write/read access. Ensure any new service interactions with the native MTP library are serialized or dispatched securely.

---

## 4. UI Interaction & State Coordination

- **MainActor State**: [AppState.swift](src/AppState.swift) is decorated with `@MainActor`. Ensure all updates to published properties (`currentFiles`, `isLoadingFiles`, `transfers`) originate from the main thread.
- **Demo Mode**: The interface includes a Demo/Mock Mode toggle in the menu bar. Use this during offline tests or UI adjustments to verify interactions with the virtual device catalog without plugging in physical hardware.
