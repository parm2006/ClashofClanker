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
5. Review **Farming** and **Settings** (see [Auto-Farm & Upgrades](https://parm2006.github.io/ClashofClanker/guides/auto-farm-upgrades/)), return to your Main Village, and click **Start Bot** (`Ctrl + Shift + F1`).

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
| Fallback (ARM) | [Habumi](https://github.com/Goribesh/Habumi) | `127.0.0.1:15555` | Download Habumi, enable Windows Hypervisor Platform, install CoC, and select Habumi in **ADB** (includes crash watchdog). |

## Calibration

Keep the emulator visible on the active desktop. Hover each target and press **Space** (**Esc** cancels).

### Main Village: 30 steps

Click **Main Calib** (`Ctrl + Shift + Alt + F1`):

| Steps | Targets |
| --- | --- |
| 1–2 | Top-left and bottom-right of the Android game screen only (exclude emulator borders/sidebars). |
| 3 | Village identifier: Dark Elixir drop icon or bar. |
| 4–6 | Dark Elixir, Elixir, and Gold storage threshold bars, in that order. |
| 7–8 | Builder count badge and laboratory count badge. |
| 9–14 | Upgrade More, Add Wall, Remove Wall, Gold wall, Elixir wall, and Confirm buttons. |
| 15–17 | Attack, Find a Match, and green Attack button. |
| 18–20 | Center of Gold coin icon, center of Elixir drop icon (matchmaking), and Next Match. |
| 21–28 | Start/end points for 4 deployment lines: bottom-right, bottom-left, top-left, top-right. |
| 29 | Return Home button. |
| 30 | Resource collectors: press **Space** on each Mine/Collector/Drill, then **Enter** to finish and save. |

Keep all 4 deployment paths at least **10 Android pixels** outside red no-deploy tiles, and avoid panning/zooming during Step 30.

### Builder Base: 13 steps (pending new-UI update)

Run Main Calib first, open Builder Base, and press `Ctrl + Shift + Alt + F2`:

| Steps | Targets |
| --- | --- |
| 1–2 | Builder Base Attack and Find a Match. |
| 3–5 | Three star centers on the results screen. |
| 6–13 | Start/end points for 4 deployment lines (same side order), pressing **Enter** after Step 13. |

Recalibrate if you change emulator, resolution, viewport layout, or move collectors. Moving the window on your desktop does not require recalibration.

## Automated behavior

- **Main Village loop:** Collects resources, checks upgrade thresholds/badges, filters loot (skips only if *both* Gold and Elixir fall below limits), deploys troops/siege/heroes/spells across 4 lines, triggers hero abilities, and returns home. Works with any army (spam armies like **Mass Dragons** perform best).
- **Auto-upgrades:** Picks top builder/lab items from Supercell’s **Recommended Upgrades** list while skipping Heroes by default (**Allow Hero Upgrades** overrides this; **No upgrades** disables all upgrades). Pet and workshop upgrades are not automated.
- **Builder Base:** Queued for a new-UI update.

## Hotkeys

| Hotkey | Action |
| --- | --- |
| `Ctrl + Shift + F1` | Start bot loop |
| `Ctrl + Shift + F2` | Pause bot loop |
| `Ctrl + Shift + Alt + F1` | Start/cancel Main Village calibration |
| `Ctrl + Shift + Alt + F2` | Start/cancel Builder Base calibration |
| `Space` / `Enter` / `Esc` | Record step / finish final step / cancel calibration |

## Troubleshooting

Once calibrated, the bot runs behind other windows or on another virtual desktop via ADB as long as CoC stays open inside Android.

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
   powershell -NoProfile -ExecutionPolicy Bypass -File packaging/build_release.ps1 -Version "3.0.3"
   powershell -NoProfile -ExecutionPolicy Bypass -File packaging/build_installer_cpp.ps1 -RunTests -WriteChecksums
   ```

Licensed under [GNU GPL v3](../LICENSE). Automated play violates Supercell’s Terms of Service and carries account suspension/ban risk; use at your own risk.
