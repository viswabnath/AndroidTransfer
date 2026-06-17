#!/bin/bash
# scripts/build.sh - Build wrapper for AndroidTransfer

set -e

# Change directory to the root of the project
CDPATH="" cd -- "$(dirname -- "$0")/.."

# 1. Run Setup Verification
./scripts/setup.sh

echo ""
echo "=== Building AndroidTransfer ==="
make

echo ""
echo "=== Build Succeeded! ==="
echo "The bundle is located at: build/AndroidTransfer.app"
exit 0
