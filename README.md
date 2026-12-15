# Clash of Clanker

A free, open-source Windows bot for Clash of Clans that supports the updated game interface. It controls your emulator through ADB, so your mouse and keyboard stay completely free.

## What it does

- **Main Village** — Collects resources, checks storage thresholds for upgrades, finds matches, deploys troops, siege machines, heroes and spells, activates hero abilities, and returns home. Works with any army (spam armies like Mass Dragons work best). Optional loot search accepts a base when either Gold or Elixir meets your minimum.
- **Auto-upgrades** — Picks from Supercell’s in-game **Recommended Upgrades** for builders and lab, **skipping Heroes by default** so they stay available for farming. Includes an optional **Allow Hero Upgrades** toggle, optional wall upgrades, and a **No upgrades** switch in Settings.
- **Builder Base (updating for new UI)** — Builder Base automation is queued for an update to match the new Clash of Clans interface.
- **Frameless Windows controller & recovery** — Tiny ~325 KB web installer installs the self-contained ~5 MB Windows app with a native Rust vision engine and bundled ADB tools (no Python, Rust, AutoHotkey, or PATH setup required). Saves settings locally in `config.ini`, logs activity, supports pause and auto-stop timers, runs in the background behind other windows or on another virtual desktop, handles reloads/app recovery, and includes a crash watchdog for Habumi.

## Limits

- One emulator at a time. Keep Clash of Clans open in the foreground inside Android.
- Recommended emulators are **Google Play Games Developer Emulator** and **BlueStacks 5**; **Habumi** is supported as a fallback (e.g. Windows on ARM). The regular Google Play Games consumer app is unsupported.
- Builder Base needs a new-UI update, and pet/workshop upgrades are unfinished. Calibration requires a visible emulator and manual input (moving collectors requires recalibration).

## Quick start (Windows)

No AutoHotkey, Python, Rust, `uv`, or manual `adb.exe` setup is needed.

1. Install Clash of Clans in **Google Play Games Developer Emulator** or **BlueStacks 5** (recommended) and enable ADB. See the [emulator setup guide](docs/Tutorial.md#emulator-targets-and-setup) ([Google Play Games guide](https://parm2006.github.io/ClashofClanker/guides/google-play-games/) · [BlueStacks 5 guide](https://parm2006.github.io/ClashofClanker/guides/bluestacks/)).
2. Download and run **[ClashOfClanker-Installer.exe](https://github.com/parm2006/ClashofClanker/releases/download/installer-v1/ClashOfClanker-Installer.exe)** (~325 KB per-user web installer — no admin prompt; downloads, SHA-256 verifies, and installs the latest release automatically while preserving `config.ini`), or extract **[ClashOfClanker-Portable.zip](https://github.com/parm2006/ClashofClanker/releases/latest/download/ClashOfClanker-Portable.zip)** from [Releases](https://github.com/parm2006/ClashofClanker/releases/latest) (verify **[installer SHA256SUMS.txt](https://github.com/parm2006/ClashofClanker/releases/download/installer-v1/SHA256SUMS.txt)** / **[app SHA256SUMS.txt](https://github.com/parm2006/ClashofClanker/releases/latest/download/SHA256SUMS.txt)**).
3. Open Clash of Clans and launch **Clash of Clanker**. In **Control**, match **Target Window Title** to your emulator window; in **ADB**, choose your emulator and click **Test Connection**.
4. Run **[Main Calib](docs/Tutorial.md#calibration)** (30 guided steps), review **Farming** and **Settings**, return to your village home screen, and click **Start Bot** (`Ctrl + Shift + F1`).

## Building or running from source

Developers who want to edit scripts, open the manual click visualizer (`ADBcoc_bot_click_visualizer.ahk`), or build the Windows installer themselves can follow the [source & packaging guide](docs/Tutorial.md#running-or-building-from-source).

[Website](https://parm2006.github.io/ClashofClanker/) · [Google Play Games guide](https://parm2006.github.io/ClashofClanker/guides/google-play-games/) · [BlueStacks 5 guide](https://parm2006.github.io/ClashofClanker/guides/bluestacks/) · [MyBot alternative comparison](https://parm2006.github.io/ClashofClanker/guides/mybot-alternative/) · [Auto-farm & upgrades guide](https://parm2006.github.io/ClashofClanker/guides/auto-farm-upgrades/) · [Setup, hotkeys and troubleshooting](docs/Tutorial.md) · [Report an issue](https://github.com/parm2006/ClashofClanker/issues) · [GPL v3](LICENSE)


**Botting violates Supercell’s Terms of Service and can lead to a temporary suspension or permanent ban.**
