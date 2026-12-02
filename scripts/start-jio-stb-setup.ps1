<#
.SYNOPSIS
  JIO_STB_SETUP — Jio STB (Android TV) ADB setup & recovery script (Windows mirror).

  Windows counterpart of JIO_STB_SETUP.sh. See that file's header for full
  documentation; this script issues the identical adb/adb-shell commands.

.PARAMETER Arg1
  Either "watch-netmirror" (to run that sub-command only), or the first form of
  <STB_IP>/<STB_IP>:<PORT> (defaults the target to 192.168.29.50:5555 if omitted).

.PARAMETER Arg2
  When Arg1 is "watch-netmirror", the optional <STB_IP>/<STB_IP>:<PORT> target.
#>
param(
    [Parameter(Position = 0)] [string]$Arg1 = "",
    [Parameter(Position = 1)] [string]$Arg2 = ""
)

$ErrorActionPreference = "SilentlyContinue"
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RepoRoot  = Split-Path -Parent $ScriptDir

$Command = "setup"
$Target  = "192.168.29.50:5555"
if ($Arg1 -eq "watch-netmirror" -or $Arg1 -eq "watch_netmirror") {
    $Command = "watch-netmirror"
    if ($Arg2) { $Target = $Arg2 }
} elseif ($Arg1) {
    $Target = $Arg1
}

if ($Target -notmatch ":") { $Target = "$($Target):5555" }

function Resolve-Adb {
    $candidate = Join-Path $RepoRoot "bin\adb.exe"
    if (Test-Path $candidate) { return $candidate }
    $onPath = Get-Command adb.exe -ErrorAction SilentlyContinue
    if ($onPath) { return $onPath.Source }
    return "adb"
}
$AdbBin = Resolve-Adb

function Adb-Raw { & $AdbBin @args }
function Sh-OnStb { & $AdbBin -s $Target shell @args }
function Run-Quiet { Sh-OnStb @args | Out-Null }

function Pkg-Installed($pkg) {
    $out = (Sh-OnStb pm list packages $pkg) -join "`n"
    return $out -match "(?m)^package:$([regex]::Escape($pkg))\s*$"
}

Write-Host "=============================================================="
Write-Host "  Jio STB ADB Setup & Recovery (Windows) — target: $Target"
Write-Host "=============================================================="

Write-Host "[*] Connecting to $Target ..."
Adb-Raw connect $Target | Out-Null
Start-Sleep -Seconds 1

$devices = (Adb-Raw devices) -join "`n"
if ($devices -notmatch [regex]::Escape($Target) + "\s+device") {
    Write-Host "[!] ERROR: $Target is not showing as an authorized ADB device."
    Write-Host "    - Confirm the STB is powered on and ADB was already enabled."
    Write-Host "    - Try manually:  $AdbBin connect $Target"
    exit 1
}
Write-Host "[+] Connected."

