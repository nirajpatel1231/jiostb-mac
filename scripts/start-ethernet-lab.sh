#!/usr/bin/env bash
# ============================================================================
# start-ethernet-lab.sh — macOS port of scripts/start-ethernet-lab.ps1
# Launches the FOTA & TR-069 Ethernet research lab (firmware MITM capture).
# ============================================================================
set -u
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
# shellcheck source=mac/common.sh
source "$SCRIPT_DIR/mac/common.sh"
require_root "$@"

LAB_ADDRESS="192.168.50.1"
LAB_MASK="255.255.255.0"

cd "$ROOT_DIR" || exit 1

echo "=========================================================="
echo "       JIO STB FOTA & TR-069 ETHERNET RESEARCH LAB"
echo "=========================================================="

echo ""
echo "[1/4] Cleaning up old processes & freeing ports..."
for p in 53 67 123; do kill_python_on_port udp "$p"; done
for p in 53 80 443 7443 7547 8080 8443 9443; do kill_python_on_port tcp "$p"; done
kill_stray_lab_processes "fota_captive|captive_lab\.py|mock_acs"
remove_pid_file "$ROOT_DIR/fota-lab.pid"
remove_pid_file "$ROOT_DIR/captive-lab.pid"

note_ntp_status

echo "[2/4] Detecting Ethernet / USB-to-Ethernet Adapter..."
ADAPTER="$(select_ethernet_device)" || { read -r -p "Press Enter to exit..." _ 2>/dev/null; exit 1; }

echo "[+] Configuring Adapter: $ADAPTER to $LAB_ADDRESS..."
configure_static_ip "$ADAPTER" "$LAB_ADDRESS" "$LAB_MASK"
add_ip_alias "$ADAPTER" "8.8.8.8"
add_ip_alias "$ADAPTER" "142.250.190.46"
add_ip_alias "$ADAPTER" "49.44.112.10"

note_firewall_status

echo "[3/4] Ready."
echo "[4/4] Launching FOTA Monitor ACS and Captive Responder..."
PYTHON_BIN="$(find_python)" || { echo "[!] python3 not found"; exit 1; }

run_in_new_terminal_window "Jio FOTA Monitor" "$ROOT_DIR" "\"$PYTHON_BIN\" \"$ROOT_DIR/fota_monitor_acs.py\""

echo ""
echo ">>> Starting Universal Captive Responder on Ethernet..."
exec "$PYTHON_BIN" "$ROOT_DIR/fota_captive_lab.py" --mode ethernet
