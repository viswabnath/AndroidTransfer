# AndroidTransfer

AndroidTransfer is a lightweight, premium macOS menu bar application that lets you browse, manage, and transfer files on connected Android devices directly from your Mac. 

Built using Swift and SwiftUI, it integrates both native MTP (via `libmtp` and a custom C-to-Swift bridge) and ADB shell transports alongside a mock development sandbox.

![AndroidTransfer Interface Preview](docs/preview.png)

## Key Features

- **Menu Bar Utility**: Quick status overview, connected devices list, and storage meters.
- **Unified Explorer Window**: Premium SwiftUI design with Grid/List modes, file search (`⌘K`), image/text previews, sidebar bookmarks, and custom folder management.
- **Multitasking Transfer Queue**: Background transfers with live progress bars, speed tracking, task cancellations, and failure retries.
- **Multi-Protocol Service Engine**:
  - **ADB Transport**: Shell wrapper utilizing active platform tools.
  - **MTP Transport**: Custom native C library (`libmtp` & `libusb`) bindings.
  - **Mock Transport**: Fully simulated offline device environment for UI test and development.
- **USB Hot-plugging**: Real-time attach/detach detection via low-level macOS IOKit notifications.
- **Diagnostics Reporting**: Compiles platform logs, version listings, and USB statuses into JSON exports.

---

## Architecture Map

The application isolates concerns using a clean service-coordinator pattern:

```
UI Views (SwiftUI MenuBarPopover & MainWindow)
  │
  ▼
AppState (Central MainActor Coordinator & UI bindings)
  │
  ▼
ConnectionManager (Coordinates USBMonitor and active DeviceServices)
  │
  ▼
DeviceServiceProtocol (Universal filesystem boundary)
  ├── MockDeviceService (Simulated filesystem with graphics generation)
  ├── ADBService (CLI subprocess shell wrapper)
  └── MTPService (Swift wrapper calling MTPManager C-bridge)
```

### Thread Safety (Concurrency)
- Core utilities like `TransferManager`, `CacheManager`, `LoggingManager`, and `ThumbnailService` are implemented as **Swift actors** to prevent race conditions and run execution off the Main Thread.

---

## Prerequisites

To compile and run AndroidTransfer, ensure your Mac has:
1. **Xcode Command Line Tools** (`swiftc` and `clang` compilers)
2. **Homebrew** installed in standard locations (`/opt/homebrew` or `/usr/local`)
3. **MTP Libraries**: Install via Homebrew:
   ```bash
   brew install libmtp libusb
   ```
4. **Android SDK Platform Tools** (optional, for ADB transport):
   ```bash
   brew install android-platform-tools
   ```

---

## Quick Start Commands

Orchestration is consolidated inside the `scripts/` directory:

- **Verify Environment**: Checks dependencies, compilers, and library paths:
  ```bash
  ./scripts/setup.sh
  ```
- **Package Icon**: Compiles raw AppIcon to macOS `.icns` format:
  ```bash
  ./scripts/package_icon.sh
  ```
- **Build App Bundle**: Runs clean builds and signs the app bundle:
  ```bash
  make clean && make
  ```
- **Build and Launch**: Compiles and runs the app in the status bar:
  ```bash
  ./scripts/run.sh
  ```
- **Cleanup**: Removes compiled object and build files:
  ```bash
  ./scripts/clean.sh
  ```

---

## Technical Performance Adjustments

- **USB Cable Stability**: Xiaomi and other MTP stacks are prone to port locking during rapid scan sequences. The connection manager holds persistent MTP session pointers to prevent rapid close/reopen locks.
- **ADB Bandwidth Control**: During uploads, the ADB poller is tuned to query `adb shell stat` every `1.0s` (and downloads local file checks every `500ms`). This keeps CPU consumption low and preserves USB bandwidth for the transfer.
- **Crash Immunity**: The application implements direct `localizedDescription` extensions on all custom errors (`DeviceServiceError`) to bypass a known Apple compiler bug where dynamic metadata demangling fails during USB cable disconnections.

---

## Credits

AndroidTransfer is designed and developed by:
- **Viswanath Bodasakurthi** – [Portfolio](https://viswabnath.github.io/portfolio/)
- **Onemark** – [Website](https://onemark.co.in)
