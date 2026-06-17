# 📱 AndroidTransfer

<p align="center">
  <img src="docs/preview.png" alt="AndroidTransfer Preview" width="700" style="border-radius: 8px;" />
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Platform-macOS%2014.0%2B-000000?style=for-the-badge&logo=apple&logoColor=white" alt="macOS Platform" />
  <img src="https://img.shields.io/badge/Language-Swift%206.0%2B-F05138?style=for-the-badge&logo=swift&logoColor=white" alt="Swift Language" />
  <img src="https://img.shields.io/badge/Build-Passing-4c1?style=for-the-badge" alt="Build Status" />
  <img src="https://img.shields.io/badge/Company-Onemark-0052FF?style=for-the-badge" alt="Company Onemark" />
</p>

---

### 💡 GitHub Repository Metadata
When setting up this repository on GitHub, copy-paste these details into the **About** section:
* **Description**: 📱 A premium, lightweight macOS menu bar utility to browse, manage, and transfer files on connected Android devices over ADB and native MTP.
* **Website**: https://onemark.co.in
* **Topics**: `macos-app`, `swiftui`, `android-file-transfer`, `adb-shell`, `libmtp`, `file-manager`, `macos-menubar`, `swift-concurrency`, `onemark`

---

## 🌟 Overview

**AndroidTransfer** is a lightweight, premium macOS menu bar application designed to help you browse, manage, and transfer files on connected Android devices directly from your Mac. 

Built using Swift and SwiftUI, it integrates both native MTP (via `libmtp` and a custom C-to-Swift bridge) and ADB shell transports alongside a mock development sandbox.

---

## 🚀 Key Features

* 💻 **Menu Bar Utility**: Quick status overview, connected devices list, and storage meters.
* 📂 **Unified Explorer Window**: Premium SwiftUI design with Grid/List modes, file search (`⌘K`), image/text previews, sidebar bookmarks, and custom folder management.
* ⚡ **Multitasking Transfer Queue**: Background transfers with live progress bars, speed tracking, task cancellations, and failure retries.
* 🔌 **Multi-Protocol Service Engine**:
  * **ADB Transport**: Shell wrapper utilizing active platform tools.
  * **MTP Transport**: Custom native C library (`libmtp` & `libusb`) bindings.
  * **Mock Transport**: Fully simulated offline device environment for UI testing and development.
* 🔄 **USB Hot-plugging**: Real-time attach/detach detection via low-level macOS IOKit notifications.
* 📊 **Diagnostics Reporting**: Compiles platform logs, version listings, and USB statuses into JSON exports.

---

## 🛠️ Prerequisites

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

## 💻 Quick Start Commands

Orchestration is consolidated inside the `scripts/` directory:

| Task | Command |
| :--- | :--- |
| **Verify Environment** | `./scripts/setup.sh` |
| **Package App Icon** | `./scripts/package_icon.sh` |
| **Clean Build** | `make clean && make` |
| **Launch App** | `./scripts/run.sh` |
| **Clean Directory** | `./scripts/clean.sh` |

---

## ⚙️ Technical Tuning & Stability

> [!TIP]
> **USB Cable Stability**: Xiaomi and other MTP stacks are prone to port locking during rapid scan sequences. The connection manager holds persistent MTP session pointers to prevent rapid close/reopen locks.

> [!NOTE]
> **ADB Bandwidth Control**: During uploads, the ADB poller is tuned to query `adb shell stat` every `1.0s` (and downloads local file checks every `500ms`). This keeps CPU consumption low and preserves USB bandwidth for the transfer.

> [!IMPORTANT]
> **Crash Immunity**: The application implements direct `localizedDescription` extensions on all custom errors (`DeviceServiceError`) to bypass a known Apple compiler bug where dynamic metadata demangling fails during USB cable disconnections.

---

## 👥 Credits

AndroidTransfer is designed and developed by:
* **Viswanath Bodasakurthi** – [Portfolio](https://viswabnath.github.io/portfolio/)
* **Onemark** – [Website](https://onemark.co.in)
