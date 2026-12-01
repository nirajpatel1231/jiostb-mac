#!/usr/bin/env bash
# ============================================================================
# common.sh — Shared helpers for running the Jio STB toolkit's lab scripts
#             on macOS. This file is `source`d by scripts/*.sh — it does
#             nothing useful if you execute it directly.
#
# macOS has no direct equivalent of the Windows cmdlets the original
# PowerShell scripts use (Get-NetAdapter, New-NetFirewallRule, Stop-Service,
# netsh, ...). This library re-implements the same intent with the tools
# macOS ships: networksetup, ifconfig, lsof, pgrep/pkill, sudo.
# ============================================================================

# Resolve the repository root (this file lives in <root>/scripts/mac/).
JIOSTB_MAC_LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
JIOSTB_ROOT="$(cd "$JIOSTB_MAC_LIB_DIR/../.." && pwd)"

# ----------------------------------------------------------------------------
# Elevation
# Binding ports <1024 (53 DNS, 67 DHCP, 80 HTTP, 123 NTP, 443 TLS) requires
# root on macOS/Linux, the same way the Windows scripts require
# "Run as Administrator". Call this near the top of an entry-point script.
# ----------------------------------------------------------------------------
require_root() {
    if [ "$(id -u)" -ne 0 ]; then
        echo "[i] Requesting administrator privileges (sudo)..."
        exec sudo -E "$0" "$@"
    fi
}

# ----------------------------------------------------------------------------
# Python resolution
# Modern macOS does not ship a `python` shim for Python 3 — only `python3`
# (via Xcode Command Line Tools or Homebrew). Prefer python3, accept python
# as a fallback for users who have it aliased.
# ----------------------------------------------------------------------------
find_python() {
    if command -v python3 >/dev/null 2>&1; then
        command -v python3
    elif command -v python >/dev/null 2>&1; then
        command -v python
    else
        return 1
    fi
}

# ----------------------------------------------------------------------------
# Process / port cleanup (equivalent of the PS1 scripts' Get-NetTCPConnection
# / Get-NetUDPEndpoint / Get-CimInstance Win32_Process cleanup blocks).
# Only kills processes whose command name looks like python, mirroring the
# Windows scripts' own restraint (they never kill unrelated listeners).
# ----------------------------------------------------------------------------
kill_python_on_port() {
    local proto="$1" port="$2"
    local pids pid pname
    pids=$(lsof -nP -t -i "${proto}:${port}" 2>/dev/null)
    for pid in $pids; do
        [ -z "$pid" ] && continue
        [ "$pid" = "$$" ] && continue
        pname=$(ps -o comm= -p "$pid" 2>/dev/null)
        case "$pname" in
            *[Pp]ython*) kill -9 "$pid" 2>/dev/null ;;
        esac
    done
}

kill_python_on_ports() {
    local proto="$1"; shift
    local port
    for port in "$@"; do
        kill_python_on_port "$proto" "$port"
    done
}

# Kill any lingering python process whose command line matches the given
# extended-regex pattern (e.g. "captive_lab|mock_acs"), excluding ourselves.
kill_stray_lab_processes() {
    local pat="$1"
    local pid
    pgrep -f "$pat" 2>/dev/null | while read -r pid; do
        [ -z "$pid" ] && continue
        [ "$pid" = "$$" ] && continue
        [ "$pid" = "$PPID" ] && continue
        kill -9 "$pid" 2>/dev/null
    done
}

remove_pid_file() {
    local f="$1"
    if [ -f "$f" ]; then
        local old_pid
        old_pid=$(cat "$f" 2>/dev/null)
        [ -n "$old_pid" ] && kill -9 "$old_pid" 2>/dev/null
        rm -f "$f"
    fi
}

# ----------------------------------------------------------------------------
# NTP / port 123 note
# Windows runs w32time as a *server* that squats on UDP 123, so the PS1
# scripts stop it. macOS's time sync (`timed`) is a client only — it does
# not listen on UDP 123 — so there is nothing to stop here. Port 123 is
# normally free on macOS out of the box.
# ----------------------------------------------------------------------------
note_ntp_status() {
    echo "[i] macOS does not run an NTP server, so port 123 is normally free (no w32time equivalent needed)."
}

# ----------------------------------------------------------------------------
# Ethernet adapter detection (equivalent of the PS1 Get-NetAdapter filter).
# Emits "<friendly name>|<bsd device>" lines, e.g. "USB 10/100/1000 LAN|en5",
# skipping Wi-Fi, Bluetooth, Thunderbolt Bridge and iPhone/iPad (personal
# hotspot tethering) hardware ports.
# ----------------------------------------------------------------------------
list_ethernet_devices() {
    networksetup -listallhardwareports 2>/dev/null | awk '
        /^Hardware Port:/ { port=$0; sub(/^Hardware Port: /,"",port) }
        /^Device:/ { dev=$0; sub(/^Device: /,"",dev); print port "|" dev }
    ' | grep -viE '^(Wi-Fi|AirPort|Bluetooth|Thunderbolt Bridge|iPhone|iPad)'
}

is_device_active() {
    ifconfig "$1" 2>/dev/null | grep -q "status: active"
}

