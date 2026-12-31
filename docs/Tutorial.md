# Clash of Clanker Setup & Controls

[README](../README.md) · [Homepage](https://parm2006.github.io/ClashofClanker/) · [All Guides](https://parm2006.github.io/ClashofClanker/guides/) · [All Releases](https://github.com/parm2006/ClashofClanker/releases) · [Video Tutorial (older UI)](https://youtu.be/OE67o9Qc3Jw)

## Requirements

- **Windows 10 or Windows 11 (64-bit).**
- **A supported emulator with ADB enabled:** [Google Play Games Developer Emulator](https://parm2006.github.io/ClashofClanker/guides/google-play-games/) (not the regular Play Games consumer app) or [BlueStacks 5](https://parm2006.github.io/ClashofClanker/guides/bluestacks/), with [Habumi](https://github.com/Goribesh/Habumi) as fallback on Windows on ARM.

Everything needed (`ClashOfClanker.exe`, bundled `ClashOfClankerSetup.exe` updater, native Rust `bin/vision_hook.exe`, `bin/adb.exe`, OCR templates, and pinch APKs) is installed automatically by **[ClashOfClankerSetup.exe](https://github.com/parm2006/ClashofClanker/releases/latest/download/ClashOfClankerSetup.exe)** — no AutoHotkey, Python, Rust, or `PATH` changes required.

## Quick start

1. Install Clash of Clans in a supported emulator and enable ADB (see below).
2. Download and run **[ClashOfClankerSetup.exe](https://github.com/parm2006/ClashofClanker/releases/latest/download/ClashOfClankerSetup.exe)** (~343 KB; installs to `%LocalAppData%\ClashOfClanker` with shortcuts and no admin prompt — verify via [SHA256SUMS.txt](https://github.com/parm2006/ClashofClanker/releases/latest/download/SHA256SUMS.txt)).
3. Launch **Clash of Clanker**, match **Target Window Title** in **Control** to your emulator window, select your emulator in **ADB**, and click **Test Connection**.
4. Open **Calib** and run **[Main Calib](#main-village-30-steps)** (30 steps).
5. If **Rate Clash of Clans** appears on the first run, choose **Never** to prevent the review prompt from interrupting a battle.
6. Review **Farming** and **Settings** (see [Auto-Farm & Upgrades](https://parm2006.github.io/ClashofClanker/guides/auto-farm-upgrades/)), return to your Main Village, and click **Start Bot** (`Ctrl + Shift + F1`).

Settings save automatically to `config.ini`. Future updates can be installed from the built-in **Update** tab (or by re-running `ClashOfClankerSetup.exe`) while keeping `config.ini` intact.

## Controller GUI

Drag the top header to move the window, use the top-right orbs to toggle Always-on-Top, minimize, or close, and check the live header status badge. Valid edits auto-save after a brief pause; invalid/empty fields keep prior values.

| Tab | Controls |
| --- | --- |
| **Control** | Target Window Title, Start Bot, Pause Bot, status badge, Activity Log, and optional hours/minutes auto-stop timer (`0 : 0` = unlimited). |
| **Calib** | Main Village (30 steps) and Builder Base (13 steps, pending UI update) calibration wizards and live prompt. |
| **Farming** | Auto Loot Search, minimum Gold/Elixir limits (`500000` default), Auto Wall Upgrade, and calibrated collector count. |
| **Settings** | **No upgrades**, **Allow Hero Upgrades** (off by default to keep Heroes awake), Battle Load Delay, BB clicks per slot, position variance, and troop 1–3 click counts. |
| **ADB** | Emulator provider (Play Games Dev, BlueStacks, or Habumi), target serial, Test Connection, and connection status. |
| **Update** | Check GitHub Releases for new versions, **Update Now**, or **Force Update** (downloads, SHA-256 verifies, stops Clash of Clanker, updates files while keeping `config.ini`, and relaunches). |

### Emulator targets and setup

Use **[Google Play Games Developer Emulator](https://parm2006.github.io/ClashofClanker/guides/google-play-games/)** or **[BlueStacks 5](https://parm2006.github.io/ClashofClanker/guides/bluestacks/)** first; use **[Habumi](https://github.com/Goribesh/Habumi)** only on PCs where neither works (such as Windows on ARM). One emulator is controlled at a time.

| Priority | Emulator | Default Serial | Setup summary |
| --- | --- | --- | --- |
| Recommended | [Google Play Games Developer Emulator](https://developer.android.com/games/playgames/emulator) | `localhost:6520` | Enable CPU virtualization / Hyper-V, install the Developer Emulator (not consumer Play Games), and approve ADB debugging. |
| Recommended | [BlueStacks 5](https://www.bluestacks.com/) | `127.0.0.1:5555` | Enable **Android Debug Bridge (ADB)** in **Settings → Advanced**, click **Save changes**, and check the port shown. |
| Fallback (ARM) | [Habumi](https://github.com/Goribesh/Habumi) | `127.0.0.1:15555` | Enable **Windows Hypervisor Platform**, then use **ADB → Habumi / CoC Setup** to download & verify Habumi + CoC automatically (includes crash watchdog). |

## Calibration

Keep the emulator visible on the active desktop. Hover each target and press **Space** (**Esc** cancels).

### Main Village: 30 steps

Click **Main Calib** (`Ctrl + Shift + Alt + F1`):

| Steps | Targets |
| --- | --- |
| 1–2 | Top-left and bottom-right of the Android game screen only (exclude emulator borders/sidebars). |
| 3 | Village identifier: Dark Elixir drop icon or bar. |
| 4–6 | Dark Elixir, Elixir, and Gold storage threshold bars, in that order. |
| 7–8 | Builder face above the count, then the laboratory count badge. The hammer opens Build. |
| 9 | [Mark the shared area of Upgrade More](#step-9-upgrade-more). |
| 10–14 | Click **Upgrade More**. Mark the center of **Add Wall (+1)**, then Remove Wall, Gold, Elixir, and Confirm. |
| 15–17 | Attack, Find a Match, and green Attack button. |
| 18–20 | Center of Gold coin icon, center of Elixir drop icon (matchmaking), and Next Match. |
| 21–28 | Start/end points for 4 deployment lines: bottom-right, bottom-left, top-left, top-right. |
| 29 | Return Home button. |
| 30 | Resource collectors: press **Space** on each Mine/Collector/Drill, then **Enter** to finish and save. |

Keep all 4 deployment paths at least **10 Android pixels** outside red no-deploy tiles, and avoid panning/zooming during Step 30.

#### Step 9. Upgrade More

1. Tap the builder face to open **Buildings & Heroes**. Leave the drawer open.
2. Tap the **Wall** entry until the selected wall is part of a row. Look for **Select Row** immediately to the left of **Upgrade More**.
3. Hover halfway down **Upgrade More**, just inside its **left edge**, where the example shows orange. Press **Space** to save the point.

<img src="../website/assets/wall-step-9.png" width="594" alt="Select Row next to Upgrade More. The orange strip marks the left edge inside Upgrade More.">

The orange strip is a guide. This spot also lands inside the right edge of **Upgrade More** on an isolated wall. For step 10, click **Upgrade More** and mark the **center** of **Add Wall (+1)** as usual.

### Builder Base: 13 steps (pending new-UI update)

Run Main Calib first, open Builder Base, and press `Ctrl + Shift + Alt + F2`:

| Steps | Targets |
| --- | --- |
| 1–2 | Builder Base Attack and Find a Match. |
| 3–5 | Mark the three star centers under **Overall Damage** during battle. Empty slots work too. |
| 6–13 | Zoom all the way out, then mark the start/end points for 4 deployment lines (same side order), pressing **Enter** after Step 13. |

Recalibrate if you change emulator, resolution, viewport layout, or move collectors. Moving the window on your desktop does not require recalibration.

## Automated behavior

- **Main Village loop:** Collects resources, checks upgrade thresholds/badges, reads Gold and Elixir separately using color and high-contrast OCR, then attacks if either amount meets its minimum. If both reads fail, the bot attacks to avoid an endless search. Deployment uses troop slots **1, 2, 3** (14 taps each by default, adjustable in Settings), siege **Z**, heroes **Q, W, E, R**, then seven casts of spell **A**. The bot uses the configured taps without reading troop counts. Spells move toward the center by up to 75 Android pixels vertically and 2.5 times that distance horizontally (rounded to 188 pixels). Hero abilities are due 30 seconds after the first hero placement. After two minutes from the first placement, the bot looks for the 1× speed button. Heroes and siege share the midpoint of the selected line. Reward cards auto-select. If the treat box appears, the bot taps Return Home 8 times unconditionally to open and claim it, then checks the screen again and taps Continue if still shown.
- **Auto-upgrades:** Picks top builder/lab items from Supercell’s **Recommended Upgrades** list while skipping Heroes by default (**Allow Hero Upgrades** overrides this; **No upgrades** disables all upgrades). Pet and workshop upgrades are not automated.
- **Builder Base** zooms out before deployment and checks for three bronze stars in stage one. Stage two monitors speed and Return Home without checking stars.

## Hotkeys

| Hotkey | Action |
| --- | --- |
| `Ctrl + Shift + F1` | Start bot loop |
| `Ctrl + Shift + F2` | Pause bot loop |
| `Ctrl + Shift + Alt + F1` | Start/cancel Main Village calibration |
| `Ctrl + Shift + Alt + F2` | Start/cancel Builder Base calibration |
| `Space` / `Enter` / `Esc` | Record step / finish final step / cancel calibration |

## Troubleshooting

You can cover or minimize Google Play Games and switch desktops. Press **Ctrl+Shift+F3** to show the player. Startup tries to restore an inaccessible player. A failed restore leaves ADB running. Pause leaves the game open inside Android.

| Problem | Check |
| --- | --- |
| ADB connection fails | Enable ADB in emulator settings, verify serial in **ADB**, and allow any RSA prompt inside Android. |
| Target window not found | Match **Target Window Title** in **Control** and keep it visible while calibrating. |
| Taps miss or OCR fails | Re-run Steps 1–2 strictly inside the Android screen (excluding sidebars) and recalibrate after layout changes. |
| Another instance running | Close any open Clash of Clanker or visualizer window before starting. |

## Updating and reporting issues

Open the **Update** tab inside Clash of Clanker and click **Update Now** (or **Force Update**) — the bundled **[ClashOfClankerSetup.exe](https://github.com/parm2006/ClashofClanker/releases/latest/download/ClashOfClankerSetup.exe)** downloads and SHA-256 verifies the latest release, stops the running bot, updates files while preserving `config.ini`, and relaunches automatically. Report bugs on [GitHub Issues](https://github.com/parm2006/ClashofClanker/issues) with your emulator, resolution, and Activity Log lines.

---

## Running or building from source (developers)

1. **Prerequisites:** [AutoHotkey v2](https://www.autohotkey.com/) (with `Ahk2Exe`), [Rust (`cargo`)](https://rustup.rs/) for `src/vision_rs`, and Visual Studio C++ Build Tools (to compile `ClashOfClankerSetup.exe` or hardened `AutoHotkey64.exe`). *(Install [uv](https://docs.astral.sh/uv/getting-started/installation/) and run `uv sync --locked` only for Python tests.)*
2. **Clone and run:**
   ```powershell
   git clone https://github.com/parm2006/ClashofClanker.git
   cd ClashofClanker
   ```
   Double-click **`ADBcoc_bot.ahk`** to run from source, or **`ADBcoc_bot_click_visualizer.ahk`** (with main bot closed) to inspect/test live taps and OCR regions.
3. **Build binaries:**
   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File packaging/build_release.ps1 -Version "3.0.15"
   powershell -NoProfile -File packaging/test_standalone.ps1
   ```

   Copy only **`dist\ClashOfClanker.exe`** to the target PC. The build also produces the compatibility package for the web installer. Add `-DownloadAdb` to the build command if the Android platform tools are missing.

Licensed under [GNU GPL v3](../LICENSE). Automated play violates Supercell’s Terms of Service and carries account suspension/ban risk; use at your own risk.

### Startup and calibration

Start opens Clash and waits for a game screen before checking saved coordinates. Completed calibrations are shared by copies running under the same Windows account, emulator provider and ADB serial. They live in %LOCALAPPDATA%\ClashOfClanker\calibrations and have no time limit. A completed local calibration is imported on first use. Farming preferences stay in the local config.ini.

The bot scales the saved playable area to the current Android frame. Resizing the desktop window alone does not require calibration. If you change the aspect ratio or the game moves its buttons, check the tap positions and run calibration again if necessary.

### Building and wall selection

The builder face opens Buildings & Heroes. The bot reads the names on available cards, ignoring active timers. It takes the first eligible building in display order and checks the resource icon and Confirm button before tapping once. Both the color and high-contrast readings can flag a hero. The existing **Allow Hero Upgrades** setting opts into hero selection.

With auto walls enabled, regular building upgrades go first when the resource shown on an affordable card meets its threshold. The bot rechecks the bars and builder count after each attempt. It reserves the last regular builder for walls. If more than one builder remains free, it waits until a later cycle to upgrade walls.

At exactly one free regular builder, the bot checks Gold and Elixir independently. It uses Elixir when both meet their thresholds, Gold when only Gold qualifies, and skips walls when neither qualifies. Dark Elixir does not affect walls. The bot scrolls down four times, then searches from the bottom up. It chooses the lowest readable white wall price on the first matching page. The first tap uses the shared part of **Upgrade More**. Older center marks are corrected using the **Add Wall (+1)** position. It adds one wall at a time, up to four total. If the price turns red, it taps Remove once and checks that the price is white again. It taps Okay when the displayed total matches the selected currency and buys a whole number of walls within the requested batch. If the game selected fewer walls, the displayed total determines the actual count. An unreadable total or a gem offer is cleared and skipped.

### Emulator and inactivity recovery

During an active run the bot relaunches the selected emulator if it closes. Every hour it closes and starts that emulator again, waits for Android, then reopens Clash and detects the village. This can interrupt a battle or other activity in that emulator. Pause or the configured auto-stop ends the session and cancels future restarts. The hourly schedule is independent of reload checks.

At startup, every 15 minutes during a run, and on a flow error, the controller checks a fresh Android frame for the disconnect dialog. It locates Reload Game or Reconnect by OCR, taps the detected label, waits 10 seconds, and starts village detection again. Pausing cancels the restart. Recovery preserves the auto-stop timer.

### Habumi: installing the emulator and Clash of Clans without Play Store

On Windows 11 ARM64 devices using **Habumi** (`127.0.0.1:15555`), signing into Google Play Store inside the emulated Android device can be unreliable when installing or updating Clash of Clans. Open the **ADB** tab, select **Habumi**, and click **Habumi / CoC Setup**:

- **Full Setup: Install Habumi (ARM64) + Clash of Clans:** Downloads and SHA-256 verifies the official `Goribesh/Habumi` Windows ARM64 release (if not already installed), launches and waits for Android boot over ADB, then automatically downloads and sideloads verified Clash of Clans XAPK/split APKs.
- **Install Habumi Emulator Only (Windows on ARM64):** Downloads, verifies via `SHA256SUMS.txt`, extracts, and boots Habumi on its own.
- **Auto Install / Update Clash of Clans Only:** Queries the latest Clash of Clans release for your device ABI, verifies Supercell’s signing certificate SHA-1 and package SHA-1 checksum, extracts split APKs safely, and installs via `adb install-multiple`. If an older Play Store install rejects an in-place update, make sure your village is linked to **Supercell ID**, confirm clean uninstall + reinstall when prompted, and the already-downloaded package is reused automatically.
- **Install Clash from Local `.xapk` / `.apks` / `.apk` File:** Sideloads any local Android APK or split bundle you downloaded manually.
- **Install Aurora Store (F-Droid Fallback):** Installs the official F-Droid build of **Aurora Store** over ADB so you can browse or update apps directly inside Habumi without Google Play Store login.

The standalone EXE includes the Habumi setup helper. Use **Habumi / CoC Setup** to run it. For older installations with a separate helper in the `bin` folder, you can also run it from the app directory.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File bin\habumi_clash_installer.ps1 -Serial 127.0.0.1:15555 -Mode FullSetup
```
