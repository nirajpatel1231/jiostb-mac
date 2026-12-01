#!/usr/bin/env bash
# ============================================================================
# STOP_ALL_LABS.sh — macOS port of STOP_ALL_LABS.bat
# ============================================================================
set -u
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR" || exit 1

echo "=========================================================="
echo "      STOPPING JIO STB RESEARCH LABS & FREEING PORTS"
echo "=========================================================="
echo ""
exec "$SCRIPT_DIR/scripts/stop-labs.sh"
