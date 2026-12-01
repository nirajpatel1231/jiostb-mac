#!/usr/bin/env bash
# ============================================================================
# 1CLICK_POST_ADB_SETUP.sh — macOS port of 1CLICK_POST_ADB_SETUP.bat
# ============================================================================
set -u
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR" || exit 1
export PATH="$SCRIPT_DIR/bin:$PATH"
# shellcheck source=scripts/mac/common.sh
source "$SCRIPT_DIR/scripts/mac/common.sh"
"$SCRIPT_DIR/scripts/ensure-python.sh" || exit 1
PYTHON_BIN="$(find_python)" || { echo "[!] python3 not found"; exit 1; }

echo "================================================================"
echo "  Launching Jio STB 1-Click Post-ADB Setup & Debloater Tool..."
echo "================================================================"
echo "  [*] If this tool helps you, please star our GitHub repo:"
echo "      https://github.com/krishnasen2401/jiostb"
echo "================================================================"
exec "$PYTHON_BIN" "$SCRIPT_DIR/post_adb_setup.py"
