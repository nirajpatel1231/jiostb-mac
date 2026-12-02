# AI Agent Guidelines & Technical Operational Manual: Jio STB Toolkit

This document defines technical specifications, architectural boundaries, and actionable protocols for autonomous AI agents (Antigravity, Claude Code, Cursor, Gemini CLI) operating or maintaining this repository.

---

## 1. System Architecture

```
+---------------------------------------------------------------------------------+
|                                 STANDALONE MODE                                 |
|                                                                                 |
|  [ PC (query_acs_direct.py) ]  ==== HTTPS:8443 (Digest Auth) ====>  [ Jio ACS ] |
|   - Serial: <STB_SERIAL_NUMBER>                                   (49.40.134.113)
|   - Password: <DERIVED_CPE_PASSWORD>                                            |
+---------------------------------------------------------------------------------+

+---------------------------------------------------------------------------------+
|                                ADB UNLOCK LAB                                   |
|                                                                                 |
|  [ Physical Jio STB ] <==== P2P / Wi-Fi ====> [ captive_lab / mock_acs ]         |
|   - Port 67 (DHCP) -> Assigns IP                                                |
|   - Port 53 (DNS)  -> Spoofs acs.oss.jio.com                                    |
|   - Port 80 (204)  -> Satisfies Android Captive Portal & AES FTTH Netcheck      |
|   - Port 8443(TLS) -> Injects USBDebugging = true & DowngradeEnable = true      |
+---------------------------------------------------------------------------------+

+---------------------------------------------------------------------------------+
|                            FIRMWARE MITM CAPTURE                                |
|                                                                                 |
|  [ Physical Jio STB ] ---- Port 8443 (TLS) ---> [ fota_monitor_acs.py ]          |
|                                                       |                         |
|                                            (Spoofs Firmware Version)            |
|                                                       |                         |
|                                                       +--> [ Real Jio ACS ]     |
|                                                             (49.40.134.113)     |
+---------------------------------------------------------------------------------+
```

---

## 1a. Platform Support (Windows & macOS)

This toolkit runs on **Windows** (`.bat` / `.ps1`, using `bin\adb.exe`) and **macOS**
(`.sh`, using `python3` + a `adb` on `PATH`). All Python scripts (`captive_lab.py`,
`mock_acs*.py`, `fota_*.py`, `post_adb_setup.py`, `dump_credentials.py`, etc.) are
100% cross-platform as-is — only the launcher layer differs, because Windows
(`netsh`, `Get-NetAdapter`, `New-NetFirewallRule`, `Stop-Service`) and macOS
(`networksetup`, `ifconfig`, `lsof`, `sudo`) use entirely different OS-native
networking/admin tooling. When asked to add or modify a launcher, **mirror the
change in both the `.bat`/`.ps1` and the `.sh` counterpart** using the mapping
below; `scripts/mac/common.sh` holds the shared macOS helper functions
(adapter detection, static-IP assignment, port cleanup, elevation).

