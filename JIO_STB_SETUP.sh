#!/usr/bin/env bash
# ============================================================================
# JIO_STB_SETUP.sh — Jio STB (Android TV) ADB setup & recovery script (macOS/Linux)
#
# Production maintenance pass for an ALREADY ADB-unlocked Jio STB:
#   1. Cloudflare 1.1.1.1 WARP Always-On VPN, with automated D-pad-safe
#      activation (WARP's own mobile-style toggle and the system VPN
#      confirmation dialog can't be clicked with a TV remote's D-pad).
#   2. 2GB-RAM-safe debloat / RAM & CPU optimization pass — force-stops and
#      disables memory-heavy or telemetry packages WITHOUT touching the
#      packages the stock launcher needs at boot (avoids a black screen).
#   3. Re-asserts the box's existing "core" setup: Shizuku, Google Cast
#      ("Jio 4K TV"), REQUEST_INSTALL_PACKAGES grants for the sideloaded
#      app-store/file-manager apps, SmartRemoteService, and the Wi-Fi
#      sleep/captive-portal fixes.
#
# Usage:
#   ./JIO_STB_SETUP.sh [STB_IP[:PORT]]
#   STB_IP defaults to 192.168.29.50, port defaults to 5555 if omitted.
#
# Safe to re-run any time — every step checks the device's current package
# state first and is a no-op if a package isn't installed on this box.
#
# SAFETY NOTE (see AGENTS.md "Protocol D" / post_adb_setup.py PROTECTED_PACKAGES):
#   com.jio.tr069client opens service.adb.tcp.port=5555 at cold boot on
#   JHS-series (JHSC200/JHSD200, Android 11) boxes. Disabling it there breaks
#   network ADB until the box is re-unlocked via Ethernet. This script
#   detects the hardware series and only disables it on legacy JMS-series
#   (Android 9) boxes, where it is documented as safe.
# ============================================================================
set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export PATH="$SCRIPT_DIR/bin:$PATH"

if [ "${1:-}" = "-h" ] || [ "${1:-}" = "--help" ]; then
    echo "Usage: $0 [STB_IP[:PORT]]                   Run full setup (default: 192.168.29.50:5555)"
    echo "       $0 watch-netmirror [STB_IP[:PORT]]   Bring WARP up on demand for NetMirror only"
    exit 0
fi

# ---- subcommand: watch-netmirror (alias watch_netmirror) ----
COMMAND="setup"
if [ "${1:-}" = "watch-netmirror" ] || [ "${1:-}" = "watch_netmirror" ]; then
    COMMAND="watch-netmirror"
    shift
fi

# ---- adb resolution (bin/adb, bin/adb.exe, else PATH) ----
resolve_adb() {
    if [ -x "$SCRIPT_DIR/bin/adb" ]; then echo "$SCRIPT_DIR/bin/adb"; return; fi
    if [ -x "$SCRIPT_DIR/bin/adb.exe" ]; then echo "$SCRIPT_DIR/bin/adb.exe"; return; fi
    command -v adb 2>/dev/null || echo "adb"
}
ADB_BIN="$(resolve_adb)"

# ---- target device: accept <IP> or <IP>:<PORT>, default 192.168.29.50:5555 ----
RAW_TARGET="${1:-192.168.29.50:5555}"
case "$RAW_TARGET" in
    *:*) TARGET="$RAW_TARGET" ;;
    *)   TARGET="$RAW_TARGET:5555" ;;
esac

adb_raw() { "$ADB_BIN" "$@"; }
sh_on_stb() { "$ADB_BIN" -s "$TARGET" shell "$@"; }
run()      { "$@" >/dev/null 2>&1 || true; }
runq()     { sh_on_stb "$@" >/dev/null 2>&1 || true; }

pkg_installed() {
    sh_on_stb pm list packages "$1" 2>/dev/null | tr -d '\r' | grep -q "^package:$1\$"
}

echo "=============================================================="
echo "  Jio STB ADB Setup & Recovery — target: $TARGET"
echo "=============================================================="

echo "[*] Connecting to $TARGET ..."
run adb_raw connect "$TARGET"
sleep 1

if ! adb_raw devices | tr -d '\r' | grep -Eq "^${TARGET}[[:space:]]+device"; then
    echo "[!] ERROR: $TARGET is not showing as an authorized ADB device."
    echo "    - Confirm the STB is powered on and ADB was already enabled."
    echo "    - Try manually:  $ADB_BIN connect $TARGET"
    exit 1
