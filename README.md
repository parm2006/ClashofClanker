# Clash of Clanker

Free, open-source clash bot for Windows updated for the current Clash of Clans UI. Runs **100% in the background via ADB**, leaving your mouse and keyboard free.

## What it does

- **Main Village** — Collects resources, checks storage thresholds, searches for bases, deploys troop slots 1–3, siege Z, heroes Q/W/E/R and spell A, triggers hero abilities, and returns home. Set taps per troop slot in Settings (14 each by default). See the [Auto-Farm & Upgrades Guide](https://parm2006.github.io/ClashofClanker/guides/auto-farm-upgrades/).
- **Hero-safe auto-upgrades** — Uses Supercell’s **Recommended Upgrades** list for builders, lab, and walls while **skipping Heroes by default** (toggle **Allow Hero Upgrades** or **No upgrades** in **Settings**).
- **Frameless Windows controller** — Saves settings automatically to `config.ini`, logs runs, supports auto-stop timers, includes one-click self-updates in the **Update** tab, recovers from reloads/crashes, and compares cleanly as a free [MyBot Alternative](https://parm2006.github.io/ClashofClanker/guides/mybot-alternative/).

## Limits

- Controls one emulator at a time (keep Clash of Clans in the foreground inside Android).
- Builder Base automation is pending a new-UI update; pet and workshop upgrades are unfinished.
- Minimize Google Play Games or switch desktops while ADB runs. Press **Ctrl+Shift+F3** to show the player again.
- Recalibrate if you move collectors or change resolution.

## Quick start (Windows)

1. Install Clash of Clans in the [Google Play Games Developer Emulator Guide](https://parm2006.github.io/ClashofClanker/guides/google-play-games/) or the [BlueStacks 5 Setup Guide](https://parm2006.github.io/ClashofClanker/guides/bluestacks/) ([Habumi](https://github.com/Goribesh/Habumi) fallback for Windows on ARM).
2. Download and run **[ClashOfClankerSetup.exe](https://github.com/parm2006/ClashofClanker/releases/latest/download/ClashOfClankerSetup.exe)** (~343 KB per-user web installer — [Installer SHA-256](https://github.com/parm2006/ClashofClanker/releases/latest/download/SHA256SUMS.txt)). No Python, Rust, AutoHotkey, or ADB setup required. Later updates run directly from the built-in **Update** tab while keeping `config.ini`.
3. Open Clash of Clans, launch **Clash of Clanker**, match **Target Window Title** in **Control**, pick your emulator in **ADB**, and click **Test Connection**.
4. Run **[Main Calib](docs/Tutorial.md#calibration)** (30 steps), adjust **Farming** / **Settings**, return to your home village, and press `Ctrl + Shift + F1` (**Start Bot**).

## Guides & source

- [Setup, Hotkeys & Troubleshooting](docs/Tutorial.md) · [Building from Source](docs/Tutorial.md#running-or-building-from-source-developers)
- [Homepage](https://parm2006.github.io/ClashofClanker/) · [All Guides](https://parm2006.github.io/ClashofClanker/guides/) · [Google Play Games Guide](https://parm2006.github.io/ClashofClanker/guides/google-play-games/) · [BlueStacks 5 Guide](https://parm2006.github.io/ClashofClanker/guides/bluestacks/) · [MyBot Alternative](https://parm2006.github.io/ClashofClanker/guides/mybot-alternative/) · [Auto-Farm & Upgrades](https://parm2006.github.io/ClashofClanker/guides/auto-farm-upgrades/)
- [All Releases](https://github.com/parm2006/ClashofClanker/releases) · [Report an Issue](https://github.com/parm2006/ClashofClanker/issues) · [GNU GPL v3](LICENSE)

**Botting violates Supercell’s Terms of Service and can lead to a temporary suspension or permanent ban.**