| Windows entry point | macOS entry point | Backend (Windows / macOS) |
| :--- | :--- | :--- |
| `UNLOCK_ADB_ETHERNET.bat` | `UNLOCK_ADB_ETHERNET.sh` | `scripts\start-adb-ethernet.ps1` / `scripts/start-adb-ethernet.sh` |
| `UNLOCK_ADB_WIFI.bat` | `UNLOCK_ADB_WIFI.sh` | `scripts\start-adb-wifi.ps1` / `scripts/start-adb-wifi.sh` |
| `UNLOCK_ADB_ORIGINAL_LAB.bat` | `UNLOCK_ADB_ORIGINAL_LAB.sh` | `original_repo\start-captive-lab.ps1` / `original_repo/start-captive-lab.sh` |
| `RUN_ETHERNET_LAB.bat` / `CAPTURE_FIRMWARE_ETHERNET.bat` | `RUN_ETHERNET_LAB.sh` / `CAPTURE_FIRMWARE_ETHERNET.sh` | `scripts\start-ethernet-lab.ps1` / `scripts/start-ethernet-lab.sh` |
| `RUN_WIFI_HOTSPOT_LAB.bat` / `CAPTURE_FIRMWARE_WIFI.bat` | `RUN_WIFI_HOTSPOT_LAB.sh` / `CAPTURE_FIRMWARE_WIFI.sh` | `scripts\start-wifi-lab.ps1` / `scripts/start-wifi-lab.sh` |
| `STOP_ALL_LABS.bat` | `STOP_ALL_LABS.sh` | `scripts\stop-labs.ps1` / `scripts/stop-labs.sh` |
| `KILL_LAB.bat` | `KILL_LAB.sh` | inline / inline |
| `QUERY_JIO_ACS.bat` | `QUERY_JIO_ACS.sh` | `python query_acs_direct.py` (identical) |
| `EXTRACT_CREDENTIALS.bat` | `EXTRACT_CREDENTIALS.sh` | `python dump_credentials.py` (identical) |
| `SHARE_NEW_FIRMWARE.bat` | `SHARE_NEW_FIRMWARE.sh` | `python share_firmware.py` (identical) |
| `1CLICK_POST_ADB_SETUP.bat` | `1CLICK_POST_ADB_SETUP.sh` | `python post_adb_setup.py` (identical) |
| `JIO_STB_SETUP.bat` | `JIO_STB_SETUP.sh` | `scripts\start-jio-stb-setup.ps1` / inline |
| `scripts\ensure-python.bat` | `scripts/ensure-python.sh` | installs `requirements.txt` via `pip` either way |

Key macOS-specific behavioral differences an agent must account for:
* **Elevation:** macOS has no UAC; privileged ports (53/67/80/123/443) need `sudo`. Every `.sh` entry point that binds those ports calls `require_root()` from `scripts/mac/common.sh`, which re-execs itself via `sudo`.
* **No w32time/SharedAccess:** macOS's time sync (`timed`) is client-only and never binds UDP 123, so there is nothing to stop for NTP — `common.sh:note_ntp_status` just prints this fact. Likewise there is no `SharedAccess`/ICS service to stop for DNS port 53.
* **No `New-NetFirewallRule` equivalent:** macOS's Application Firewall (off by default) only prompts once per app ("Allow incoming connections for python3?") — there is no CLI to pre-create inbound/outbound rules without touching SIP-protected state, so the `.sh` scripts only print a note (`common.sh:note_firewall_status`) instead of configuring rules.
* **Wi-Fi Hotspot mode is less deterministic on macOS:** Windows can script Mobile Hotspot end-to-end; macOS has no CLI for Internet Sharing — the user must enable it once by hand (System Settings → General → Sharing → Internet Sharing, share to Wi-Fi). Once enabled, macOS's own `bootpd` serves DHCP on the `bridge100` interface, so the macOS Wi-Fi scripts do not try to run a competing DHCP responder; they only add `/32` IP aliases for the fake ACS/Google IPs. **Recommend Ethernet mode (`UNLOCK_ADB_ETHERNET.sh`) as the primary path on macOS.**
* **`adb` resolution:** Windows bundles `bin\adb.exe`. macOS has no bundled binary (install via `brew install android-platform-tools`); `get_adb_binary()` in `dump_credentials.py`/`post_adb_setup.py`/`mock_acs*.py` checks `bin/adb.exe`, then `bin/adb` (if a user drops one in manually), then falls back to `shutil.which("adb")` on `PATH`.
* **Python binary name:** macOS ships `python3`, not `python`. All `.sh` scripts resolve this via `scripts/mac/common.sh:find_python()`.

---

## 2. Core Operational Protocols for Agents

### Protocol A: Standalone ACS Firmware Query (No Hardware Needed)
When asked to query Jio ACS for updates or test a new version:
1. Do **NOT** require the physical STB to be connected or turned on.
2. If querying for a specific physical STB for the first time, run `python dump_credentials.py` while connected via ADB to save `device_credentials.json`.
3. Execute `query_acs_direct.py` directly on the host machine:
   ```bash
   python query_acs_direct.py <VERSION_STRING>
   ```
