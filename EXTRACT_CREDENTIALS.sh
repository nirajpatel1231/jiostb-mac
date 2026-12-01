#!/usr/bin/env bash
# ============================================================================
# EXTRACT_CREDENTIALS.sh — macOS port of EXTRACT_CREDENTIALS.bat
# ============================================================================
set -u
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR" || exit 1
export PATH="$SCRIPT_DIR/bin:$PATH"
# shellcheck source=scripts/mac/common.sh
source "$SCRIPT_DIR/scripts/mac/common.sh"
"$SCRIPT_DIR/scripts/ensure-python.sh" || exit 1
PYTHON_BIN="$(find_python)" || { echo "[!] python3 not found"; exit 1; }

echo "=========================================================="
echo "Extracting Jio STB Device Profile and TR-069 Credentials..."
echo "=========================================================="
"$PYTHON_BIN" "$SCRIPT_DIR/dump_credentials.py"

read -r -p "Press Enter to exit..." _ 2>/dev/null
