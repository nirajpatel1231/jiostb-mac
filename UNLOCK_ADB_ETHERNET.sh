#!/usr/bin/env bash
# ============================================================================
# UNLOCK_ADB_ETHERNET.sh — macOS port of UNLOCK_ADB_ETHERNET.bat
# ============================================================================
set -u
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR" || exit 1
# shellcheck source=scripts/mac/common.sh
source "$SCRIPT_DIR/scripts/mac/common.sh"
require_root "$@"

"$SCRIPT_DIR/scripts/ensure-python.sh" || exit 1

echo "=========================================================="
echo "Starting Jio STB Ethernet ADB Unlock Lab (Universal ACS)"
echo "=========================================================="
echo "[*] If this tool helps you, please star our GitHub repo:"
echo "    https://github.com/krishnasen2401/jiostb"
echo "=========================================================="
echo ""
echo "Select your Jio STB Unlock Mode:"
echo "  [1] Universal Auto-Detect: All Models (Auto-Switches eMudhra + RILROOTCA) [RECOMMENDED]"
echo "  [2] Pure Zero-401 Standalone: Bypass all Digest challenges (Direct Unlock for stubborn boxes)"
echo "  [3] Legacy Mode: Priority RILROOTCA chain (Skyworth / Older Builds)"
echo ""
MODEL_CHOICE="1"
read -r -p "Enter choice [1, 2, or 3, default 1]: " MODEL_CHOICE
MODEL_CHOICE="${MODEL_CHOICE:-1}"

if [ "$MODEL_CHOICE" = "2" ]; then
    echo ""
    echo "=========================================================="
    echo "[+] Launching Standalone Zero-401 Lab over Ethernet..."
    echo "    - Direct 200 OK InformResponse (No 401 Digest challenges)"
    echo "    - Dual-Cert Auto-Fallback (eMudhra + RILROOTCA)"
    echo "    - 100% Offline Standalone (No upstream relay dependencies)"
    echo "    - Supports all models: JHSD200, JHSC200, JMSD200, JMSC200"
    echo "=========================================================="
    exec "$SCRIPT_DIR/scripts/start-adb-ethernet.sh" "mock_acs.py" "universal"
fi

STB_MODEL="universal"
[ "$MODEL_CHOICE" = "3" ] && STB_MODEL="legacy"

if [ "$STB_MODEL" = "universal" ]; then
    echo "[+] Configured for Universal Auto-Detect (Dual Auto-Switching eMudhra + RILROOTCA)"
else
    echo "[+] Configured for Legacy Priority (RILROOTCA chain with auto-fallback)"
fi
echo ""
echo "[*] Tip: If STB never contacts the lab, temporarily turn OFF the macOS Firewall"
echo "    (System Settings > Network > Firewall) as it may drop incoming port 9443/8443 packets."
echo ""
echo "[*] NOTE: No Factory Reset is required! The lab provisions both un-reset"
echo "    and freshly reset boxes seamlessly with automatic certificate failover."
echo ""
exec "$SCRIPT_DIR/scripts/start-adb-ethernet.sh" "mock_acs_universal.py" "$STB_MODEL"
