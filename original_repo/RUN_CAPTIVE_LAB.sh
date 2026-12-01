#!/usr/bin/env bash
# ============================================================================
# RUN_CAPTIVE_LAB.sh — macOS port of original_repo/RUN_CAPTIVE_LAB.bat
# ============================================================================
set -u
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR" || exit 1
exec "$SCRIPT_DIR/start-captive-lab.sh"