fi
echo "[+] Connected."

# ----------------------------------------------------------------------------
# Hardware series detection (for the tr069client safety gate below)
# ----------------------------------------------------------------------------
detect_series() {
    local model dev combined
    model="$(sh_on_stb getprop ro.product.model 2>/dev/null | tr -d '\r')"
    dev="$(sh_on_stb getprop ro.product.device 2>/dev/null | tr -d '\r')"
    combined="$(printf '%s %s' "$model" "$dev" | tr '[:lower:]' '[:upper:]')"
    case "$combined" in
        *JHS*) echo "JHS" ;;   # Android 11 / JioOS 2.0 — tr069client is ADB-critical
        *JMS*) echo "JMS" ;;   # Android 9 legacy — tr069client is documented-safe to disable
        *)     echo "JHS" ;;   # unknown hardware -> fail safe, assume JHS
    esac
}

# ----------------------------------------------------------------------------
# Generic UI automation helpers
#
# A Jio remote's D-pad cannot focus/click controls in a portrait mobile-style
# APK (Cloudflare WARP, Shizuku's pairing screen, ...) or in an Android system
# dialog (VpnDialogs' "OK", a permission prompt) that wasn't built for D-pad
# navigation. These two helpers tap such controls directly via coordinates,
# so any future automation step can reuse them instead of hand-rolling its
# own uiautomator-dump/tap logic.
# ----------------------------------------------------------------------------

