#!/usr/bin/env bash
# ============================================================================
# UNLOCK_ADB_ORIGINAL_LAB.sh — macOS port of UNLOCK_ADB_ORIGINAL_LAB.bat
# ============================================================================
set -u
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR/original_repo" || exit 1
# shellcheck source=scripts/mac/common.sh
source "$SCRIPT_DIR/scripts/mac/common.sh"
require_root "$@"

echo "=========================================================="
echo "Starting Original Verified Jio STB Captive Lab (Zero-401)"
echo "=========================================================="
echo "[*] Running original initial release scripts from original_repo"
echo "    - Zero 401 Digest Challenges (Direct 200 OK InformResponse)"
echo "    - 100% Offline Standalone (No upstream relay dependencies)"
echo "    - Supports all models: JHSD200, JHSC200, JMSD200, JMSC200"
echo "=========================================================="
exec "$SCRIPT_DIR/original_repo/start-captive-lab.sh"
