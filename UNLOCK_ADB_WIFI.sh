#!/usr/bin/env bash
# ============================================================================
# UNLOCK_ADB_WIFI.sh — macOS port of UNLOCK_ADB_WIFI.bat
# ============================================================================
set -u
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR" || exit 1
# shellcheck source=scripts/mac/common.sh
source "$SCRIPT_DIR/scripts/mac/common.sh"
require_root "$@"

"$SCRIPT_DIR/scripts/ensure-python.sh" || exit 1

echo "=========================================================="
echo "Starting Jio STB Wi-Fi Hotspot ADB Unlock Lab (Universal)"
echo "=========================================================="
echo "[*] If this tool helps you, please star our GitHub repo:"
echo "    https://github.com/krishnasen2401/jiostb"
echo "=========================================================="
echo ""
echo "Select your Jio STB Unlock Mode:"
echo "  [1] Universal Auto-Detect: All Models (JMSD, JMSC, JHSD, JHSC, AirFiber) [RECOMMENDED]"
echo "  [2] Pure Zero-401 Standalone: Bypass all Digest challenges (For deactivated/stubborn boxes)"
echo "  [3] Legacy / Custom: Fallback RILROOTCA Chain"
echo ""
MODEL_CHOICE="1"
read -r -p "Enter choice [1, 2, or 3, default 1]: " MODEL_CHOICE
MODEL_CHOICE="${MODEL_CHOICE:-1}"

if [ "$MODEL_CHOICE" = "2" ]; then
    echo ""
    echo "=========================================================="
    echo "[+] Launching Original Zero-401 Lab over Wi-Fi Hotspot..."
    echo "    - Direct 200 OK InformResponse (No 401 Digest challenges)"
    echo "    - 100% Offline Standalone (No upstream relay dependencies)"
    echo "    - Supports all models: JHSD200, JHSC200, JMSD200, JMSC200"
    echo "=========================================================="
    exec "$SCRIPT_DIR/scripts/start-adb-wifi.sh" "mock_acs.py" "universal"
fi

STB_MODEL="universal"
[ "$MODEL_CHOICE" = "3" ] && STB_MODEL="legacy"

if [ "$STB_MODEL" = "universal" ]; then
    echo "[+] Configured for Universal Auto-Select - Verified eMudhra TLS chain (Comodo AAA CA)"
else
    echo "[+] Configured for Legacy - RILROOTCA certificate chain"
fi
echo ""
echo "[*] Tip: If STB never contacts the lab, temporarily turn OFF the macOS Firewall"
echo "    (System Settings > Network > Firewall) as it may drop incoming port 9443/8443 packets."
echo ""
echo "[*] PRO-TIP: If STB loops on /generate_204 or fails TLS (CERTIFICATE_UNKNOWN),"
echo "    perform a FACTORY RESET on the STB (Settings -> Device Preferences -> Reset)."
echo "    During fresh setup, the STB forces immediate TR-069 provisioning without backoff!"
echo ""
exec "$SCRIPT_DIR/scripts/start-adb-wifi.sh" "mock_acs_universal.py" "$STB_MODEL"
