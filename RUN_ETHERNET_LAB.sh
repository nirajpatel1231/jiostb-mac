#!/usr/bin/env bash
# ============================================================================
# RUN_ETHERNET_LAB.sh — macOS port of RUN_ETHERNET_LAB.bat
# ============================================================================
set -u
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR" || exit 1
"$SCRIPT_DIR/scripts/ensure-python.sh" || exit 1

echo "=========================================================="
echo "       JIO STB FOTA LAB - ETHERNET MODE (1-CLICK)"
echo "=========================================================="
echo ""
exec "$SCRIPT_DIR/scripts/start-ethernet-lab.sh"