4. `query_acs_direct.py` automatically loads `device_credentials.json` if available, or prompts for device details if run standalone without configured credentials.
5. To compute credentials manually for a different serial number $S$ and $ro.acsdata$ $A$, select the vendor's secret key $sk$:
   - SDMC (`JHSD200`): `DahWaethuL9xoo3e`
   - Bluebank (`JHSB200`): `Hee4Xeigaethaeye`
   - Skyworth (`JHSC200`): `Rov5Ifozoobeeth8`
   $$\text{Password} = \text{Base64}\Big(\text{SHA-256}(A + sk)[0:16]\Big).\text{strip}()$$
6. Analyze the SOAP response:
   - Status `200` with `204 No Content`: Device is authenticated; no pending tasks on ACS.
   - Status `200` with `<cwmp:SetParameterValues>`: ACS is configuring device parameters.
   - Status `200` with `<cwmp:Download>`: **FIRMWARE FOUND!** Extract `<URL>`, `<FileSize>`, and `<TargetFileName>`. Automatically saved to `fota_firmware_url.txt` and `fota_update_found.json`.
7. Discovered URLs can be shared to the catalog using `python share_firmware.py` or the Google Form.

---

### Protocol B: Turnkey 1-Click ADB Unlock
1. **Determine Connection Mode:**
   - **Windows:** If PC has Ethernet $\to$ Execute `UNLOCK_ADB_ETHERNET.bat` (or `powershell -File scripts\start-adb-ethernet.ps1`). If Wi-Fi only $\to$ Ensure Windows Mobile Hotspot is ON (2.4 GHz, SSID `JioSTB-Setup`, password `password123`), then execute `UNLOCK_ADB_WIFI.bat`.
   - **macOS:** If Mac has Ethernet (direct or via USB/Thunderbolt adapter) $\to$ Execute `sudo ./UNLOCK_ADB_ETHERNET.sh` (or `./scripts/start-adb-ethernet.sh`) — this is the **recommended path on macOS**. If Wi-Fi only $\to$ Enable Internet Sharing by hand first (System Settings → General → Sharing → Internet Sharing, share to Wi-Fi), then execute `sudo ./UNLOCK_ADB_WIFI.sh`. See [1a. Platform Support](#1a-platform-support-windows--macos) for why Wi-Fi mode is less deterministic on macOS.
2. **Cold Power-Cycle the STB:** Have the user unplug the STB power adapter from the wall, wait 5 seconds, and reconnect.
3. **Monitor Console / Log:**
   - Look for `[INFORM] Device Info:` followed by `InformResponse`.
   - Confirm `*** SUCCESS! STB ACCEPTED Enable USBDebugging (Device.JioSTB)! ADB IS FULLY UNLOCKED! ***`.
   - On SDMC models, SOAP Fault 9005 on `Device.JioSTB.FOTA.Disable` is normal and skipped.
4. **Connect via ADB:**
   ```powershell
   adb connect 192.168.50.2:5555   # (Ethernet)
   adb connect 192.168.137.x:5555  # (Wi-Fi)
   ```
5. **Approve TV Screen Prompt:** Check "Always allow from this computer" on the TV dialog and click OK.

---

### Protocol C: Real-Time Firmware Capture (Ethernet or Wi-Fi MITM)
When capturing live traffic from a physical STB:
1. Ensure `com.iwedia.updateservice` is stopped from flashing payloads:
   ```bash
   adb shell pm disable-user --user 0 com.iwedia.updateservice
   ```
2. Set the target spoofed version in `spoofed_version.txt` (e.g. `STB-JHSD200-11.1.0`).
3. Run `CAPTURE_FIRMWARE_ETHERNET.bat` or `CAPTURE_FIRMWARE_WIFI.bat`.
4. On the STB, navigate to **Settings** $\to$ **System Settings** $\to$ **Software Update**.
5. When `cwmp:Download` is intercepted, verify URL on public Akamai CDN via HTTP Range request.

---

### Protocol D: Automated Post-Unlock Debloating, Hardening & Customization

Once ADB connectivity is established, execute the following autonomous sequence:

#### 1. Hardware & OS Detection
```bash
adb shell getprop ro.product.model       # e.g. JHSD200 or JHSC200
adb shell getprop ro.product.device      # e.g. franklin
adb shell getprop ro.build.version.release # e.g. 11 or 9
```

#### 2. FOTA Neutralization (Model-Specific Branching)
* **For JHS Series (JHSD200 / JHSC200 / JioOS 2.0 / Android 11):**
  Disable the 4 Iwedia OTA services and clear staged blocks:
  ```bash
  adb shell pm disable-user --user 0 com.iwedia.httpupdate
  adb shell pm disable-user --user 0 com.iwedia.updateservice
  adb shell pm disable-user --user 0 com.iwedia.pvodupdateservice
  adb shell pm disable-user --user 0 com.iwedia.updatercuotaservice
  adb shell pm clear com.iwedia.httpupdate
  adb shell pm clear com.iwedia.updateservice
  ```
  > ⚠️ **CRITICAL JHS RULE:** Do **NOT** disable `com.jio.tr069client`! On JHS boxes, `com.jio.tr069client` reads `persist.iwedia.tr.adb.state = 1` and opens `service.adb.tcp.port = 5555` on every cold boot. Disabling it breaks network ADB across reboots.

* **For Legacy JMSC200 / JMSB200 (Android 9):**
  ```bash
  adb shell pm disable-user --user 0 com.jio.httpupdate
  adb shell pm disable-user --user 0 com.jio.usbupdate
  adb shell pm disable-user --user 0 com.jio.tr069client
  adb shell pm disable-user --user 0 insight.tr069.client
  ```

#### 3. Commercial Ads & Telemetry Stripping
Disable startup intro promo ads, telemetry, background trackers, and data collectors:
```bash
adb shell pm uninstall -k --user 0 com.jio.stbadservice
adb shell pm disable-user --user 0 com.jio.bioscopecontentservice
adb shell pm disable-user --user 0 com.jio.screensaver
adb shell pm disable-user --user 0 com.jio.jiobackgroundscheduler
adb shell pm disable-user --user 0 com.jio.appoptimizer
adb shell pm disable-user --user 0 com.jio.userfeedback
adb shell pm disable-user --user 0 com.jio.adc.embedded          # Jio ADC embedded data collector
adb shell pm disable-user --user 0 com.jio.android.jiolauncher  # Jio Patchwall home
```

#### 4. System Visual Enhancement (Permanent Dark Mode)
```bash
adb shell cmd uimode night yes
adb shell settings put secure ui_night_mode 2
```

#### 5. JioStore Management (Debloat or Keep)
* If the user wants a clean, de-Jio'd setup without the bloat of JioStore:
  ```bash
  adb shell pm disable-user --user 0 com.jio.media.stb.jiostore
  adb shell pm disable-user --user 0 com.jio.store
  ```
* Sideload **Aptoide TV** (`apks/AptoideTV.apk`) as a dedicated Android TV app store for remote-friendly TV app downloads without requiring Google Mobile Services (GMS).

#### 6. Clean TV Launcher Sideload & Activation
Sideload Monet Launcher (or Projectivy):
```bash
adb install -r -g apks/monet-launcher.apk
adb shell pm grant com.klevico.monet android.permission.WRITE_SECURE_SETTINGS

# CRITICAL FIX for Jio's PackageManagerService (PMS):
# Jio's PMS has a 'Relax SCAN_REQUIRE_KNOWN' flag and SSO service that automatically
# re-enables disabled apps on cold boot ('pm disable-user' does NOT survive reboot).
# The only persistent fix is 'pm uninstall --user 0', which strips it from user 0's
# active database while keeping the APK intact in /system:
adb shell pm uninstall --user 0 com.iwedia.ui.rjio.launcher.reliance  # JHS / JMSD200A
# (To revert in future: adb shell cmd package install-existing com.iwedia.ui.rjio.launcher.reliance)

# Set Monet as default Home Activity
adb shell cmd package set-home-activity com.klevico.monet/.HomeActivity
adb shell am force-stop com.iwedia.ui.rjio.launcher.reliance
adb shell input keyevent KEYCODE_HOME
```

#### 7. Remote Keymapper (`TVHome.apk`) & Voice Remote Configuration
Sideload the CleanYourTV accessibility button remapper:
```bash
adb install -r -g apks/TVHome.apk

# Grant accessibility service permissions via shell
adb shell settings put secure enabled_accessibility_services com.home.tv/com.home.tv.services.HomeInterceptorService:com.android.talkback/com.google.android.marvin.talkback.TalkBackService
adb shell settings put secure accessibility_enabled 1
```
* **Home Key Interception:** Intercepts the remote's hardcoded "Jio" or "Home" key and redirects directly to your custom launcher.
* **Bluetooth Voice Remote (Mic Button):**
  - Emits `KEYCODE_VOICE_ASSIST` (Linux keycode `231`).
  - Stock handler is `com.android.app.jio.voiceassist`.
  - To remap the Mic button to SmartTube Voice Search, map keycode `231` to `org.smarttube.stable` in `/sdcard/Android/data/com.gathin.tvhome/files/config.json`.
  - To pair/re-pair the Bluetooth Voice Remote: Open Android TV Settings (`am start -n com.android.tv.settings/.MainSettings`), choose **Remotes & Accessories**, and hold **`Back` + `Menu`** for 5 seconds until the remote LED flashes.

#### 8. Google Cast (Chromecast Built-In) Reactivation
The stock cast receiver on Jio Android 11 is broken. Sideload and activate the verified production build:
```bash
adb install -r -d apks/mediashell.apk

# Initialize Google Cast receiver service
adb shell am startservice -a com.google.android.gms.cast.FIRST_SCREEN_JOIN -p com.google.android.apps.mediashell
```
Now native casting from YouTube, Spotify, and Chrome works seamlessly from phones and PCs.

#### 9. Native Android TV Settings Shortcut
```bash
adb install -r -g apks/AndroidSettingsShortcut.apk
```
Enables 1-click access to native Android TV Settings (`com.user.androidsettings`) for Bluetooth audio pairing, Wi-Fi configuration, and Developer Options.

#### 10. Shizuku / Shevery Shell Provider
```bash
adb install -r -g apks/shevery-release.apk
adb shell pm grant com.hamondev.shevery android.permission.WRITE_SECURE_SETTINGS
adb shell pm grant com.hamondev.shevery android.permission.PACKAGE_USAGE_STATS
```

---

### Protocol E: On-Demand WARP, RAM/CPU Optimization & Core-Setup Preservation
`JIO_STB_SETUP.sh` (macOS/Linux) and `JIO_STB_SETUP.bat` → `scripts\start-jio-stb-setup.ps1` (Windows) run a
repeatable maintenance pass on an **already ADB-unlocked** STB. Both take an optional
`<STB_IP>` or `<STB_IP>:<PORT>` argument (default `192.168.29.50:5555`) and always target
via `adb -s <TARGET>` so multiple connected devices never conflict. Every step first checks
whether the relevant package is installed and is a no-op otherwise, so the script is safe to
re-run at any time. Running either script with a leading `watch-netmirror` argument (e.g.
`./JIO_STB_SETUP.sh watch-netmirror <STB_IP>`) skips the full setup pass entirely and runs
only the `watch_netmirror`/`Watch-NetMirror` step described below.

> ⚠️ **WARP is intentionally left OFF at boot, not Always-On.** An earlier version of this
> protocol set `always_on_vpn_app`/`always_on_vpn_lockdown` so WARP connected automatically at
> boot. That broke NetMirror (`app.netmirror.newtv`): its catalog/login API returns
> `bad http status` when the STB's default route is already WARP's egress IP (and
> JioTV+/Hotstar/Saavn similarly expect the native residential IP). The script now explicitly
> runs `settings delete secure always_on_vpn_app` so the box boots on Jio's own IP, and sets a
> clean default Private DNS (`private_dns_mode hostname` / `private_dns_specifier
> one.one.one.one`) instead. WARP is brought up **on demand** only, via `watch_netmirror` below.

Both scripts also expose two **generic UI automation helpers** — `jio_tap` (bash) /
`Invoke-JioTap` (PowerShell), and `jio_tap_center` / `Invoke-JioTapCenter` — for any control
that a D-pad can't reach, whether in a portrait mobile-style APK or an Android system dialog:
- `jio_tap <SEARCH_TEXT> [TIMEOUT_SECONDS=5]` polls once per second via `uiautomator dump
  /data/local/tmp/ui.xml`, case-insensitively matches `SEARCH_TEXT` against a node's `text=`
  or `content-desc=`, and taps the exact center of that node's `bounds`. No-ops (returns
  non-zero) if nothing matches before the timeout — safe to call speculatively for
  screens that may or may not appear (e.g. first-run onboarding).
