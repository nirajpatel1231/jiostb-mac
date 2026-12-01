#!/usr/bin/env bash
# ============================================================================
# run-acs-window.sh — macOS port of scripts/run-acs-window.bat
# Runs the given Mock ACS script in the foreground with a clear banner.
# Intended to be launched inside its own Terminal window/tab by the
# start-*.sh scripts (see common.sh:run_in_new_terminal_window).
# ============================================================================
set -u
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
# shellcheck source=mac/common.sh
source "$SCRIPT_DIR/mac/common.sh"

cd "$ROOT_DIR" || exit 1
"$SCRIPT_DIR/ensure-python.sh" || exit 1
PYTHON_BIN="$(find_python)" || { echo "[!] python3 not found"; exit 1; }

SCRIPT_NAME="${1:-mock_acs_universal.py}"

echo "=========================================================="
echo "Starting Mock ACS Server Console ($SCRIPT_NAME)..."
echo "=========================================================="

if [ "$#" -le 1 ]; then
    "$PYTHON_BIN" "$SCRIPT_NAME"
else
    "$PYTHON_BIN" "$@"
fi
status=$?

if [ "$status" -ne 0 ]; then
    echo ""
    echo "=========================================================="
    echo "[ERROR] Mock ACS exited with error code $status."
    echo "=========================================================="
    read -r -p "Press Enter to close..." _ 2>/dev/null
fi
exit "$status"
