#!/usr/bin/env bash
# ============================================================================
# stb_adblock_setup.sh — macOS/Linux port of stb_adblock_setup.bat
# Jio STB Ad-Killer & DNS Sinkhole Setup Launcher
# ============================================================================
set -u
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "======================================================================"
echo "         Jio STB Ad-Killer & DNS Sinkhole Setup Launcher"
echo "======================================================================"
echo ""

PYTHON_BIN=""
if command -v python3 >/dev/null 2>&1; then
    PYTHON_BIN="python3"
elif command -v python >/dev/null 2>&1; then
    PYTHON_BIN="python"
else
    echo "[ERROR] Python was not found in PATH!"
    echo "Please install Python 3 (e.g. 'brew install python3') or add it to PATH."
    read -r -p "Press Enter to exit..." _ 2>/dev/null
    exit 1
fi

echo "Enter your STB IP address (e.g. 192.168.29.10)"
echo "Or press ENTER to automatically detect currently connected ADB device:"
read -r -p "STB IP [Default: Auto-Detect]: " STB_IP

if [ -z "$STB_IP" ]; then
    "$PYTHON_BIN" "$SCRIPT_DIR/stb_adblock_setup.py" --disable-ota
else
    "$PYTHON_BIN" "$SCRIPT_DIR/stb_adblock_setup.py" --ip "$STB_IP" --disable-ota
fi

echo ""
echo "======================================================================"
echo "Process finished. Press any key to exit."
echo "======================================================================"
read -r -n 1 -s _ 2>/dev/null