# Interactive-aware adapter picker. All prompts/status go to stderr so the
# caller can safely capture just the device name via command substitution:
#   dev="$(select_ethernet_device)" || exit 1
select_ethernet_device() {
    local entries=() line port dev stat choice active_idx=-1 i
    while IFS= read -r line; do
        [ -z "$line" ] && continue
        entries+=("$line")
    done < <(list_ethernet_devices)

    if [ "${#entries[@]}" -eq 0 ]; then
        echo "[!] ERROR: No wired or USB-to-Ethernet adapter found!" >&2
        echo "    Please connect your USB-to-Ethernet adapter or Ethernet cable and re-run." >&2
        return 1
    fi

    if [ "${#entries[@]}" -eq 1 ]; then
        port="${entries[0]%%|*}"; dev="${entries[0]#*|}"
        echo "[+] Automatically selected Ethernet Adapter: $dev ($port)" >&2
        echo "$dev"
        return 0
    fi

    echo "" >&2
    echo "==========================================================" >&2
    echo "Multiple Ethernet adapters detected (${#entries[@]} found):" >&2
    echo "==========================================================" >&2
    for i in "${!entries[@]}"; do
        port="${entries[$i]%%|*}"; dev="${entries[$i]#*|}"
        if is_device_active "$dev"; then
            stat="Up (Cable Connected)"
            [ "$active_idx" -eq -1 ] && active_idx=$i
        else
            stat="Down"
        fi
        printf "  [%d] %s (%s) - %s\n" "$((i + 1))" "$dev" "$port" "$stat" >&2
    done
    [ "$active_idx" -eq -1 ] && active_idx=0
    echo "" >&2
    choice=""
    if { exec 3<>/dev/tty; } 2>/dev/null; then
        read -r -p "Select adapter connected to your Jio STB [1-${#entries[@]}, default $((active_idx + 1))]: " choice <&3 2>/dev/null
        exec 3<&- 2>/dev/null
    fi
    if ! [[ "$choice" =~ ^[0-9]+$ ]] || [ "$choice" -lt 1 ] || [ "$choice" -gt "${#entries[@]}" ]; then
        choice=$((active_idx + 1))
    fi
    port="${entries[$((choice - 1))]%%|*}"; dev="${entries[$((choice - 1))]#*|}"
    echo "[+] Selected Ethernet Adapter: $dev ($port)" >&2
    echo "$dev"
}

# ----------------------------------------------------------------------------
# IP configuration (equivalent of Set-NetIPInterface / New-NetIPAddress).
# ----------------------------------------------------------------------------

# Find the network service name (as shown in System Settings > Network)
# that owns a given BSD device name, e.g. en5 -> "USB 10/100/1000 LAN".
network_service_for_device() {
    local dev="$1"
    networksetup -listnetworkserviceorder 2>/dev/null | awk -v d="$dev" '
        /^\([0-9]+\)/ { name=$0; sub(/^\([0-9]+\) /, "", name); next }
        $0 ~ "Device: " d "\\)" { print name; exit }
    '
}

# Assign a static primary IPv4 address + netmask to an interface. Prefers
# networksetup (survives interface re-enumeration better) and falls back to
# raw ifconfig if the device has no named network service yet.
configure_static_ip() {
    local dev="$1" ip="$2" mask="${3:-255.255.255.0}"
    local service
    service="$(network_service_for_device "$dev")"
    if [ -n "$service" ]; then
        networksetup -setmanual "$service" "$ip" "$mask" "$ip" >/dev/null 2>&1
    fi
    # Always also set it directly — harmless if networksetup already did it,
    # and it's the only option for devices with no configured service yet.
    ifconfig "$dev" inet "$ip" netmask "$mask" >/dev/null 2>&1
}

# Add a /32 alias IP on an interface (equivalent of New-NetIPAddress -PrefixLength 32).
# Used so STB requests to the real ACS / Google connectivity-check IPs land on this Mac.
add_ip_alias() {
    local dev="$1" ip="$2"
    ifconfig "$dev" alias "$ip" 255.255.255.255 >/dev/null 2>&1
}

remove_ip_alias() {
    local dev="$1" ip="$2"
    ifconfig "$dev" -alias "$ip" >/dev/null 2>&1
}

# ----------------------------------------------------------------------------
# Firewall note
# macOS's Application Firewall (System Settings > Network > Firewall) is
# off by default. If the user has turned it on, the first time python3
# listens on a socket macOS shows a one-time "Do you want the application
# python3 to accept incoming network connections?" prompt — click Allow.
# There is no CLI equivalent of New-NetFirewallRule for scripting this
# automatically without disabling System Integrity Protection, so we only
# document it.
# ----------------------------------------------------------------------------
note_firewall_status() {
    echo "[i] If macOS Firewall is enabled (System Settings > Network > Firewall) you may see a"
    echo "    one-time \"Allow incoming connections for python3?\" prompt — click Allow."
}

# ----------------------------------------------------------------------------
# Run a python script in its own Terminal window for live, separate logging
# (equivalent of Start-Process ... run-acs-window.bat opening a new console).
# Falls back to a background process logging to a file if Terminal.app /
# osascript is unavailable (e.g. running over SSH).
# ----------------------------------------------------------------------------
run_in_new_terminal_window() {
    local title="$1"; shift
    local workdir="$1"; shift
    local cmd="$*"
    if command -v osascript >/dev/null 2>&1; then
        osascript >/dev/null 2>&1 <<EOF
tell application "Terminal"
    activate
    do script "cd $(printf '%q' "$workdir") && printf '\\\\033]0;%s\\\\007' $(printf '%q' "$title") && $cmd"
end tell
EOF
        return $?
    fi
    echo "[i] Terminal.app not available — running '$title' in the background. Logs: $workdir/${title// /_}.log"
    ( cd "$workdir" && eval "$cmd" ) >"$workdir/${title// /_}.log" 2>&1 &
}

export JIOSTB_MAC_LIB_DIR JIOSTB_ROOT
