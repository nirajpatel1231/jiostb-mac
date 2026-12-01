#!/usr/bin/env bash
# ============================================================================
# start-captive-lab.sh — macOS port of original_repo/start-captive-lab.ps1
# Untouched-logic standalone Zero-401 captive lab (legacy initial release).
# ============================================================================
set -u
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BASE="$SCRIPT_DIR"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
# shellcheck source=../scripts/mac/common.sh
source "$ROOT_DIR/scripts/mac/common.sh"
require_root "$@"

LAB_ADDRESS="192.168.50.1"
LAB_MASK="255.255.255.0"

echo "Cleaning up lingering lab / mock ACS processes..."
for p in 53 80 443 7443 7547 8080 8443 9443; do
    kill_python_on_port tcp "$p"
done
remove_pid_file "$BASE/captive-lab.pid"

note_ntp_status

echo "Detecting Ethernet / USB-to-Ethernet Adapter..."
ADAPTER="$(select_ethernet_device)" || { read -r -p "Press Enter to exit..." _ 2>/dev/null; exit 1; }

echo "[+] Using Ethernet Adapter: $ADAPTER"
configure_static_ip "$ADAPTER" "$LAB_ADDRESS" "$LAB_MASK"
add_ip_alias "$ADAPTER" "8.8.8.8"
add_ip_alias "$ADAPTER" "142.250.190.46"
add_ip_alias "$ADAPTER" "49.44.112.10"
sleep 2

note_firewall_status

PYTHON_BIN="$(find_python)" || { echo "[!] python3 not found"; exit 1; }
export CAPTIVE_BIND_IP="0.0.0.0"

echo "Starting Mock ACS Server (mock_acs.py)..."
run_in_new_terminal_window "Jio Mock ACS (original_repo)" "$BASE" "\"$PYTHON_BIN\" \"$BASE/mock_acs.py\""

echo "Starting isolated captive lab (captive_lab.py) on '$ADAPTER' at $LAB_ADDRESS"
exec "$PYTHON_BIN" "$BASE/captive_lab.py"
