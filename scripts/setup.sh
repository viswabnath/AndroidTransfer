#!/bin/bash
# scripts/setup.sh - Environment Verification Script for AndroidTransfer

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
BLUE='\033[0;34m'
NC='\033[0;0m'

echo -e "${BLUE}=== AndroidTransfer Environment Verification ===${NC}"

# 1. Check Swift Compiler
if command -v swiftc >/dev/null 2>&1; then
    SWIFT_VER=$(swiftc --version | head -n 1)
    echo -e "${GREEN}[✓] Swift compiler found: ${SWIFT_VER}${NC}"
else
    echo -e "${RED}[✗] Swift compiler (swiftc) not found. Please install Xcode Command Line Tools.${NC}"
    exit 1
fi

# 2. Check Clang Compiler
if command -v clang >/dev/null 2>&1; then
    CLANG_VER=$(clang --version | head -n 1)
    echo -e "${GREEN}[✓] Clang compiler found: ${CLANG_VER}${NC}"
else
    echo -e "${RED}[✗] Clang compiler not found. Please install Xcode Command Line Tools.${NC}"
    exit 1
fi

# 3. Check Homebrew and dependencies
BREW_PREFIX=""
if command -v brew >/dev/null 2>&1; then
    BREW_PREFIX=$(brew --prefix)
    echo -e "${GREEN}[✓] Homebrew found at: ${BREW_PREFIX}${NC}"
else
    echo -e "${YELLOW}[!] Homebrew not found in PATH. Checking default Apple Silicon path...${NC}"
    if [ -d "/opt/homebrew" ]; then
        BREW_PREFIX="/opt/homebrew"
        echo -e "${GREEN}[✓] Found Homebrew at ${BREW_PREFIX}${NC}"
    elif [ -d "/usr/local" ]; then
        BREW_PREFIX="/usr/local"
        echo -e "${GREEN}[✓] Found Homebrew at ${BREW_PREFIX}${NC}"
    else
        echo -e "${RED}[✗] Homebrew not found. Please install Homebrew to link libmtp and libusb.${NC}"
        exit 1
    fi
fi

# Check libmtp
MTP_HEADER="${BREW_PREFIX}/include/libmtp.h"
MTP_LIB="${BREW_PREFIX}/lib/libmtp.dylib"
if [ -f "$MTP_HEADER" ] && [ -f "$MTP_LIB" ]; then
    echo -e "${GREEN}[✓] libmtp found at ${BREW_PREFIX}${NC}"
else
    echo -e "${YELLOW}[!] libmtp files missing. Attempting to locate via Homebrew...${NC}"
    if brew list libmtp >/dev/null 2>&1; then
        echo -e "${GREEN}[✓] libmtp detected in brew.${NC}"
    else
        echo -e "${RED}[✗] libmtp not found. Install it with: brew install libmtp${NC}"
        exit 1
    fi
fi

# Check libusb
USB_HEADER="${BREW_PREFIX}/include/libusb-1.0/libusb.h"
# Some systems have it directly under include
if [ ! -f "$USB_HEADER" ] && [ -f "${BREW_PREFIX}/include/libusb.h" ]; then
    USB_HEADER="${BREW_PREFIX}/include/libusb.h"
fi
USB_LIB="${BREW_PREFIX}/lib/libusb-1.0.dylib"

if [ -f "$USB_LIB" ]; then
    echo -e "${GREEN}[✓] libusb found at ${BREW_PREFIX}${NC}"
else
    echo -e "${YELLOW}[!] libusb dynamic library missing. Checking via Homebrew...${NC}"
    if brew list libusb >/dev/null 2>&1; then
        echo -e "${GREEN}[✓] libusb detected in brew.${NC}"
    else
        echo -e "${RED}[✗] libusb not found. Install it with: brew install libusb${NC}"
        exit 1
    fi
fi

# 4. Check ADB (Android Debug Bridge)
ADB_PATH=""
if command -v adb >/dev/null 2>&1; then
    ADB_PATH=$(which adb)
elif [ -f "$HOME/Library/Android/sdk/platform-tools/adb" ]; then
    ADB_PATH="$HOME/Library/Android/sdk/platform-tools/adb"
elif [ -f "/opt/homebrew/bin/adb" ]; then
    ADB_PATH="/opt/homebrew/bin/adb"
elif [ -f "/usr/local/bin/adb" ]; then
    ADB_PATH="/usr/local/bin/adb"
fi

if [ -n "$ADB_PATH" ]; then
    ADB_VER=$("$ADB_PATH" version | head -n 1)
    echo -e "${GREEN}[✓] ADB found at: ${ADB_PATH} (${ADB_VER})${NC}"
else
    echo -e "${YELLOW}[!] ADB not detected in PATH or Android SDK. ADB transport will be disabled (falling back to MTP or Mock Mode).${NC}"
fi

# 5. Check macOS SDK path
if SDK_PATH=$(xcrun --show-sdk-path 2>/dev/null); then
    echo -e "${GREEN}[✓] macOS SDK found at: ${SDK_PATH}${NC}"
else
    echo -e "${RED}[✗] Failed to resolve macOS SDK. Verify your developer tools installation.${NC}"
    exit 1
fi

echo -e "${GREEN}Environment verification completed successfully!${NC}"
exit 0
