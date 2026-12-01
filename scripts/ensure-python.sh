#!/usr/bin/env bash
# ============================================================================
# ensure-python.sh — macOS port of scripts/ensure-python.bat
# Jio STB Dependency Check & Auto-Installer
# ============================================================================
set -u
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
# shellcheck source=mac/common.sh
source "$SCRIPT_DIR/mac/common.sh"

PYTHON_BIN="$(find_python)"
if [ -z "${PYTHON_BIN:-}" ]; then
    echo ""
    echo "================================================================"
    echo " [ERROR] Python 3 was not detected on your system!"
    echo "================================================================"
    echo ""
    echo " To use this toolkit, please install Python 3, e.g.:"
    echo "   brew install python3"
    echo " (Install Homebrew first from https://brew.sh if you don't have it,"
    echo "  or download Python from https://www.python.org/downloads/macos/)"
    echo ""
    echo "================================================================"
    echo ""
    read -r -p "Press Enter to exit..." _ 2>/dev/null
    exit 1
fi

# Ensure required packages (pycryptodome, requests, urllib3) are installed
if ! "$PYTHON_BIN" -c "from Crypto.Cipher import AES; import requests, urllib3, sys" >/dev/null 2>&1; then
    echo "[*] Installing required Python packages from requirements.txt..."
    if ! "$PYTHON_BIN" -m pip install -q -r "$ROOT_DIR/requirements.txt" --disable-pip-version-check >/dev/null 2>&1; then
        if ! "$PYTHON_BIN" -m pip install -q -r "$ROOT_DIR/requirements.txt" --user --disable-pip-version-check >/dev/null 2>&1; then
            # Homebrew/python.org 3.11+ builds mark themselves "externally
            # managed" (PEP 668) and refuse bare pip installs. This toolkit's
            # 3 dependencies are safe to force into user site-packages.
            "$PYTHON_BIN" -m pip install -q -r "$ROOT_DIR/requirements.txt" --user --break-system-packages --disable-pip-version-check >/dev/null 2>&1
        fi
    fi
    if ! "$PYTHON_BIN" -c "from Crypto.Cipher import AES; import requests, urllib3, sys" >/dev/null 2>&1; then
        echo "[!] Bootstrapping pip and retrying..."
        "$PYTHON_BIN" -m ensurepip --default-pip >/dev/null 2>&1
        "$PYTHON_BIN" -m pip install -r "$ROOT_DIR/requirements.txt" --user --break-system-packages --disable-pip-version-check
    fi
fi

exit 0