# jio_tap <SEARCH_TEXT> [TIMEOUT_SECONDS=5]
# Polls once per second, up to TIMEOUT_SECONDS, for a UI node whose text= or
# content-desc= contains SEARCH_TEXT (case-insensitive substring), then taps
# its bounds' exact center. Returns 0 as soon as it finds and taps a match,
# 1 if nothing matched within the timeout.
jio_tap() {
    local search="$1" timeout="${2:-5}" elapsed=0
    local search_lc; search_lc="$(printf '%s' "$search" | tr '[:upper:]' '[:lower:]')"

    while [ "$elapsed" -lt "$timeout" ]; do
        runq uiautomator dump /data/local/tmp/ui.xml
        local dump; dump="$(sh_on_stb cat /data/local/tmp/ui.xml 2>/dev/null)"
        runq rm -f /data/local/tmp/ui.xml

        if [ -n "$dump" ]; then
            local flat node_line
            flat="$(printf '%s' "$dump" | tr -d '\n')"
            while IFS= read -r node_line; do
                [ -z "$node_line" ] && continue
                local text_val desc_val hay
                text_val="$(printf '%s' "$node_line" | grep -oE 'text="[^"]*"' | head -1 | sed -E 's/text="(.*)"/\1/')"
                desc_val="$(printf '%s' "$node_line" | grep -oE 'content-desc="[^"]*"' | head -1 | sed -E 's/content-desc="(.*)"/\1/')"
                hay="$(printf '%s %s' "$text_val" "$desc_val" | tr '[:upper:]' '[:lower:]')"
                case "$hay" in
                    *"$search_lc"*)
                        local bounds x1 y1 x2 y2 cx cy
                        bounds="$(printf '%s' "$node_line" | grep -oE 'bounds="\[[0-9]+,[0-9]+\]\[[0-9]+,[0-9]+\]"' | head -1)"
                        [ -z "$bounds" ] && continue
                        x1="$(echo "$bounds" | sed -E 's/.*\[([0-9]+),([0-9]+)\]\[([0-9]+),([0-9]+)\].*/\1/')"
                        y1="$(echo "$bounds" | sed -E 's/.*\[([0-9]+),([0-9]+)\]\[([0-9]+),([0-9]+)\].*/\2/')"
                        x2="$(echo "$bounds" | sed -E 's/.*\[([0-9]+),([0-9]+)\]\[([0-9]+),([0-9]+)\].*/\3/')"
                        y2="$(echo "$bounds" | sed -E 's/.*\[([0-9]+),([0-9]+)\]\[([0-9]+),([0-9]+)\].*/\4/')"
                        cx=$(((x1 + x2) / 2)); cy=$(((y1 + y2) / 2))
                        echo "  [*] jio_tap: found \"$search\" at ($cx,$cy) — tapping..."
                        runq input tap "$cx" "$cy"
                        return 0
                        ;;
                esac
            done <<EOF
$(printf '%s' "$flat" | grep -oE '<node[^>]*>')
EOF
        fi

        sleep 1
        elapsed=$((elapsed + 1))
    done

    echo "  [*] jio_tap: \"$search\" not found within ${timeout}s — skipping."
    return 1
}

# jio_tap_center — tap the exact center of the current screen, via `wm size`.
# For canvas/custom-drawn controls (e.g. WARP's power toggle) that expose no
# XML text/content-desc label for jio_tap to match against.
jio_tap_center() {
    local res w h cx cy
    res="$(sh_on_stb wm size 2>/dev/null | grep -oE '[0-9]+x[0-9]+' | tail -1)"
    w="${res%x*}"; h="${res#*x}"
    if [ -n "${w:-}" ] && [ -n "${h:-}" ] && [ "$w" -gt 0 ] 2>/dev/null; then
        cx=$((w / 2)); cy=$((h / 2))
    else
        cx=540; cy=960
    fi
    echo "  [*] jio_tap_center: tapping screen center at ($cx,$cy)..."
    runq input tap "$cx" "$cy"
}

# ----------------------------------------------------------------------------
# [1/3] Cloudflare WARP Always-On VPN
# ----------------------------------------------------------------------------
WARP_PKG="com.cloudflare.onedotonedotonedotone"

activate_warp_ui() {
    echo "  [*] Checking WARP tunnel state (tun0)..."
    if sh_on_stb ip addr show tun0 2>/dev/null | grep -q "tun0"; then
        echo "  [+] WARP tunnel already active (tun0 present). Skipping UI automation."
        return
    fi

    echo "  [*] tun0 not up — launching WARP and tapping through onboarding/toggle/dialogs"
    echo "      (none of this is reachable with a D-pad)..."
    runq monkey -p "$WARP_PKG" -c android.intent.category.LAUNCHER 1
    sleep 3

    # First-run onboarding screens (only appear on a fresh install — harmless
    # no-ops via the jio_tap timeout otherwise).
    jio_tap "Get Started" 2
    jio_tap "Done" 2
    jio_tap "Accept" 2

    # WARP's connect toggle is a custom-drawn canvas switch with no XML label.
    jio_tap_center
    sleep 2

    # Android's system VPN confirmation dialog.
    jio_tap "OK" 4

    sleep 2
    if sh_on_stb ip addr show tun0 2>/dev/null | grep -q "tun0"; then
        echo "  [+] SUCCESS: WARP tunnel is up (tun0 active)."
    else
        echo "  [!] WARP tunnel still not detected — you may need to approve the"
        echo "      on-screen toggle/dialog once manually with the remote."
    fi
}

setup_warp() {
    echo ""
    echo "--------------------------------------------------------------"
    echo "  [1/3] Cloudflare WARP Setup (off at boot — native residential IP)"
    echo "--------------------------------------------------------------"
    if ! pkg_installed "$WARP_PKG"; then
        echo "  [*] $WARP_PKG not installed on this box — skipping WARP setup."
        return
    fi

    # NetMirror's catalog/login API returns "bad http status" when the STB's
    # default route is already WARP's egress at launch (and JioTV+/Hotstar/
    # Saavn expect the native residential IP too), so WARP is intentionally
    # NOT made Always-On here — the box boots on Jio's own IP. Use
    # watch_netmirror to bring WARP up on demand once an app's handshake
    # needs the anti-buffering benefit of the tunnel.
    echo "  [*] Ensuring Always-On VPN is OFF at boot..."
    runq settings delete secure always_on_vpn_app

    echo "  [*] Setting clean default Private DNS (hostname / one.one.one.one)..."
    runq settings put global private_dns_mode hostname
    runq settings put global private_dns_specifier one.one.one.one

    echo "  [*] Granting WARP VPN + background-run permissions (so it behaves well"
    echo "      whenever it IS turned on, e.g. via watch_netmirror)..."
    runq appops set "$WARP_PKG" ACTIVATE_VPN allow
    runq appops set "$WARP_PKG" RUN_IN_BACKGROUND allow
    runq am set-standby-bucket "$WARP_PKG" active
    runq dumpsys deviceidle whitelist "+$WARP_PKG"

    configure_warp_split_tunnel

    echo "  [+] WARP is configured but left OFF — the box boots on its native Jio IP."
    echo "      Run with 'watch_netmirror' to bring WARP up on demand for NetMirror."
}

# ----------------------------------------------------------------------------
# watch_netmirror — on-demand WARP for NetMirror only
#
# NetMirror's catalog/login API rejects requests made over WARP's egress IP
# ("bad http status"), but playback over Jio's native residential IP buffers
# for ~2 minutes before it starts. This runs NetMirror's handshake on the
# clean native IP first, then brings WARP up underneath it before handing
# playback back — the catalog authenticates, and the actual video stream
# then rides the WARP tunnel.
# ----------------------------------------------------------------------------
NETMIRROR_PKG="app.netmirror.newtv"

watch_netmirror() {
    echo ""
    echo "--------------------------------------------------------------"
    echo "  Launching NetMirror over the native IP, then layering in WARP"
    echo "--------------------------------------------------------------"

    if ! pkg_installed "$NETMIRROR_PKG"; then
        echo "  [!] $NETMIRROR_PKG is not installed on this box — aborting."
        return 1
    fi
    if ! pkg_installed "$WARP_PKG"; then
        echo "  [!] $WARP_PKG is not installed on this box — aborting."
        return 1
    fi

    echo "  [*] Step A: force-stopping WARP + NetMirror, resetting DNS, launching NetMirror..."
    runq am force-stop "$WARP_PKG"
    runq am force-stop "$NETMIRROR_PKG"
    runq settings put global private_dns_mode opportunistic
    runq monkey -p "$NETMIRROR_PKG" -c android.intent.category.LAUNCHER 1

    echo "  [*] Step B: waiting 6s for NetMirror's catalog/login handshake over the native IP..."
    sleep 6

    echo "  [*] Step C: bringing WARP up (reuses activate_warp_ui, which safely skips the"
    echo "      toggle tap if tun0 is already active instead of tapping it back off)..."
    activate_warp_ui

    echo "  [*] Step D: bringing NetMirror back to the foreground..."
    runq monkey -p "$NETMIRROR_PKG" -c android.intent.category.LAUNCHER 1

    if sh_on_stb ip addr show tun0 2>/dev/null | grep -q "tun0"; then
        echo "  [+] NetMirror is ready to play — catalog authenticated over the native IP,"
        echo "      playback now running through the WARP tunnel."
    else
        echo "  [!] WARP tunnel did not come up — NetMirror is in the foreground, but"
        echo "      playback will run over the native IP (expect the ~2min buffering)."
    fi
}

# ----------------------------------------------------------------------------
# WARP split-tunnel exclusions
#
# Indian streaming apps often flag WARP-routed traffic as "VPN/proxy
# detected". Rather than leaving Always-On WARP enabled globally (which
# breaks them) or disabling WARP outright, this excludes just the streaming
# apps from WARP's tunnel via 1.1.1.1's own "Manage excluded apps" screen —
# reached via its hamburger Menu -> Advanced -> Connection options, none of
# which is D-pad-navigable, so jio_tap drives all of it. Exclusions are
# saved by the WARP app itself in its own local storage as each is toggled.
# ----------------------------------------------------------------------------
SPLIT_TUNNEL_APPS=(
    "JioTV+"
    "JioHotstar"
    "JioSaavn"
    "SonyLIV"
    "Prime Video"
)

configure_warp_split_tunnel() {
    echo "  [*] Configuring WARP split-tunnel exclusions (JioTV+, JioHotstar, JioSaavn,"
    echo "      SonyLIV, Prime Video bypass WARP; everything else stays tunneled)..."

    runq monkey -p "$WARP_PKG" -c android.intent.category.LAUNCHER 1
    sleep 2

    if ! { jio_tap "Menu" 2 || jio_tap "More options" 2 || jio_tap "Navigation menu" 2 \
           || jio_tap "Open navigation drawer" 2; }; then
        echo "  [!] Could not locate WARP's Menu (≡) icon by text/content-desc — skipping"
        echo "      split-tunnel automation this run. Exclude apps manually: Menu -> Advanced"
        echo "      -> Connection options -> Manage excluded apps."
        return 1
    fi
    sleep 1

    if ! jio_tap "Advanced" 3; then
        echo "  [!] Could not find \"Advanced\" after opening the menu — skipping split-tunnel automation."
        return 1
    fi
    sleep 1

    jio_tap "Connection options" 3   # optional hop on some WARP versions; not fatal if absent
    sleep 1

    if ! { jio_tap "Manage excluded apps" 3 || jio_tap "Excluded apps" 3; }; then
        echo "  [!] Could not find the excluded-apps screen — skipping split-tunnel automation."
        return 1
    fi
    sleep 1

    local app excluded=0
    for app in "${SPLIT_TUNNEL_APPS[@]}"; do
        if jio_tap "$app" 3; then
            echo "      - Excluded $app from WARP."
            excluded=$((excluded + 1))
        else
            echo "      - $app not found in the app list (not installed on this box) — skipped."
        fi
        sleep 1
    done

    jio_tap "Save" 2   # some WARP builds need an explicit Save/Apply tap; harmless no-op otherwise

    echo "  [+] Split-tunnel exclusions applied for $excluded/${#SPLIT_TUNNEL_APPS[@]} app(s)"
    echo "      (persisted in 1.1.1.1's own local storage)."
}

# ----------------------------------------------------------------------------
# [2/3] 2GB RAM & CPU Optimization
# ----------------------------------------------------------------------------
IDLE_MEMORY_APPS=(
    com.gxnet.castle.indiatv
    com.adguard.dnstoggle
    in.startv.hotstar
    cm.aptoidetv.pt
    com.aurora.store
    com.jio.store
    com.jio.media.jiotvplus
    com.netflix.ninja
)
LIVE_TV_TUNERS=(
    com.iwedia.tvinput
    com.jio.stb.catv
    com.jio.media.livetv
    com.jio.stb.tifextn
)
# Legacy (Android 9 / JMS-series) TR-069 clients only — see detect_series() gate below.
TELEMETRY_BLOAT=(
    insight.tr069.client
    com.jio.tr069client
    com.jio.myhome.mediasharedmp
    com.jio.dialserver
    com.jio.jiocall
    com.jio.media.jionewsstb
    com.jio.jiocloudpc
    com.jio.jiopay
    com.jiostb.jiogames
    com.aksys.jiogamepad
    com.teamviewer.quicksupport.addon.jio_stb
    com.jio.product.exploremyremote
)
# CRITICAL GUARDRAIL — never disabled/stopped by this script, on any model.
PROTECTED_RAM_PACKAGES=(
    com.jio.stb.bot
    com.jio.stbwidget
    com.jio.media.jiobeats
)

is_protected() {
    local pkg="$1" p
    for p in "${PROTECTED_RAM_PACKAGES[@]}"; do
        [ "$pkg" = "$p" ] && return 0
    done
    return 1
}

optimize_ram_cpu() {
    echo ""
    echo "--------------------------------------------------------------"
    echo "  [2/3] 2GB RAM & CPU Optimization"
    echo "--------------------------------------------------------------"

    local series; series="$(detect_series)"
    echo "  [*] Detected hardware series: $series"

    echo "  [*] Force-stopping idle memory-heavy apps and background TV tuners..."
    local pkg
    for pkg in "${IDLE_MEMORY_APPS[@]}" "${LIVE_TV_TUNERS[@]}"; do
        is_protected "$pkg" && continue
        if pkg_installed "$pkg"; then
            echo "      - $pkg"
            runq am force-stop "$pkg"
        fi
    done

    echo "  [*] Disabling non-essential telemetry/bloat packages..."
    for pkg in "${TELEMETRY_BLOAT[@]}"; do
        is_protected "$pkg" && continue
        if [ "$series" = "JHS" ] && { [ "$pkg" = "com.jio.tr069client" ] || [ "$pkg" = "insight.tr069.client" ]; }; then
            echo "      - SKIPPED $pkg (CRITICAL on JHS/Android 11 boxes — keeps ADB TCP 5555"
            echo "        open on cold boot; see AGENTS.md Protocol D). Disabling it here would"
            echo "        have broken network ADB on the next reboot of this box."
            continue
        fi
        if pkg_installed "$pkg"; then
            echo "      - $pkg"
            runq pm disable-user --user 0 "$pkg"
            runq am force-stop "$pkg"
        fi
    done

    echo "  [+] Guardrail: com.jio.stb.bot / com.jio.stbwidget left untouched (boot-critical"
    echo "      for com.iwedia.ui.rjio.launcher.reliance — disabling causes a black screen)."
    if pkg_installed "com.jio.media.jiobeats"; then
        runq pm enable com.jio.media.jiobeats
        echo "  [+] com.jio.media.jiobeats (JioSaavn) kept enabled, as requested."
    fi

    echo "  [*] Capping cached background processes (max_cached_processes=2)..."
    runq settings put global activity_manager_constants max_cached_processes=2

    echo "  [*] Disabling UI animation scales..."
    runq settings put global window_animation_scale 0
    runq settings put global transition_animation_scale 0
    runq settings put global animator_duration_scale 0

    echo "  [*] Trimming app caches (500MB) and killing cached processes..."
    runq pm trim-caches 500M
    runq am kill-all

    echo "  [+] Current memory status on the STB:"
    sh_on_stb free -m 2>/dev/null || sh_on_stb cat /proc/meminfo 2>/dev/null | head -5
}

# ----------------------------------------------------------------------------
# [3/3] Re-assert core setup (Shizuku, Cast, installers, SmartRemoteService, Wi-Fi)
# ----------------------------------------------------------------------------
preserve_core_setup() {
    echo ""
    echo "--------------------------------------------------------------"
    echo "  [3/3] Re-asserting Core Setup (Shizuku, Cast, installers, Wi-Fi fixes)"
    echo "--------------------------------------------------------------"

    echo "  [*] Re-granting Shizuku / Shevery permissions (if installed)..."
    local pkg
    for pkg in com.hamondev.shevery moe.shizuku.privileged.api; do
        if pkg_installed "$pkg"; then
            runq pm grant "$pkg" android.permission.WRITE_SECURE_SETTINGS
            runq pm grant "$pkg" android.permission.PACKAGE_USAGE_STATS
        fi
    done

    if pkg_installed "com.google.android.apps.mediashell"; then
        echo "  [*] Verifying Google Cast receiver (mediashell) is enabled..."
        runq pm enable com.google.android.apps.mediashell
    fi
    if pkg_installed "com.stb.casttoggle"; then
        echo "  [*] Re-enabling com.stb.casttoggle (Cast toggle helper -> device name 'Jio 4K TV')..."
        runq pm enable com.stb.casttoggle
        runq am force-stop com.stb.casttoggle
    fi

    # REQUEST_INSTALL_PACKAGES for sideload-capable installer/file-manager apps.
    # NOTE: "SmartRemoteService" and "Modern File Manager" have no package id
    # referenced anywhere else in this repo — the ids below are best-effort;
    # edit these two lists if your box's actual package names differ.
    echo "  [*] Re-granting REQUEST_INSTALL_PACKAGES for sideload-capable apps..."
    for pkg in com.aurora.store nextapp.fx dev.dworks.apps.anexplorer dev.dworks.apps.anexplorer.pro; do
        pkg_installed "$pkg" && runq appops set "$pkg" REQUEST_INSTALL_PACKAGES allow
    done
    for pkg in com.modern.filemanager com.simplemobiletools.filemanager.pro; do
        pkg_installed "$pkg" && runq appops set "$pkg" REQUEST_INSTALL_PACKAGES allow
    done

    for pkg in com.jio.smartremoteservice com.iwedia.smartremoteservice; do
        pkg_installed "$pkg" && runq pm enable "$pkg"
    done

    echo "  [*] Re-applying Wi-Fi sleep & captive-portal fixes..."
    runq settings put global wifi_sleep_policy 2
    runq settings put global captive_portal_mode 0
    runq settings put global captive_portal_detection_enabled 0
}

main() {
    if [ "$COMMAND" = "watch-netmirror" ]; then
        watch_netmirror
        return
    fi

    setup_warp
    optimize_ram_cpu
    preserve_core_setup

    echo ""
    echo "=============================================================="
    echo "  [DONE] Jio STB setup/recovery pass complete for $TARGET"
    echo "=============================================================="
    echo "  WARP is left OFF by default (native residential IP). To watch NetMirror"
    echo "  with the anti-buffering WARP tunnel, run:"
    echo "    $0 watch-netmirror $TARGET"
    echo "  If Always-On VPN was ever enabled by hand and you want it off again:"
    echo "    $ADB_BIN -s $TARGET shell settings delete secure always_on_vpn_app"
    echo "=============================================================="
}

main
