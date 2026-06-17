#!/bin/bash
# scripts/clean.sh - Clean build artifacts

set -e

CDPATH="" cd -- "$(dirname -- "$0")/.."

echo "=== Cleaning Build Directory ==="
make clean

echo "Clean completed."
exit 0
