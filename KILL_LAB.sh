#!/usr/bin/env bash
# ============================================================================
# KILL_LAB.sh — macOS port of KILL_LAB.bat
# Quick cleanup of the captive lab / mock ACS processes.
# ============================================================================
set -u
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR" || exit 1
# shellcheck source=scripts/mac/common.sh
source "$SCRIPT_DIR/scripts/mac/common.sh"
require_root "$@"

echo "Cleaning up captive lab and mock ACS processes..."
for p in 443 7443 7547 8080 8443 9443; do
    kill_python_on_port tcp "$p"
done
kill_stray_lab_processes "mock_acs|captive_lab\.py"
rm -f "$SCRIPT_DIR/captive-lab.pid" "$SCRIPT_DIR/original_repo/captive-lab.pid"

echo "Cleanup complete."
sleep 2
