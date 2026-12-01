#!/usr/bin/env bash
# ============================================================================
# CAPTURE_FIRMWARE_ETHERNET.sh — macOS port of CAPTURE_FIRMWARE_ETHERNET.bat
# ============================================================================
set -u
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR" || exit 1
"$SCRIPT_DIR/scripts/ensure-python.sh" || exit 1

echo "=========================================================="
echo "Starting Jio STB Firmware Capture Lab (Ethernet MITM)"
echo "=========================================================="
exec "$SCRIPT_DIR/scripts/start-ethernet-lab.sh"