- `jio_tap_center` reads `wm size` and taps the screen's exact center, for canvas/custom-drawn
  controls (e.g. WARP's power toggle) that expose no XML text/content-desc label at all.
When adding a new automation step that needs to click something a D-pad can't reach, reuse
these two instead of hand-rolling another `uiautomator dump`/coordinate-math block.

1. **Cloudflare WARP Setup (off at boot).** Deletes `always_on_vpn_app`, sets the clean default
   Private DNS (`hostname` / `one.one.one.one`), grants `ACTIVATE_VPN`/`RUN_IN_BACKGROUND` appops, and
   whitelists the app from battery/App Standby (`am set-standby-bucket active`, `dumpsys deviceidle
   whitelist +pkg`) so WARP behaves well whenever it's later turned on — but does **not** launch or
   connect WARP itself. It then runs `configure_warp_split_tunnel`/`Set-WarpSplitTunnel`, which drives
   1.1.1.1's own Menu (≡) → Advanced → Connection options → Manage excluded apps screen via `jio_tap`,
   and excludes JioTV+, JioHotstar, JioSaavn, SonyLIV, and Prime Video from the tunnel (these Indian
   streaming apps otherwise show a "VPN/Proxy detected" error whenever WARP happens to be connected) —
   WARP persists each exclusion to its own local storage as it's toggled. Each navigation hop is gated: a
   missing "Advanced" or "Manage excluded apps" screen aborts the rest of this sub-step (logged,
   non-fatal to the overall script) rather than tapping blind on an unexpected screen; "Connection
   options" is the one optional hop, since not every WARP build inserts it.

   **`watch_netmirror` / `Watch-NetMirror`** (invoked via the `watch-netmirror` CLI sub-command) is the
   one place WARP is actually connected, and only for NetMirror's benefit:
   - **Step A:** force-stops both WARP and NetMirror, sets `private_dns_mode opportunistic`, and
     launches NetMirror (`monkey -p app.netmirror.newtv -c android.intent.category.LAUNCHER 1`).
   - **Step B:** waits 6s for NetMirror's catalog/login handshake to complete over the native IP.
   - **Step C:** reuses `activate_warp_ui`/`Activate-WarpUi` (the same first-run-onboarding + power-toggle
     + VPN-dialog flow from the old Always-On path above) to bring WARP up. Reusing it rather than
     re-implementing a bare `jio_tap_center` tap matters: that function checks `ip addr show tun0` first
     and skips the toggle entirely if WARP is already connected — a bare unconditional tap would instead
     toggle an already-on WARP back **off**, which is exactly the opposite of what a second
     `watch_netmirror` call (or WARP already being on for any other reason) should do.
   - **Step D:** brings NetMirror back to the foreground (`monkey -p app.netmirror.newtv ...` again) so
     playback proceeds through the now-connected WARP tunnel.
2. **2GB RAM & CPU Optimization.** Force-stops idle memory-heavy apps and background live-TV tuners,
   disables non-essential telemetry/bloat packages, caps `max_cached_processes=2`, zeroes all three
   animation scales, runs `pm trim-caches 500M` + `am kill-all`, and prints `free -m`.
   > ⚠️ **GUARDRAIL:** Never disables `com.jio.stb.bot` or `com.jio.stbwidget` (required by
   > `com.iwedia.ui.rjio.launcher.reliance` at boot — disabling either causes a black screen), and keeps
   > `com.jio.media.jiobeats` (JioSaavn) enabled. It also **does not disable `com.jio.tr069client` /
   > `insight.tr069.client` on JHS-series (Android 11) hardware** — only on detected legacy JMS-series
   > (Android 9) boxes — because on JHS boxes that service is what reopens `service.adb.tcp.port=5555` at
   > cold boot (see Protocol D, step 2, and `post_adb_setup.py`'s `PROTECTED_PACKAGES`). Disabling it on a
   > JHS box breaks network ADB until the box is re-unlocked over Ethernet.
3. **Core-setup preservation.** Re-asserts (rather than installs) permissions/state for things the box is
   assumed to already have: `WRITE_SECURE_SETTINGS`/`PACKAGE_USAGE_STATS` for Shizuku/Shevery, enabling the
   Google Cast receiver (`mediashell`) and `com.stb.casttoggle` (the "Jio 4K TV" Cast device name),
   `REQUEST_INSTALL_PACKAGES` for sideload-capable apps (Aurora Store, FX File Explorer, AnExplorer, and a
   file-manager app whose exact package id isn't otherwise recorded in this repo — verify/edit it in the
   script if it differs on your box), enabling SmartRemoteService, and reapplying the Wi-Fi
   sleep/captive-portal fixes.

To disable Always-On VPN at any time: `adb -s <TARGET> shell settings delete secure always_on_vpn_app`.

---

## 3. Failure Modes & Automated Recovery

| Failure / Exception | Root Cause | Automated Recovery Action |
| :--- | :--- | :--- |
| **`PermissionDenied` on UDP 53** | Windows DNS Client cache (`Dnscache`) or ICS holds UDP 53. | Execute: `Stop-Service -Name "SharedAccess" -ErrorAction SilentlyContinue`. |
| **`OSError: [WinError 10048]` on 123** | Windows Time Service (`w32time`) owns UDP 123. | Execute: `Stop-Service w32time -Force`. |
| **`FaultCode 9005` (Invalid Parameter)** | STB model does not implement `Device.JioSTB.FOTA.Disable` (e.g. SDMC JHSC200). | Normal schema difference. Ignore fault and proceed; FOTA is frozen via `com.iwedia.*` ADB commands. |
| **Port 8443 TLS Handshake Failure** | STB rejects untrusted certificate chain. | Verify `forged_chain.pem` is loaded. Do not replace with arbitrary self-signed certificates. |
| **ADB Connection Refused (10061)** | Cold boot reset port 5555. | On JHS boxes, verify `com.jio.tr069client` is enabled so it sets port 5555 automatically. Or toggle USB Debugging via `AndroidSettingsShortcut.apk`. |
| **Captive Netcheck Infinite Loop** | STB loops on `/ftth/v1/network/check`. | Respond with `{"Network":"UzLgdFHvJkBfRQiHnNQit+55dub3o1PbxIhuNZ7oJc8="}`. |
| **(macOS) `PermissionError`/`OSError` binding 53/67/80/123/443** | Script was not run as root. | Re-run with `sudo ./<script>.sh` — unlike Windows, there is no UAC auto-elevation dialog; `require_root()` in `scripts/mac/common.sh` re-execs via `sudo`, which will prompt for the user's password. |
| **(macOS) No Ethernet adapter detected** | `networksetup -listallhardwareports` found no non-Wi-Fi hardware port, or USB-Ethernet dongle driver not loaded. | Confirm the adapter shows under System Settings → Network before retrying; replug the USB-to-Ethernet dongle. |
| **(macOS) STB never gets a DHCP lease in Wi-Fi mode** | macOS has no CLI to force Internet Sharing on, and its own `bootpd` (not the toolkit's DHCP responder) serves the shared Wi-Fi subnet once Internet Sharing is enabled. | Confirm Internet Sharing is ON (System Settings → General → Sharing) and prefer Ethernet mode (`UNLOCK_ADB_ETHERNET.sh`) instead — it does not depend on Apple's Internet Sharing stack. |

---

## 4. Teardown Protocol
When finished, always call:
```cmd
STOP_ALL_LABS.bat
```
On macOS, the equivalent is:
```bash
sudo ./STOP_ALL_LABS.sh
```
Both kill all lingering Python processes on ports `53, 67, 80, 123, 443, 7443, 8443, 9443`; the Windows version also restores `w32time` (macOS has no equivalent service to restore — see [1a. Platform Support](#1a-platform-support-windows--macos)).
