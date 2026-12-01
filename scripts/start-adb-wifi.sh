#!/usr/bin/env bash
# ============================================================================
# start-adb-wifi.sh — macOS port of scripts/start-adb-wifi.ps1
#
# Usage: start-adb-wifi.sh [AcsScript] [Model]
#
# IMPORTANT macOS DIFFERENCE FROM WINDOWS:
# Windows can script "Mobile Hotspot" end-to-end. macOS has no CLI to turn
# on Internet Sharing — you must enable it once by hand:
#   System Settings -> General -> Sharing -> Internet Sharing
#   Share your connection from: <your internet-connected interface>
#   To computers using: Wi-Fi  (set a network name / password in Wi-Fi Options)
#   Turn Internet Sharing ON, then connect the STB to that Wi-Fi network.
# Once Internet Sharing is on, macOS runs its own DHCP server (bootpd) on the
# shared interface (usually "bridge100"), so this script does not try to run
# a competing DHCP responder — it only adds the DNS-spoofing IP aliases and
# starts the captive/DNS/ACS servers. Ethernet mode (start-adb-ethernet.sh)
# is more deterministic and is the recommended path on macOS.
# ============================================================================
set -u
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
# shellcheck source=mac/common.sh
source "$SCRIPT_DIR/mac/common.sh"
require_root "$@"

ACS_SCRIPT="${1:-mock_acs_universal.py}"
MODEL="${2:-jms}"

cd "$ROOT_DIR" || exit 1

echo "=========================================================="
echo "     JIO STB WI-FI HOTSPOT CAPTIVE LAB INITIALIZER"
echo "=========================================================="

echo ""
echo "[1/4] Cleaning up old processes & freeing ports..."
for p in 53 67 123; do kill_python_on_port udp "$p"; done
for p in 53 80 443 7443 7547 8080 8443 9443; do kill_python_on_port tcp "$p"; done
kill_stray_lab_processes "captive_wifi_lab|mock_acs"
remove_pid_file "$ROOT_DIR/captive-wifi-lab.pid"
remove_pid_file "$ROOT_DIR/captive-lab.pid"

note_ntp_status

echo "[2/4] Checking Wi-Fi hotspot / Internet Sharing status..."
HOTSPOT_DEV=""
if ifconfig bridge100 >/dev/null 2>&1; then
    HOTSPOT_DEV="bridge100"
    HOTSPOT_IP="$(ifconfig bridge100 2>/dev/null | awk '/inet /{print $2; exit}')"
    echo "[+] Found active Internet Sharing bridge: bridge100 (IP: ${HOTSPOT_IP:-unknown})"
else
    echo "[!] Note: macOS Internet Sharing does not appear to be active yet."
    echo "    Enable it now: System Settings -> General -> Sharing -> Internet Sharing"
    echo "    Share your connection from: <Ethernet/Wi-Fi with internet>  To computers using: Wi-Fi"
    echo "    Then connect your Jio STB to that Wi-Fi network and re-run this script."
    echo "    The server will still bind to 0.0.0.0 and listen for connections."
fi

if [ -n "$HOTSPOT_DEV" ]; then
    echo "[3/4] Adding ACS / connectivity-check IP aliases on $HOTSPOT_DEV..."
    add_ip_alias "$HOTSPOT_DEV" "8.8.8.8"
    add_ip_alias "$HOTSPOT_DEV" "142.250.190.46"
    add_ip_alias "$HOTSPOT_DEV" "49.44.112.10"
else
    echo "[3/4] Skipping IP aliasing (no hotspot interface detected yet)."
fi

note_firewall_status

echo "[4/4] Launching Mock ACS Server ($ACS_SCRIPT) and Captive Lab..."
PYTHON_BIN="$(find_python)" || { echo "[!] python3 not found"; exit 1; }
export STB_MODEL="$MODEL"
export CAPTIVE_BIND_IP="0.0.0.0"

run_in_new_terminal_window "Jio Mock ACS" "$ROOT_DIR" "\"$SCRIPT_DIR/run-acs-window.sh\" \"$ACS_SCRIPT\" --model \"$MODEL\""

echo ""
echo ">>> Starting captive_wifi_lab.py..."
exec "$PYTHON_BIN" "$ROOT_DIR/captive_wifi_lab.py"