# ----------------------------------------------------------------------------
# Hardware series detection (for the tr069client safety gate below)
# ----------------------------------------------------------------------------
function Detect-Series {
    $model = (Sh-OnStb getprop ro.product.model) -join ""
    $dev   = (Sh-OnStb getprop ro.product.device) -join ""
    $combined = "$model $dev".ToUpper()
    if ($combined -match "JHS") { return "JHS" }   # Android 11 / JioOS 2.0 — tr069client is ADB-critical
    if ($combined -match "JMS") { return "JMS" }   # Android 9 legacy — documented-safe to disable
    return "JHS"                                    # unknown hardware -> fail safe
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

# Invoke-JioTap <SearchText> [TimeoutSeconds=5]
# Polls once per second, up to TimeoutSeconds, for a UI node whose text= or
# content-desc= contains SearchText (case-insensitive substring), then taps
# its bounds' exact center. Returns $true as soon as it finds and taps a
# match, $false if nothing matched within the timeout.
function Invoke-JioTap {
    param([string]$SearchText, [int]$TimeoutSeconds = 5)

    $elapsed = 0
    while ($elapsed -lt $TimeoutSeconds) {
        Run-Quiet uiautomator dump /data/local/tmp/ui.xml
        $dump = (Sh-OnStb cat /data/local/tmp/ui.xml) -join ""
        Run-Quiet rm -f /data/local/tmp/ui.xml

        if ($dump) {
            $nodeMatches = [regex]::Matches($dump, '<node[^>]*>')
            foreach ($m in $nodeMatches) {
                $node = $m.Value
                $textVal = ""; $descVal = ""
                if ($node -match 'text="([^"]*)"') { $textVal = $Matches[1] }
                if ($node -match 'content-desc="([^"]*)"') { $descVal = $Matches[1] }
                $hay = "$textVal $descVal"
                if ($hay -match [regex]::Escape($SearchText)) {
                    if ($node -match 'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"') {
                        $x1 = [int]$Matches[1]; $y1 = [int]$Matches[2]
                        $x2 = [int]$Matches[3]; $y2 = [int]$Matches[4]
                        $cx = [int](($x1 + $x2) / 2); $cy = [int](($y1 + $y2) / 2)
                        Write-Host "  [*] Invoke-JioTap: found `"$SearchText`" at ($cx,$cy) — tapping..."
                        Run-Quiet input tap $cx $cy
                        return $true
                    }
                }
            }
        }
        Start-Sleep -Seconds 1
        $elapsed++
    }

    Write-Host "  [*] Invoke-JioTap: `"$SearchText`" not found within ${TimeoutSeconds}s — skipping."
    return $false
}

# Invoke-JioTapCenter — tap the exact center of the current screen, via `wm size`.
# For canvas/custom-drawn controls (e.g. WARP's power toggle) that expose no
# XML text/content-desc label for Invoke-JioTap to match against.
function Invoke-JioTapCenter {
    $sizeOut = (Sh-OnStb wm size) -join "`n"
    $cx = 540; $cy = 960
    if ($sizeOut -match "(\d+)x(\d+)") {
        $w = [int]$Matches[1]; $h = [int]$Matches[2]
        if ($w -gt 0 -and $h -gt 0) { $cx = [int]($w / 2); $cy = [int]($h / 2) }
    }
    Write-Host "  [*] Invoke-JioTapCenter: tapping screen center at ($cx,$cy)..."
    Run-Quiet input tap $cx $cy
}

# ----------------------------------------------------------------------------
# [1/3] Cloudflare WARP Always-On VPN
# ----------------------------------------------------------------------------
$WarpPkg = "com.cloudflare.onedotonedotonedotone"

function Activate-WarpUi {
    Write-Host "  [*] Checking WARP tunnel state (tun0)..."
    $tun = (Sh-OnStb ip addr show tun0) -join "`n"
    if ($tun -match "tun0") {
        Write-Host "  [+] WARP tunnel already active (tun0 present). Skipping UI automation."
        return
    }

    Write-Host "  [*] tun0 not up — launching WARP and tapping through onboarding/toggle/dialogs"
    Write-Host "      (none of this is reachable with a D-pad)..."
    Run-Quiet monkey -p $WarpPkg -c android.intent.category.LAUNCHER 1
    Start-Sleep -Seconds 3

    # First-run onboarding screens (only appear on a fresh install — harmless
    # no-ops via the Invoke-JioTap timeout otherwise).
    Invoke-JioTap "Get Started" 2 | Out-Null
    Invoke-JioTap "Done" 2 | Out-Null
    Invoke-JioTap "Accept" 2 | Out-Null

    # WARP's connect toggle is a custom-drawn canvas switch with no XML label.
    Invoke-JioTapCenter
    Start-Sleep -Seconds 2

    # Android's system VPN confirmation dialog.
    Invoke-JioTap "OK" 4 | Out-Null

    Start-Sleep -Seconds 2
    $tunAfter = (Sh-OnStb ip addr show tun0) -join "`n"
    if ($tunAfter -match "tun0") {
        Write-Host "  [+] SUCCESS: WARP tunnel is up (tun0 active)."
    } else {
        Write-Host "  [!] WARP tunnel still not detected — you may need to approve the"
        Write-Host "      on-screen toggle/dialog once manually with the remote."
    }
}

function Setup-Warp {
    Write-Host ""
    Write-Host "--------------------------------------------------------------"
    Write-Host "  [1/3] Cloudflare WARP Setup (off at boot — native residential IP)"
    Write-Host "--------------------------------------------------------------"
    if (-not (Pkg-Installed $WarpPkg)) {
        Write-Host "  [*] $WarpPkg not installed on this box — skipping WARP setup."
        return
    }

    # NetMirror's catalog/login API returns "bad http status" when the STB's
    # default route is already WARP's egress at launch (and JioTV+/Hotstar/
    # Saavn expect the native residential IP too), so WARP is intentionally
    # NOT made Always-On here — the box boots on Jio's own IP. Use
    # watch-netmirror to bring WARP up on demand once an app's handshake
    # needs the anti-buffering benefit of the tunnel.
    Write-Host "  [*] Ensuring Always-On VPN is OFF at boot..."
    Run-Quiet settings delete secure always_on_vpn_app

    Write-Host "  [*] Setting clean default Private DNS (hostname / one.one.one.one)..."
    Run-Quiet settings put global private_dns_mode hostname
    Run-Quiet settings put global private_dns_specifier one.one.one.one

    Write-Host "  [*] Granting WARP VPN + background-run permissions (so it behaves well"
    Write-Host "      whenever it IS turned on, e.g. via watch-netmirror)..."
    Run-Quiet appops set $WarpPkg ACTIVATE_VPN allow
    Run-Quiet appops set $WarpPkg RUN_IN_BACKGROUND allow
    Run-Quiet am set-standby-bucket $WarpPkg active
    Run-Quiet dumpsys deviceidle whitelist "+$WarpPkg"

    Set-WarpSplitTunnel

    Write-Host "  [+] WARP is configured but left OFF — the box boots on its native Jio IP."
    Write-Host "      Run with 'watch-netmirror' to bring WARP up on demand for NetMirror."
}

# ----------------------------------------------------------------------------
# Watch-NetMirror — on-demand WARP for NetMirror only
#
# NetMirror's catalog/login API rejects requests made over WARP's egress IP
# ("bad http status"), but playback over Jio's native residential IP buffers
# for ~2 minutes before it starts. This runs NetMirror's handshake on the
# clean native IP first, then brings WARP up underneath it before handing
# playback back — the catalog authenticates, and the actual video stream
# then rides the WARP tunnel.
# ----------------------------------------------------------------------------
$NetMirrorPkg = "app.netmirror.newtv"

function Watch-NetMirror {
    Write-Host ""
    Write-Host "--------------------------------------------------------------"
    Write-Host "  Launching NetMirror over the native IP, then layering in WARP"
    Write-Host "--------------------------------------------------------------"

    if (-not (Pkg-Installed $NetMirrorPkg)) {
        Write-Host "  [!] $NetMirrorPkg is not installed on this box — aborting."
        return
    }
    if (-not (Pkg-Installed $WarpPkg)) {
        Write-Host "  [!] $WarpPkg is not installed on this box — aborting."
        return
    }

    Write-Host "  [*] Step A: force-stopping WARP + NetMirror, resetting DNS, launching NetMirror..."
    Run-Quiet am force-stop $WarpPkg
    Run-Quiet am force-stop $NetMirrorPkg
    Run-Quiet settings put global private_dns_mode opportunistic
    Run-Quiet monkey -p $NetMirrorPkg -c android.intent.category.LAUNCHER 1

    Write-Host "  [*] Step B: waiting 6s for NetMirror's catalog/login handshake over the native IP..."
    Start-Sleep -Seconds 6

    Write-Host "  [*] Step C: bringing WARP up (reuses Activate-WarpUi, which safely skips the"
    Write-Host "      toggle tap if tun0 is already active instead of tapping it back off)..."
    Activate-WarpUi

    Write-Host "  [*] Step D: bringing NetMirror back to the foreground..."
    Run-Quiet monkey -p $NetMirrorPkg -c android.intent.category.LAUNCHER 1

    $tunAfter = (Sh-OnStb ip addr show tun0) -join "`n"
    if ($tunAfter -match "tun0") {
        Write-Host "  [+] NetMirror is ready to play — catalog authenticated over the native IP,"
        Write-Host "      playback now running through the WARP tunnel."
    } else {
        Write-Host "  [!] WARP tunnel did not come up — NetMirror is in the foreground, but"
        Write-Host "      playback will run over the native IP (expect the ~2min buffering)."
    }
}

# ----------------------------------------------------------------------------
# WARP split-tunnel exclusions
#
# Indian streaming apps often flag WARP-routed traffic as "VPN/proxy
# detected". Rather than leaving Always-On WARP enabled globally (which
# breaks them) or disabling WARP outright, this excludes just the streaming
# apps from WARP's tunnel via 1.1.1.1's own "Manage excluded apps" screen —
# reached via its hamburger Menu -> Advanced -> Connection options, none of
# which is D-pad-navigable, so Invoke-JioTap drives all of it. Exclusions
# are saved by the WARP app itself in its own local storage as each is
# toggled.
# ----------------------------------------------------------------------------
$SplitTunnelApps = @("JioTV+", "JioHotstar", "JioSaavn", "SonyLIV", "Prime Video")

function Set-WarpSplitTunnel {
    Write-Host "  [*] Configuring WARP split-tunnel exclusions (JioTV+, JioHotstar, JioSaavn,"
    Write-Host "      SonyLIV, Prime Video bypass WARP; everything else stays tunneled)..."

    Run-Quiet monkey -p $WarpPkg -c android.intent.category.LAUNCHER 1
    Start-Sleep -Seconds 2

    $menuFound = (Invoke-JioTap "Menu" 2) -or (Invoke-JioTap "More options" 2) `
        -or (Invoke-JioTap "Navigation menu" 2) -or (Invoke-JioTap "Open navigation drawer" 2)
    if (-not $menuFound) {
        Write-Host "  [!] Could not locate WARP's Menu icon by text/content-desc — skipping"
        Write-Host "      split-tunnel automation this run. Exclude apps manually: Menu ->"
        Write-Host "      Advanced -> Connection options -> Manage excluded apps."
        return
    }
    Start-Sleep -Seconds 1

    if (-not (Invoke-JioTap "Advanced" 3)) {
        Write-Host "  [!] Could not find `"Advanced`" after opening the menu — skipping split-tunnel automation."
        return
    }
    Start-Sleep -Seconds 1

    Invoke-JioTap "Connection options" 3 | Out-Null   # optional hop on some WARP versions; not fatal if absent
    Start-Sleep -Seconds 1

    $excludedScreenFound = (Invoke-JioTap "Manage excluded apps" 3) -or (Invoke-JioTap "Excluded apps" 3)
    if (-not $excludedScreenFound) {
        Write-Host "  [!] Could not find the excluded-apps screen — skipping split-tunnel automation."
        return
    }
    Start-Sleep -Seconds 1

    $excluded = 0
    foreach ($app in $SplitTunnelApps) {
        if (Invoke-JioTap $app 3) {
            Write-Host "      - Excluded $app from WARP."
            $excluded++
        } else {
            Write-Host "      - $app not found in the app list (not installed on this box) — skipped."
        }
        Start-Sleep -Seconds 1
    }

    Invoke-JioTap "Save" 2 | Out-Null   # some WARP builds need an explicit Save/Apply tap; harmless no-op otherwise

    Write-Host "  [+] Split-tunnel exclusions applied for $excluded/$($SplitTunnelApps.Count) app(s)"
    Write-Host "      (persisted in 1.1.1.1's own local storage)."
}

# ----------------------------------------------------------------------------
# [2/3] 2GB RAM & CPU Optimization
# ----------------------------------------------------------------------------
$IdleMemoryApps = @(
    "com.gxnet.castle.indiatv", "com.adguard.dnstoggle", "in.startv.hotstar",
    "cm.aptoidetv.pt", "com.aurora.store", "com.jio.store",
    "com.jio.media.jiotvplus", "com.netflix.ninja"
)
$LiveTvTuners = @(
    "com.iwedia.tvinput", "com.jio.stb.catv", "com.jio.media.livetv", "com.jio.stb.tifextn"
)
# Legacy (Android 9 / JMS-series) TR-069 clients only — see Detect-Series gate below.
$TelemetryBloat = @(
    "insight.tr069.client", "com.jio.tr069client", "com.jio.myhome.mediasharedmp",
    "com.jio.dialserver", "com.jio.jiocall", "com.jio.media.jionewsstb",
    "com.jio.jiocloudpc", "com.jio.jiopay", "com.jiostb.jiogames",
    "com.aksys.jiogamepad", "com.teamviewer.quicksupport.addon.jio_stb",
    "com.jio.product.exploremyremote"
)
# CRITICAL GUARDRAIL — never disabled/stopped by this script, on any model.
$ProtectedRamPackages = @("com.jio.stb.bot", "com.jio.stbwidget", "com.jio.media.jiobeats")

function Optimize-RamCpu {
    Write-Host ""
    Write-Host "--------------------------------------------------------------"
    Write-Host "  [2/3] 2GB RAM & CPU Optimization"
    Write-Host "--------------------------------------------------------------"

    $series = Detect-Series
    Write-Host "  [*] Detected hardware series: $series"

    Write-Host "  [*] Force-stopping idle memory-heavy apps and background TV tuners..."
    foreach ($pkg in ($IdleMemoryApps + $LiveTvTuners)) {
        if ($ProtectedRamPackages -contains $pkg) { continue }
        if (Pkg-Installed $pkg) {
            Write-Host "      - $pkg"
            Run-Quiet am force-stop $pkg
        }
    }

    Write-Host "  [*] Disabling non-essential telemetry/bloat packages..."
    foreach ($pkg in $TelemetryBloat) {
        if ($ProtectedRamPackages -contains $pkg) { continue }
        if ($series -eq "JHS" -and ($pkg -eq "com.jio.tr069client" -or $pkg -eq "insight.tr069.client")) {
            Write-Host "      - SKIPPED $pkg (CRITICAL on JHS/Android 11 boxes — keeps ADB TCP 5555"
            Write-Host "        open on cold boot; see AGENTS.md Protocol D). Disabling it here would"
            Write-Host "        have broken network ADB on the next reboot of this box."
            continue
        }
        if (Pkg-Installed $pkg) {
            Write-Host "      - $pkg"
            Run-Quiet pm disable-user --user 0 $pkg
            Run-Quiet am force-stop $pkg
        }
    }

    Write-Host "  [+] Guardrail: com.jio.stb.bot / com.jio.stbwidget left untouched (boot-critical"
    Write-Host "      for com.iwedia.ui.rjio.launcher.reliance — disabling causes a black screen)."
    if (Pkg-Installed "com.jio.media.jiobeats") {
        Run-Quiet pm enable com.jio.media.jiobeats
        Write-Host "  [+] com.jio.media.jiobeats (JioSaavn) kept enabled, as requested."
    }

    Write-Host "  [*] Capping cached background processes (max_cached_processes=2)..."
    Run-Quiet settings put global activity_manager_constants max_cached_processes=2

    Write-Host "  [*] Disabling UI animation scales..."
    Run-Quiet settings put global window_animation_scale 0
    Run-Quiet settings put global transition_animation_scale 0
    Run-Quiet settings put global animator_duration_scale 0

    Write-Host "  [*] Trimming app caches (500MB) and killing cached processes..."
    Run-Quiet pm trim-caches 500M
    Run-Quiet am kill-all

    Write-Host "  [+] Current memory status on the STB:"
    $mem = Sh-OnStb free -m
    if (-not $mem) { $mem = (Sh-OnStb cat /proc/meminfo) | Select-Object -First 5 }
    $mem | ForEach-Object { Write-Host "      $_" }
}

# ----------------------------------------------------------------------------
# [3/3] Re-assert core setup (Shizuku, Cast, installers, SmartRemoteService, Wi-Fi)
# ----------------------------------------------------------------------------
function Preserve-CoreSetup {
    Write-Host ""
    Write-Host "--------------------------------------------------------------"
    Write-Host "  [3/3] Re-asserting Core Setup (Shizuku, Cast, installers, Wi-Fi fixes)"
    Write-Host "--------------------------------------------------------------"

    Write-Host "  [*] Re-granting Shizuku / Shevery permissions (if installed)..."
    foreach ($pkg in @("com.hamondev.shevery", "moe.shizuku.privileged.api")) {
        if (Pkg-Installed $pkg) {
            Run-Quiet pm grant $pkg android.permission.WRITE_SECURE_SETTINGS
            Run-Quiet pm grant $pkg android.permission.PACKAGE_USAGE_STATS
        }
    }

    if (Pkg-Installed "com.google.android.apps.mediashell") {
        Write-Host "  [*] Verifying Google Cast receiver (mediashell) is enabled..."
        Run-Quiet pm enable com.google.android.apps.mediashell
    }
    if (Pkg-Installed "com.stb.casttoggle") {
        Write-Host "  [*] Re-enabling com.stb.casttoggle (Cast toggle helper -> device name 'Jio 4K TV')..."
        Run-Quiet pm enable com.stb.casttoggle
        Run-Quiet am force-stop com.stb.casttoggle
    }

    # NOTE: "SmartRemoteService" and "Modern File Manager" have no package id
    # referenced anywhere else in this repo — the ids below are best-effort;
    # edit these two lists if your box's actual package names differ.
    Write-Host "  [*] Re-granting REQUEST_INSTALL_PACKAGES for sideload-capable apps..."
    foreach ($pkg in @("com.aurora.store", "nextapp.fx", "dev.dworks.apps.anexplorer", "dev.dworks.apps.anexplorer.pro")) {
        if (Pkg-Installed $pkg) { Run-Quiet appops set $pkg REQUEST_INSTALL_PACKAGES allow }
    }
    foreach ($pkg in @("com.modern.filemanager", "com.simplemobiletools.filemanager.pro")) {
        if (Pkg-Installed $pkg) { Run-Quiet appops set $pkg REQUEST_INSTALL_PACKAGES allow }
    }

    foreach ($pkg in @("com.jio.smartremoteservice", "com.iwedia.smartremoteservice")) {
        if (Pkg-Installed $pkg) { Run-Quiet pm enable $pkg }
    }

    Write-Host "  [*] Re-applying Wi-Fi sleep & captive-portal fixes..."
    Run-Quiet settings put global wifi_sleep_policy 2
    Run-Quiet settings put global captive_portal_mode 0
    Run-Quiet settings put global captive_portal_detection_enabled 0
}

if ($Command -eq "watch-netmirror") {
    Watch-NetMirror
    return
}

Setup-Warp
Optimize-RamCpu
Preserve-CoreSetup

Write-Host ""
Write-Host "=============================================================="
Write-Host "  [DONE] Jio STB setup/recovery pass complete for $Target"
Write-Host "=============================================================="
Write-Host "  WARP is left OFF by default (native residential IP). To watch NetMirror"
Write-Host "  with the anti-buffering WARP tunnel, run:"
Write-Host "    $($MyInvocation.MyCommand.Name) watch-netmirror $Target"
Write-Host "  If Always-On VPN was ever enabled by hand and you want it off again:"
Write-Host "    $AdbBin -s $Target shell settings delete secure always_on_vpn_app"
Write-Host "=============================================================="
