#!/usr/bin/env bash
# ============================================================================
# QUERY_JIO_ACS.sh — macOS port of QUERY_JIO_ACS.bat
# ============================================================================
set -u
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR" || exit 1
# shellcheck source=scripts/mac/common.sh
source "$SCRIPT_DIR/scripts/mac/common.sh"
"$SCRIPT_DIR/scripts/ensure-python.sh" || exit 1
PYTHON_BIN="$(find_python)" || { echo "[!] python3 not found"; exit 1; }

echo "=========================================================="
echo "      QUERY JIO TR-069 ACS DIRECTLY (RESEARCH TOOL)"
echo "=========================================================="
echo ""
echo "[!] NOTE: This script is for advanced research / firmware checking ONLY."
echo "    You do NOT need this script to unlock ADB on your STB!"
echo "    To unlock ADB on your Jio STB, run: ./UNLOCK_ADB_ETHERNET.sh"
echo ""
echo "[!] REQUIREMENT: Requires an active JioFiber internet connection"
echo "    to reach Jio's upstream ACS server (49.40.134.113:8443)."
echo ""

read -r -p "Enter Software Version to spoof [Default: STB-JHSD200-11.1.0]: " SVER
SVER="${SVER:-STB-JHSD200-11.1.0}"

echo ""
echo "Running query with version: $SVER"
"$PYTHON_BIN" "$SCRIPT_DIR/query_acs_direct.py" "$SVER"

echo ""
read -r -p "Press Enter to exit..." _ 2>/dev/null
