#!/usr/bin/env bash
# ============================================================================
# SHARE_NEW_FIRMWARE.sh — macOS port of SHARE_NEW_FIRMWARE.bat
# ============================================================================
set -u
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR" || exit 1
# shellcheck source=scripts/mac/common.sh
source "$SCRIPT_DIR/scripts/mac/common.sh"
"$SCRIPT_DIR/scripts/ensure-python.sh" || exit 1
PYTHON_BIN="$(find_python)" || { echo "[!] python3 not found"; exit 1; }

echo "=========================================================="
echo "Share Discovered Jio Firmware URL to Community Catalog"
echo "=========================================================="
exec "$PYTHON_BIN" "$SCRIPT_DIR/share_firmware.py"
