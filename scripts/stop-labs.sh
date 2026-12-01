#!/usr/bin/env bash
# ============================================================================
# stop-labs.sh — macOS port of scripts/stop-labs.ps1
# Stops every Jio STB research lab server and frees the ports they use.
# ============================================================================
set -u
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
# shellcheck source=mac/common.sh
source "$SCRIPT_DIR/mac/common.sh"
require_root "$@"

echo "=========================================================="
echo "      STOPPING JIO STB RESEARCH LAB SERVERS"
echo "=========================================================="

# 1. Kill listening processes on lab ports
for p in 53 67 80 443 7443 7547 8080 8443 9443; do
    kill_python_on_port tcp "$p"
done
for p in 53 67 123; do
    kill_python_on_port udp "$p"
done

# 2. Kill our python scripts by name
kill_stray_lab_processes "fota_captive_lab|fota_monitor_acs|captive_wifi_lab|captive_lab\.py|mock_acs"

# 3. Clean pid files
find "$ROOT_DIR" -maxdepth 2 -name "*.pid" -exec rm -f {} \; 2>/dev/null

# 4. Remove any IP aliases we may have added for the lab (best effort; harmless if absent)
for dev in $(list_ethernet_devices | awk -F'|' '{print $2}'); do
    for ip in 192.168.50.1 192.168.137.1 8.8.8.8 142.250.190.46 49.44.112.10; do
        remove_ip_alias "$dev" "$ip"
    done
done

# 5. Nothing to "restart" — macOS has no w32time-style NTP server that we
#    stopped in the first place (see common.sh note_ntp_status).

echo "[+] All lab processes stopped and ports freed."
