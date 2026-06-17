#!/bin/bash
# scripts/run.sh - Build and launch AndroidTransfer

set -e

CDPATH="" cd -- "$(dirname -- "$0")/.."

# 1. Run build
./scripts/build.sh

echo ""
echo "=== Launching AndroidTransfer ==="
# Terminate existing instance if running
killall AndroidTransfer >/dev/null 2>&1 || true

# Launch application bundle
open build/AndroidTransfer.app

echo "AndroidTransfer is running in the macOS menu bar."
exit 0
