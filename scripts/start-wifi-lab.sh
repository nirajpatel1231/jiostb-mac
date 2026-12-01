#!/usr/bin/env bash
# ============================================================================
# start-wifi-lab.sh — macOS port of scripts/start-wifi-lab.ps1
# Launches the FOTA & TR-069 Wi-Fi Hotspot research lab (firmware MITM capture).
#
# See start-adb-wifi.sh for the macOS Internet Sharing caveat — enable it
# manually first via System Settings -> General -> Sharing -> Internet Sharing.
# ============================================================================
set -u
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
# shellcheck source=mac/common.sh
source "$SCRIPT_DIR/mac/common.sh"
require_root "$@"

cd "$ROOT_DIR" || exit 1

echo "=========================================================="
echo "     JIO STB FOTA & TR-069 WI-FI HOTSPOT RESEARCH LAB"
echo "=========================================================="

echo ""
echo "[1/4] Cleaning up old processes & freeing ports..."
for p in 53 67 123; do kill_python_on_port udp "$p"; done
for p in 53 80 443 7443 8443 9443; do kill_python_on_port tcp "$p"; done
kill_stray_lab_processes "captive_wifi_lab|mock_acs"

echo "[2/4] Checking for a macOS Internet Sharing (Wi-Fi hotspot) bridge..."
HOTSPOT_DEV=""
if ifconfig bridge100 >/dev/null 2>&1; then
    HOTSPOT_DEV="bridge100"
    echo "[+] Virtual IP aliases will be configured on: $HOTSPOT_DEV"
    add_ip_alias "$HOTSPOT_DEV" "49.44.112.10"
    add_ip_alias "$HOTSPOT_DEV" "142.250.190.46"
else
    echo "[!] Note: Enable Internet Sharing in System Settings > General > Sharing before running,"
    echo "    if not already active (share to Wi-Fi, then connect the STB to that network)."
fi

note_firewall_status

echo "[3/4] Ready."
echo "[4/4] Launching FOTA Monitor ACS and Captive Responder..."
PYTHON_BIN="$(find_python)" || { echo "[!] python3 not found"; exit 1; }

run_in_new_terminal_window "Jio FOTA Monitor" "$ROOT_DIR" "\"$PYTHON_BIN\" \"$ROOT_DIR/fota_monitor_acs.py\""

echo ""
echo ">>> Starting Universal Captive Responder on Wi-Fi Hotspot..."
exec "$PYTHON_BIN" "$ROOT_DIR/fota_captive_lab.py" --mode wifi
