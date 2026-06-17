# Makefile for AndroidTransfer

BREW_PREFIX = $(shell brew --prefix 2>/dev/null || echo "/opt/homebrew")
SDK_PATH = $(shell xcrun --show-sdk-path)

CC = clang
CFLAGS = -Wall -O2 -I$(BREW_PREFIX)/include -Isrc/NativeBridge

SWIFTC = swiftc
SWIFT_FLAGS = -sdk $(SDK_PATH) -parse-as-library -import-objc-header src/AndroidTransfer-Bridging-Header.h -I$(BREW_PREFIX)/include -Isrc/NativeBridge -L$(BREW_PREFIX)/lib -lmtp -lusb-1.0

APP_NAME = AndroidTransfer
BUILD_DIR = build
APP_BUNDLE = $(BUILD_DIR)/$(APP_NAME).app
CONTENTS_DIR = $(APP_BUNDLE)/Contents
MACOS_DIR = $(CONTENTS_DIR)/MacOS
RESOURCES_DIR = $(CONTENTS_DIR)/Resources

# Dynamically find all Swift source files
SWIFT_FILES = $(shell find src -name "*.swift")

.PHONY: all clean run setup

all: $(APP_BUNDLE)

$(BUILD_DIR):
	mkdir -p $(BUILD_DIR)

$(BUILD_DIR)/MTPManager.o: src/NativeBridge/MTPManager.c src/NativeBridge/MTPManager.h | $(BUILD_DIR)
	$(CC) $(CFLAGS) -c $< -o $@

$(APP_BUNDLE): $(SWIFT_FILES) $(BUILD_DIR)/MTPManager.o src/Info.plist
	# Create bundle structure
	mkdir -p $(MACOS_DIR)
	mkdir -p $(RESOURCES_DIR)
	
	# Compile Swift binary
	$(SWIFTC) $(SWIFT_FLAGS) -o $(MACOS_DIR)/$(APP_NAME) $(SWIFT_FILES) $(BUILD_DIR)/MTPManager.o
	
	# Copy metadata plist
	cp src/Info.plist $(CONTENTS_DIR)/Info.plist
	
	# Copy app icon if compiled
	if [ -f src/Resources/AppIcon.icns ]; then cp src/Resources/AppIcon.icns $(RESOURCES_DIR)/AppIcon.icns; fi
	
	# Ad-hoc code sign the bundle for Apple Silicon execution compatibility
	codesign --force --deep --sign - $(APP_BUNDLE)
	
	@echo "=========================================="
	@echo "Build successful! Created: $(APP_BUNDLE)"
	@echo "=========================================="

clean:
	rm -rf $(BUILD_DIR)
	@echo "Cleaned build directory."
