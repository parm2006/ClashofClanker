# Clash of Clanker setup and controls

[Back to README](../README.md) · [Releases](https://github.com/parm2006/ClashofClanker/releases/latest) · [Video tutorial](https://youtu.be/OE67o9Qc3Jw) (older interface)

## Requirements

- **Windows 10 or Windows 11 (64-bit).**
- **An ADB-enabled Android emulator with Clash of Clans installed.** Recommended targets are [Google Play Games Developer Emulator](https://developer.android.com/games/playgames/emulator) or [BlueStacks 5](https://www.bluestacks.com/). [Habumi](https://github.com/Goribesh/Habumi) is supported as a fallback (for example on Windows on ARM PCs where the first two are unsupported). The regular Google Play Games desktop app is not the Developer Emulator.

**No extra runtimes required:** The tiny web installer (`ClashOfClanker-Installer.exe`, ~325 KB) downloads, SHA-256 verifies, and installs the latest self-contained release (~5 MB portable bundle), which includes the compiled controller (`ClashOfClanker.exe`), standalone Rust vision engine (`bin/vision_hook.exe`), `bin/adb.exe`, OCR templates, and pinch helper APKs. You do **not** need AutoHotkey, Python, Rust, `uv`, or manual `PATH` edits.

## Quick start

1. Install Clash of Clans in a supported emulator and enable ADB (see [Emulator targets and setup](#emulator-targets-and-setup) below).
2. Download **[ClashOfClanker-Installer.exe](https://github.com/parm2006/ClashofClanker/releases/download/installer-v1/ClashOfClanker-Installer.exe)** and run it (installs per-user to `%LocalAppData%\ClashOfClanker` with no admin prompt, verifies the SHA-256 checksum from GitHub Releases, and creates Start Menu and Desktop shortcuts).
   - Prefer no installer? Download **[ClashOfClanker-Portable.zip](https://github.com/parm2006/ClashofClanker/releases/latest/download/ClashOfClanker-Portable.zip)** from [GitHub Releases](https://github.com/parm2006/ClashofClanker/releases/latest), extract it keeping the folder intact, and double-click **`ClashOfClanker.exe`**.
3. Open Clash of Clans and launch **Clash of Clanker**. In **Control**, set **Target Window Title** to match your emulator window. In **ADB**, select your emulator and click **Test Connection**.
4. Open **Calib** and run **Main Calib** (30 guided steps). Read the [calibration guide](#calibration) before starting.
5. Review **Farming** and **Settings**, return to your Main Village home screen, and click **Start Bot** (`Ctrl + Shift + F1`). Watch the **Activity Log** during the first cycle and use **Pause Bot** (`Ctrl + Shift + F2`) anytime to stop.

Settings and calibration are saved locally in `config.ini` in the app folder. Re-running `ClashOfClanker-Installer.exe` updates to the newest release and preserves your existing `config.ini` automatically. For portable ZIP installs, back up `config.ini` before replacing the folder.

## Controller GUI

Launching **Clash of Clanker** opens the frameless rounded village controller with five tabs. Drag the brown timber header to move the window, use the top-right orbs to pin Always-on-Top (`●`), minimize (`–`), or close (`×`), and check the live header status pill.

Valid settings save automatically: checkboxes apply immediately and edited fields save after a short typing delay. There is no Save Settings button. Invalid or temporarily empty fields retain the previous settings; check the Activity Log for save errors.

| Tab | Controls |
| --- | --- |
| **Control** | Target window title, Start Bot, Pause Bot, live header status pill, Activity Log, and an optional hours/minutes auto-stop timer. Leave it at `0 : 0` for no time limit; set it before starting. |
| **Calib** | Main Village (30 steps) and Builder Base (13 steps, pending new-UI update) calibration buttons, live step prompt, and the 30-step Main Village reference summary. |
| **Farming** | Auto Loot Search, minimum Gold and Elixir limits (initially `500000` each), Auto Wall Upgrade, and the calibrated collector count. |
| **Settings** | **No upgrades** (disables automatic builder, lab, and wall upgrades), **Allow Hero Upgrades** (unchecked by default so Heroes stay awake; checking disables the hero skip filter and picks the top Recommended Upgrade), Battle Load Delay in milliseconds, Builder Base clicks per troop slot, button/deployment position variance, and troop 1–3 deployment click counts. |
| **ADB** | Emulator provider (Google Play Games Developer Emulator, BlueStacks, or Habumi), target serial where applicable, Test Connection, and connection status. |

### Emulator targets and setup

Use **Google Play Games Developer Emulator** or **BlueStacks 5** if your PC supports them. Use **Habumi** only as a fallback (such as Windows on ARM / Snapdragon laptops).

| Priority | Provider | Default ADB serial | How to enable ADB |
| --- | --- | --- | --- |
| Recommended | [Google Play Games Developer Emulator](https://developer.android.com/games/playgames/emulator) | `localhost:6520` (fixed) | Enable hardware virtualization / Hyper-V, install the Developer Emulator (not the consumer Play Games app), sign in, and approve debugging when prompted. ADB is enabled natively. |
| Recommended | [BlueStacks 5](https://www.bluestacks.com/) | `127.0.0.1:5555` (instance port) | Open BlueStacks **Settings → Advanced**, turn **Android Debug Bridge (ADB)** on, note the displayed local port (usually `127.0.0.1:5555`), and click **Save changes**. |
| Fallback (Windows on ARM) | [Habumi](https://github.com/Goribesh/Habumi) | `127.0.0.1:15555` | Download the latest release ZIP from GitHub, extract to its own folder, ensure Virtualization / Windows Hypervisor Platform is enabled, and launch `Habumi.exe` to fetch the Android image and install Clash of Clans. ADB listens on `127.0.0.1:15555`. Because Habumi is experimental, the bot includes an automatic crash watchdog when Habumi is selected. |

Enable ADB in the emulator first and select the serial for the instance running the game. One emulator is controlled at a time; multi-instance and simultaneous control are not supported.

## Calibration

Keep the emulator visible on the active Windows desktop. Hover over each requested point and press **Space**; navigate the game manually when a prompt asks for another menu or screen. **Esc** cancels the active wizard. Follow zoom/reset prompts before recording the next point.

### Main Village: 30 steps

Start **Main Calib** or press **Ctrl + Shift + Alt + F1**.

| Steps | Targets |
| --- | --- |
| 1–2 | Top-left and bottom-right of the visible Android picture, excluding emulator toolbars, sidebars, and black borders. |
| 3 | Village identifier: the Dark Elixir drop icon or bar. |
| 4–6 | Dark Elixir, Elixir, and Gold storage threshold points, in that order. Choose the fill level at which upgrade eligibility should trigger. |
| 7–8 | Builder count badge and laboratory count badge. |
| 9–14 | Upgrade More, Add Wall, Remove Wall, Gold wall upgrade, Elixir wall upgrade, and upgrade confirmation. |
| 15–17 | Battle/Attack, Find a Match, and the green Attack start button. |
| 18–20 | Center of the Gold coin icon, center of the Elixir drop icon during matchmaking, and Next Match. OCR regions are derived from the icon positions. |
| 21–28 | Start/end points for four deployment lines: bottom-right, bottom-left, top-left, top-right. |
| 29 | Return Home button. |
| 30 | Resource collectors: press Space for each Gold Mine, Elixir Collector, or Dark Elixir Drill, then **Enter** to finish and save. |

Keep deployment lines outside the red no-deploy area, including the entire line between endpoints, with at least **10 Android/ADB pixels** of clearance. Do not move the game view while recording collectors.

### Builder Base: 13 steps (pending new-UI update)

Complete Main calibration first so the Android viewport is known. Open the Builder Base and start **BB Calib** or press **Ctrl + Shift + Alt + F2**.

| Steps | Targets |
| --- | --- |
| 1–2 | Builder Base Attack and Find a Match. |
| 3–5 | Centers of the three stars on the Overall Damage results screen. |
| 6–13 | Start/end points for the four Builder Base deployment lines, in the same side order as Main Village. |

Record the last endpoint with Space, then press **Enter** to finish and save.

Recalibrate after switching provider/device, changing the Android display resolution, changing the viewport/window layout, or moving resource collectors in your village layout. Calibration is tied to the selected provider, serial, and viewport. Moving an emulator window on your desktop alone does not require new points.

Loot search skips a base only when **both** Gold and Elixir are below their limits; meeting either limit is enough to proceed. Disabling Auto Loot Search bypasses this filter.

## Automated behavior

- **Main Village:** resource collection, resource-threshold checks, available builder/laboratory upgrade paths, matchmaking, optional Gold/Elixir loot filtering, troop/siege/hero/spell deployment, hero abilities, and Return Home.
- **Armies:** works with any army composition, but because deployment sweeps along your four calibrated lines rather than smart targeting, spam-friendly armies like **Mass Dragons** perform best.
- **Auto-upgrades:** picks from Supercell’s in-game **Recommended Upgrades** list and **skips Heroes by default** so your heroes stay available for farming. Check **Allow Hero Upgrades** in Settings to bypass the hero filter, or enable **No upgrades** to disable automatic upgrades completely.
- **Wall upgrades:** controlled by Enable Auto Wall Upgrade and calibrated storage threshold checks.
- **Builder Base (needs new-UI update):** Builder Base automation has not yet been updated for the latest Clash of Clans interface. Once updated, single-stage bases (below BH6) may still run less efficiently than two-stage attacks.
- **Recovery:** reload detection and Clash app recovery, plus an automatic watchdog that restarts Habumi if the fallback emulator crashes. Failures and retries appear in the Activity Log.

Upgrade actions can spend in-game resources. Pet and workshop upgrade paths are unfinished and are not automated.

## Hotkeys

| Hotkey | Action |
| --- | --- |
| Ctrl + Shift + F1 | Start; detect the current village and select its loop. |
| Ctrl + Shift + F2 | Pause the bot loop. |
| Ctrl + Shift + Alt + F1 | Start/cancel Main Village calibration. |
| Ctrl + Shift + Alt + F2 | Start/cancel Builder Base calibration. |
| Space | Record the requested calibration point. |
| Enter | Finish calibration at its final step. |
| Esc | Cancel active calibration; otherwise exit when the bot GUI has focus. |

## Background operation and troubleshooting

After calibration, the bot runs fully in the background via ADB without blocking your mouse or keyboard—the emulator can stay behind other windows or on another Windows virtual desktop. Runtime checks use ADB to verify the selected device and that Clash of Clans is the foreground **Android app**. Calibration still requires a visible emulator on the active desktop.

| Problem | Check |
| --- | --- |
| ADB connection fails | Enable ADB inside your emulator, verify the provider and serial in the **ADB** tab, and click **Test Connection**. If an RSA debugging prompt appears inside the emulator, click **Allow**. |
| Target window is not found | Match Target Window Title in **Control** to the emulator's actual Windows title and keep it visible during calibration. |
| Calibration is rejected or taps miss | Re-run Main calibration with exact Android viewport bounds (excluding emulator borders/toolbars). Recalibrate after resolution, viewport, or collector layout changes. |
| Loot or upgrade reads are wrong | Check calibrated icon/threshold points and game layout. Make sure `bin\vision_hook.exe` and `OCRimages\cropped images\` are intact in the app folder. |
| Another controller is already running | Close any other running Clash of Clanker (or visualizer) instance before launching a new one. |

## Updating and reporting issues

- **Web Installer:** Close Clash of Clanker and re-run `ClashOfClanker-Installer.exe` — it fetches and SHA-256 verifies the newest release automatically while preserving your existing `config.ini`.
- **Portable ZIP:** Extract the new ZIP and copy your existing `config.ini` into the new folder.

[Report issues](https://github.com/parm2006/ClashofClanker/issues) with your emulator/provider, display resolution, reproduction steps, and relevant Activity Log output.

---

## Running or building from source (developers)

Most users should run `ClashOfClanker-Installer.exe` instead. If you want to edit the source scripts, run the manual click visualizer, or build packages yourself:

1. **Prerequisites:** [AutoHotkey v2](https://www.autohotkey.com/) (with Ahk2Exe), [Rust (`cargo`)](https://rustup.rs/) to build `src/vision_rs`, and Visual Studio C++ Build Tools (to build `ClashOfClanker-Installer.exe` or custom-hardened `AutoHotkey64.exe`). *(Optional: [NSIS](https://nsis.sourceforge.io/) / Inno Setup for offline `ClashOfClanker-Setup.exe`, or [uv](https://docs.astral.sh/uv/getting-started/installation/) + `uv sync --locked` for Python tests.)*
2. **Clone and run from source:**
   ```powershell
   git clone https://github.com/parm2006/ClashofClanker.git
   cd ClashofClanker
   ```
   Double-click **`ADBcoc_bot.ahk`** to run from source.
3. **Build standalone release packages:**
   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File packaging/build_release.ps1 -Version "3.0.2" -SkipInstaller
   powershell -NoProfile -ExecutionPolicy Bypass -File packaging/build_installer_cpp.ps1 -RunTests -WriteChecksums
   ```
   This compiles `ClashOfClanker.exe`, builds the ~1 MB standalone Rust `bin/vision_hook.exe`, bundles `adb.exe`, OCR templates, and pinch APKs into `dist/ClashOfClanker-Portable.zip`, and compiles the standalone C++ web installer (`dist/ClashOfClanker-Installer.exe`). (Add `-DownloadAdb` or `-BuildCustomAhkBase` to `build_release.ps1` as needed.)
4. **Manual click visualizer (developer testing):**
   Close the main bot and launch **`ADBcoc_bot_click_visualizer.ahk`** to inspect OCR/read regions (`pink taps`, `cyan gestures`, `yellow read regions`) or trigger individual actions and single cycles. **These actions send real live game inputs** and can spend resources or deploy troops.

Do not commit personal `config.ini`, `.venv`, `dist/`, `build/`, or scratch screenshots.

## License and disclaimer

Licensed under [GNU GPL v3](../LICENSE).

This project is for educational purposes. Automated botting is against Supercell's Terms of Service and can result in temporary or permanent account suspension. Use at your own risk; the authors and contributors are not responsible for account actions or damages.
