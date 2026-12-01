#!/usr/bin/env bash
# ============================================================================
# start-adb-ethernet.sh — macOS port of scripts/start-adb-ethernet.ps1
#
# Usage: start-adb-ethernet.sh [AcsScript] [Model]
#   AcsScript defaults to mock_acs_universal.py, Model defaults to "jms".
# ============================================================================
set -u
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
# shellcheck source=mac/common.sh
source "$SCRIPT_DIR/mac/common.sh"
require_root "$@"

ACS_SCRIPT="${1:-mock_acs_universal.py}"
MODEL="${2:-jms}"
LAB_ADDRESS="192.168.50.1"
LAB_MASK="255.255.255.0"

cd "$ROOT_DIR" || exit 1

echo "Cleaning up lingering lab / mock ACS processes..."
for p in 53 67 123; do kill_python_on_port udp "$p"; done
for p in 53 80 443 7443 7547 8080 8443 9443; do kill_python_on_port tcp "$p"; done
kill_stray_lab_processes "captive_lab\.py|mock_acs|fota_captive"
remove_pid_file "$ROOT_DIR/captive-lab.pid"

note_ntp_status
note_firewall_status

echo "Detecting Ethernet / USB-to-Ethernet Adapter..."
ADAPTER="$(select_ethernet_device)" || { read -r -p "Press Enter to exit..." _ 2>/dev/null; exit 1; }

if ! is_device_active "$ADAPTER"; then
    echo "[!] Warning: Ethernet Adapter '$ADAPTER' shows no active link. Please ensure the RJ45 cable is plugged firmly into both Mac and Jio STB!"
fi

echo "[+] Configuring $ADAPTER -> $LAB_ADDRESS/24 ..."
configure_static_ip "$ADAPTER" "$LAB_ADDRESS" "$LAB_MASK"
add_ip_alias "$ADAPTER" "8.8.8.8"
add_ip_alias "$ADAPTER" "142.250.190.46"
add_ip_alias "$ADAPTER" "49.44.112.10"
sleep 2

export STB_MODEL="$MODEL"
export CAPTIVE_BIND_IP="0.0.0.0"
PYTHON_BIN="$(find_python)" || { echo "[!] python3 not found"; exit 1; }

echo "Starting Mock ACS Server ($ACS_SCRIPT --model $MODEL)..."
run_in_new_terminal_window "Jio Mock ACS" "$ROOT_DIR" "\"$SCRIPT_DIR/run-acs-window.sh\" \"$ACS_SCRIPT\" --model \"$MODEL\""

echo ""
echo "=========================================================="
echo ">>> ACTION: POWER-CYCLE (REBOOT) THE JIO STB NOW! <<<"
echo "1. Unplug the power cable from the back of the STB."
echo "2. Connect Ethernet cable between Mac and STB."
echo "3. Plug power back in. The STB TR-069 client only connects on boot!"
echo "=========================================================="
echo ""
echo "Starting isolated captive lab (captive_lab.py) on '$ADAPTER' at $LAB_ADDRESS"
exec "$PYTHON_BIN" "$ROOT_DIR/captive_lab.py"
