<div align="center">

# Milkyway Shell

**A modular, ultra-low-RAM Desktop Shell, Semantic Launcher & Unified Lock Screen for Linux + Hyprland**

[![Linux](https://img.shields.io/badge/Linux-Multi--Distro-1793D1?style=for-the-badge&logo=linux&logoColor=white)](https://kernel.org/)
[![Hyprland](https://img.shields.io/badge/Hyprland-58E1FF?style=for-the-badge&logo=wayland&logoColor=black)](https://hyprland.org/)
[![Waybar](https://img.shields.io/badge/Waybar-Status_Bar-7AA2F7?style=for-the-badge)](https://github.com/Alexays/Waybar)
[![Eww](https://img.shields.io/badge/Eww-0.5.0_Widgets-CBA6F7?style=for-the-badge)](https://github.com/elkowar/eww)
[![Quickshell](https://img.shields.io/badge/Quickshell-Lock_Screen-F5C2E7?style=for-the-badge)](https://quickshell.outfoxxed.me/)
[![License: MIT](https://img.shields.io/badge/License-MIT-A6E3A1?style=for-the-badge)](LICENSE)

*Event-drivei an **Waybar + Eww + Quickshell + Rofi** desktop environment built for speed, tiny idle RAM footprint, decoupled theming, synced calendars & tasks, and zero-effort portability across laptops and desktops.*

[Quick Start](#installation) · [Theme & Palettes](#themes--customization) · [Interactive Widgets](#popups--widgets-overview) · [Lock Screen](#unified-lock-screen) · [Architecture](#architecture--low-ram-design) · [Changelog](CHANGELOG.md)

![Milkyway Shell Default Wallpaper](assets/wallpapers/milkyway-default.jpg)

</div>

---

## Highlights

- **"Milkyway Meridian" Architecture (`meridian` × `minimal`) + 12 Color Palettes (`v8.0.5`):** Complete blank-page UI reconstruction ([`docs/design-v10.md`](docs/design-v10.md), [`docs/redesign-inventory.md`](docs/redesign-inventory.md)) built around the flush `36px` **`meridian`** Console Rail (optically centered `[ 󰣇 ]` notch, legacy `minimal-flat` normalized automatically) and sharp chamfered **`minimal` (*Milkyway Meridian*)** design tokens (`#111317` Carbon Dark / `#f3f4f6` Porcelain Light × Mineral Teal `#2dd4bf` & Copper `#e5a95c`), paired with **12 color palettes** + swatch previews, live **`--wallpaper` accent extraction**, **Top / Bottom bar positioning**, **click-to-reveal `group/tray-drawer`**, per-module visibility toggles, two-pane **Quickshell Meridian Calendar** (Month/Year dropdowns, leap-year & future holiday accuracy, `Planner` / `Feeds` / `Tasks`), upgraded **Audio Deck**, Launcher **Tasks** tab (`+` composer, circular tick -> `COMPLETED (N)` strikethrough, delete), Settings Studio, Lock Screen visuals, SwayNC, and **`Super + F4`** Wlogout power menu.
- **Unified `milkywayd` Rust Core, Schema `v900` & Snapshots (`core/`):** Modular zero-dependency Cargo workspace (`milkyway-ipc` protocol v2, `milkyway-config` `schema_version: 900` with transactional stage/apply/rollback and automatic `v601`/`v700`/`v800` → `v900` migration, `milkyway-state` authoritative subsystem owners, `milkyway-telemetry` native Linux `/proc`+`/sys`+`hwmon` collector, and `milkywayd` daemon prioritized by `milkyway daemon|health|telemetry` with Python fallback), paired with atomic tarball snapshots (`milkyway snapshot create|list|restore`).
- **Milkyway Design System v9 (`ui/design-system/` + `ui/components/`) & 15-Section Settings Studio:** Single-`FileView` [`Tokens.qml`](ui/design-system/Tokens.qml) + [`Motion.qml`](ui/design-system/Motion.qml) and 10 shared `MW*` QML components cascade neutral graphite/porcelain **`Auto | Light | Dark` × `Minimal | Clear | Tinted`** tokens across Waybar (`minimal-flat`), the Bento **Quickshell Control Center / Notification Center / Media Pill** (`ui/quickshell/control-center/`), **Quickshell Hardware OSD** (`ui/quickshell/osd/`), **Universal Launcher** (`launcher/`, with search history excluding exam-isolated `code`), **Settings Studio v9** ([`settings/`](settings/), 15 searchable sections + live Preview/Apply/Cancel/Rollback), **Lock Screen** (`lock/`, sharp full-bleed wallpaper default + macOS restraint with intact PAM/nonce/`Alt+P` security), SwayNC, Rofi, Eww, StandBy, and Wlogout.
- **Milkyway Intelligence Engine (`code_engine`, `math_engine`, `ai-assist`) & Customizable Launcher Tabs:** Added offline compiler-verified **33-algorithm × 4-language (`C`, `C++`, `Python`, `Java`) DSA Code Engine** ([`scripts/code_engine.py`](scripts/code_engine.py)) with sample I/O and interactive language-switcher copy tabs—**strictly isolated to the dedicated `Code` tab** (exam-safe: never surfaces in `All` or other tabs)—plus `plot <expr>` 2D coordinate plotting in [`scripts/math_engine.py`](scripts/math_engine.py), risk-classified AI execution ([`scripts/ai-assist.py`](scripts/ai-assist.py)), and live **Customize Launcher Tabs** in **Milkyway Settings → `Launcher Tabs`** (hide/show built-in tabs including 1-click **Hide Code Tab**, or create custom `Apps`, `Files`, `Web & Cmd`, and `Windows` tabs).
- **Scoped Extensions Sandbox (`extensions/`):** Manifest-validated out-of-process extensions ([`scripts/extensions.py`](scripts/extensions.py)) with strict permission allowlists (`state.read:*`, `notify`, `launcher.items`).
- **Separated Date & Clock Controls:** Clicking the **Date** pill opens **Calendar & Tasks** (`Month` | `Agenda & Sync` | `Tasks`); clicking the **Time** pill opens **Clock Tools** (`Timer`, `Alarm`, `Stopwatch` with laps, `Pomodoro`, `12h/24h` toggle).
- **Multi-Country Holidays, Telugu Festivals & `.ics` Sync:** Clickable calendar grid with amber holiday indicators, built-in **India (`IN`), US, UK, CA, AU, DE, JP, SG** (+ any 2-letter ISO code via `date.nager.at`), **Telugu & AP/Telangana regional festivals**, `https://` / `webcal://` / local `.ics` parsing with `RRULE` & `EXDATE`, `khal` / `gcalcli` fallback, and bidirectional **Tasks** synced across Calendar and Control Center.
- **Unified Quickshell + Hyprlock Lock Screen:** `WlSessionLock` primary UI with `hyprlock` fallback, synced to `minimal` + active Waybar palette, hardware-gated `fprintd` status (with mandatory password fallback), live `systemd-inhibit` badges in Quick Controls, interactive Volume & Brightness sliders, Bluetooth, DND, Power Profile cycling (`powerprofilesctl`), Awake/Caffeine toggle, Wi-Fi switcher, **Notification Privacy Mode** (`Private` / `Preview`), **offline METAR/Open-Meteo Weather popover (`Alt+C`)**, blurred-art expandable **`MediaPill`**, and the redesigned GNOME/macOS-style **Milkyway Settings** (`milkyway settings`).
- **Hardware Telemetry, AI Safe Command Assistant & Smart Clipboard:** GPU clock/VRAM & `hwmon` fan/power telemetry ([`sysperf.sh`](eww/scripts/sysperf.sh)), BlueZ codec switching, saved Wi-Fi/hotspot/QR management, `fuser /dev/video*` camera privacy detection, streaming Ollama/cloud AI with risk-classified command confirmation ([`scripts/ai-assist.py`](scripts/ai-assist.py)), and 60s auto-expiring sensitive OTP/token clipboard protection.
- **Smart Notification Center & Frosted Toasts:** App-grouped expandable **Stacks**, **All**, **Urgent**, and **Muted** tabs with debounced search, **OTP verification code copy** & **Open Link** action chips, timed **DND snooze (`15m` / `1h`)**, per-app muting, Privacy Shield toast suppression, and palette-synced right-side **SwayNC** toasts ([`swaync/`](swaync/)). Network popup includes live `↓/↑` interface throughput, Wi-Fi rescan/passphrase prompts, and VPN / Tailscale toggle.
- **MPRIS Media Hub & Live Weather Telemetry:** Dynamic player priority (`followed` → `Playing` → `Paused`), per-app PipeWire stream volume, dynamic 2-color album-art accents, Cava bars, synced lyrics (`lyrics.py`), and multi-source Weather powered by **live airport METAR stations (`aviationweather.gov`) + MET Norway + Open-Meteo `best_match` + Air Quality (AQI)** with 12h hourly & 5-day outlooks.
- **Ultra-Low-RAM & Hyprland-Scoped Design:** Waybar modules use `interval: once` + `RTMIN` signals (`7–12`), Python daemons run with `PYTHONDONTWRITEBYTECODE=1` / `PYTHONOPTIMIZE=1`, animations pause when idle, and every systemd unit uses `ConditionEnvironment=HYPRLAND_INSTANCE_SIGNATURE` so non-Hyprland sessions stay untouched.

---

## Requirements

- **OS:** **Arch Linux / Omarchy** (native `pacman` + AUR), **Fedora / Nobara / RHEL** (`dnf`), **Fedora Atomic / Silverblue / Kinoite / Bazzite** (`rpm-ostree`), **Debian / Ubuntu / Mint / Pop!_OS / Kali** (`apt`), **openSUSE** (`zypper`), **Void** (`xbps`), **Alpine** (`apk`), **Gentoo** (`emerge`), and **NixOS** (`--with-deps` + distro auto-detection)
- **Session:** Wayland + **Hyprland** (`hyprland.lua` or `hyprland.conf`)
- **Core Stack:** `waybar`, `eww`, `hyprlock`, `hypridle`, `rofi`, `swaync`, `python3`, `jq` (plus optional `quickshell` with automatic `rofi` + `hyprlock` fallbacks)

---

## Installation

### 1. Clone the Repository

```bash
git clone https://github.com/OVSSVARUN-2007/waybar-arch-V.git ~/.local/src/milkyway-shell
cd ~/.local/src/milkyway-shell
```

### 2. Run the Installer

```bash
chmod +x ./install.sh ./install-deps.sh
./install.sh --with-deps
```

`install.sh` automatically handles:

- Detecting your Linux distro (`/etc/os-release` + Omarchy) and installing packages via `pacman`+AUR, `dnf` (with `solopasha/hyprland` COPR), `rpm-ostree`, `apt`, `zypper`, `xbps`, `apk`, or `emerge`, plus **JetBrainsMono Nerd Font**, a wallpaper daemon (`swww`/`hyprpaper`/`swaybg`), Wayland `eww` Cargo fallback, and `ImageMagick` (`magick`/`convert`) / `fd` (`fd`/`fdfind`) compatibility.
- Backing up existing unlinked directories & Hyprland configs in `~/.config/` with a timestamp (`*.bak-YYYYMMDD-HHMMSS`).
- Symlinking `waybar`, `eww`, `lock`, `launcher`, `rofi`, `settings`, `wlogout`, `swaync`, `hypr/waybar-eww.conf`, `systemd/user/*`, the `Milkyway Settings` `.desktop` entry, and the `git pull` `post-merge` security check hook.
- Auto-wiring `hyprland.lua` or `hyprland.conf` with Milkyway Shell autostart, shortcuts (`SUPER + R`, `SUPER + L`, `SUPER + SHIFT + L`, `Escape`, `SUPER + SHIFT + V/C`), glass blur rules, default wallpaper, and running `milkyway security`.

> Keep everything updated and security-verified anytime with **`milkyway update`** (updates both your local distro repos/packages and Milkyway Shell, then runs **`milkyway security`**). Already have dependencies installed? Run `./install.sh` without `--with-deps` (or `./install.sh --no-deps`).

<details>
<summary>View packages installed by <code>install-deps.sh</code> and manual symlink steps</summary>

- **Supported package managers:**
  - **Arch / Omarchy (`pacman` + AUR):** `waybar`, `hyprlock`, `hypridle`, `swaync`, `rofi`, `cava`, `playerctl`, `brightnessctl`, `grim`, `slurp`, `wf-recorder`, `hyprsunset`, `swww`, `hyprpolkitagent`, `networkmanager`, `bluez`, `bluez-utils`, `power-profiles-daemon`, `matugen`, `python-pillow`, `imagemagick`, `jq`, `socat`, `curl`, `bc`, `pamixer`, `libpulse`, `pipewire-pulse`, `wireplumber`, `inotify-tools`, `wl-clipboard`, `cliphist`, `fd`, `fzf`, `libqalculate`, `noto-fonts-emoji`, `inter-font`, `ttf-jetbrains-mono-nerd`, `khal`, plus AUR `eww`, `wlogout`, `quickshell`
  - **Fedora / Fedora Atomic / Debian / Ubuntu / openSUSE / Void / Alpine / Gentoo / NixOS:** `./install-deps.sh --dry-run` previews exact distro packages, COPR/overlay setup, `JetBrainsMono Nerd Font`, `cliphist`, and Wayland `eww` build fallback before installing.

Manual linking (if you prefer not to run `install.sh`):

```bash
REPO="$HOME/Desktop/Projects/waybar-arch"
mkdir -p ~/.config/hypr ~/.config/systemd/user
ln -sfn "$REPO/waybar" ~/.config/waybar
ln -sfn "$REPO/eww" ~/.config/eww
ln -sfn "$REPO/lock" ~/.config/lock
ln -sfn "$REPO/rofi" ~/.config/rofi
ln -sfn "$REPO/wlogout" ~/.config/wlogout
ln -sfn "$REPO/swaync" ~/.config/swaync
ln -sfn "$REPO/hypr/waybar-eww.conf" ~/.config/hypr/waybar-eww.conf
ln -sfn "$REPO"/systemd/user/* ~/.config/systemd/user/
```

</details>

### 3. Wire into Hyprland

Make sure there is no duplicate `exec-once = waybar` or competing notification daemon (`mako`/`dunst`) alongside `swaync`:

- **Standard config (`~/.config/hypr/hyprland.conf`):**
  `install.sh` appends this line automatically if `waybar-eww.conf` isn't already sourced:

  ```ini
  source = ~/.config/hypr/waybar-eww.conf
  ```

- **Lua config (`~/.config/hypr/hyprland.lua`):**
  Start `swaync` and `~/.config/waybar/scripts/start-shell.sh` on startup, keep blur/popin rules for `^(waybar|eww-popup|eww-island)$`, and bind `Escape` (non-consuming) to `~/.config/eww/scripts/popup-toggle.sh --escape`.

### 4. Set Style & Start Services

```bash
# Apply active minimal-flat layout + palette + Normal Minimal surface (or switch palettes via Control Center / Milkyway Settings)
~/.config/waybar/switch-theme.sh minimal-flat --palette catppuccin --popup-style minimal --fixed

# Reload & start systemd user services
systemctl --user daemon-reload
systemctl --user enable --now waybar-shell.target
~/.config/waybar/scripts/start-shell.sh
```

> [!NOTE]
> **Laptops & Desktops:** On desktops without `BAT*` or internal panel backlights, battery/charging indicators stay hidden cleanly and brightness controls no-op safely. On laptops, ensure `NetworkManager`, `bluetooth`, and `power-profiles-daemon` systemd system services are enabled (`sudo systemctl enable --now NetworkManager bluetooth power-profiles-daemon`).

---

## Themes & Customization

Open **Milkyway Settings (`milkyway settings`) → `Appearance`**, **Control Center (`󰒓`) → `Styles`**, or run [`switch-theme.sh`](waybar/switch-theme.sh) from a terminal:

| Surface / Selector | Available Options |
| --- | --- |
| **Bar Layout (Active)** | `minimal-flat` *(clean edge-to-edge strip; additional bar layouts removed for now)* |
| **UI Surface Style (Active)** | `minimal` (**Normal Minimal** matte surface with subtle 1px borders; extra styles removed for now) |
| **Color Palettes (12 Presets)** | `style-default`, `minimal-dark` (*Graphite*), `catppuccin` (*Mocha*), `rose-pine`, `tokyo-night`, `dracula`, `everforest` (*Forest*), `kanagawa`, `nord`, `gruvbox`, `obsidian`, `synthwave` |
| **Adaptive Wallpaper Mode** | `--wallpaper` (auto-detects current wallpaper via `swww` / `hyprpaper` / `matugen` / ImageMagick) |

```bash
# Examples
~/.config/waybar/switch-theme.sh minimal-flat --palette catppuccin --ui-style minimal --fixed
~/.config/waybar/switch-theme.sh minimal-flat --palette nord --ui-style minimal --fixed
~/.config/waybar/switch-theme.sh minimal-flat --wallpaper /path/to/wallpaper.jpg
```

---

## Popups & Widgets Overview

| Bar Trigger / Module | Left Click | Right / Middle Click | Features |
| --- | --- | --- | --- |
| **Launcher (`󰣇`)** | **Quickshell Glass Omni Launcher** (Customizable tabs: `All` \| `AI` \| `Code` \| `Tasks` \| `Apps` \| `Files` \| `Clip` \| `Emoji` \| `Windows` \| `Notes` + custom user tabs, Rofi fallback) | Right: Window Overview · Middle: Quick Actions | Smooth animations, `+` Tasks composer & strikethrough completion, exam-safe Code isolation, hybrid Fuzzy + Semantic search |
| **Date Pill (`󰃭`)** | **Quickshell Meridian Calendar** (`eww` fallback) | Right: Clock Tools | Two-pane `Planner \| Feeds \| Tasks` UI, Month (`Jan–Dec`) & Year (`1900–2100` + custom jump) dropdowns, leap/future-year holiday accuracy, `.ics`/`RRULE` sync |
| **Clock Pill (`󰥔`)** | **Clock Tools** popup | Right: Calendar & Tasks | Timer presets, Alarm + chime, Stopwatch + laps, Pomodoro, 12h/24h |
| **Live Activity Pill** | Routes to active feature (`REC` / Clock / Battery) | — | Surfaces recording, timers, active microphone, or charging state |
| **Media Module** | **Quickshell Media Pill** / Dynamic Island (`eww` fallback) | Middle: Play/Pause · Right: Player Switcher · Scroll: App Vol ±5% | Per-app PipeWire volume, seek & ±10s nudge, Cava bars, dynamic album accents, synced lyrics |
| **Notifications (`󰂚`)** | **Quickshell Notification Center** (`eww` fallback) | Right: Toggle DND · Middle: Clear All | OTP & URL chips, search filter, DND toggle, app alerts, theme-synced SwayNC toasts |
| **Audio / Brightness** | Volume Mixer / Display & Night Light | Middle Audio: Mute · Scroll: ±5% | Per-app PipeWire streams, sink selector, `hyprsunset` blue-light filter |
| **Network (`󰤨`)** | Wi-Fi, Throughput & VPN popup | Right: **Refresh Wi-Fi** · Middle: Toggle Wi-Fi | Live 1 Hz `↓/↑` speed, passphrase prompt, Tailscale/VPN |
| **Bluetooth / Battery** | BT Devices / Power Profile & Health | — | Live scan & connect; wattage, ETA, `powerprofilesctl` |
| **Weather (`󰖐`)** | Weather (`METAR` / `MET.no` / `Open-Meteo` + AQI) | — | Live station readings, 12h hourly + 5-day outlook, UV/AQI/sunrise-sunset, multi-city picker, `°C`/`°F` |
| **Control Center (`󰒓`)** | **Quickshell Master-Detail Control Center** (`eww` fallback) | Right: **Settings** · Middle: **Lock User Image** | Connectivity, Audio Deck Pro (visualizer, sinks, lyrics, per-app streams), Display, Performance, Power, Focus & quick Palette swatch picker |
| **Settings / Power (`⏻`)** | **Milkyway Settings Studio** / **Power Menu** | Right Power: **Lock** · Middle: **Change User Image** | `Wallpapers \| Appearance \| General \| Launcher Tabs \| Intelligence \| Lock \| Privacy \| Keybinds \| Extensions \| System` |

### Omni Launcher & Semantic Search

Launch via **Launcher (`󰣇`)** or `SUPER + R` (`~/.config/waybar/scripts/launcher.sh`, powered by Quickshell [`launcher/`](launcher/) with `rofi -show Search` fallback via `--rofi`). Combines **Damerau-Levenshtein typo-tolerant fuzzy matching** (`gogle` → Chrome), **offline semantic intent & concept similarity** (`listen to songs` → Spotify, `free disk space` → System Monitor, `what is 25 times 45` → `1125`), animated smooth transitions, and a live preview pane:

| Prefix / Trigger | Feature | Example |
| --- | --- | --- |
| *(plain query)* | **Smart App Search** (name, category, keywords, aliases & frecency boost) | `chrome`, `editor` |
| `=` / `calc` / live math | **Symbolic & Scientific Math Engine** (Calculus integrals/derivatives/limits/ODEs/series, Linear Algebra matrices/eigenvalues/vectors, Classical & Coordinate Geometry, Complex Algebra, `plot <expr>` 2D curves via [`math_engine.py`](scripts/math_engine.py) + `qalc`) | `integral of x^2`, `plot sin(x)`, `det([[1,2],[3,4]])`, `triangle (0,0),(4,0),(0,3)` |
| `Code` tab (isolated) / `code <topic>` (Rofi) | **Offline 4-Language DSA Code Engine** (33 verified algorithms across 9 categories in `C`, `C++`, `Python`, `Java` with sample I/O & copy; never leaks into `All` or other tabs) | `what is the code for bubble sort`, `dutch national flag in java` |
| `clip` | **Clipboard History** (`cliphist` text & image picker) | `clip` |
| `:` | **Emoji Search** (1,736 offline searchable emojis, copies on Enter) | `:fire`, `:emoji` |
| `>` / `man` | **Command Search** (terminal runner with held output) & **Manpage Reader** | `> fastfetch`, `man fd` |
| `g` / `yt` / `gh` / `wiki` | **Web Search** (Google, YouTube, GitHub, Wikipedia) | `g Arch Linux`, `yt Hyprland`, `gh pytorch`, `wiki Linux` |
| `web` / `bm` | **Open Website** & **Bookmarks** (`bm add <url> <title>`) | `web github.com`, `bm` |
| `dict` / `color` | **Dictionary** (phonetics, definitions & synonyms) & **Color Converter** (Hex/RGB/HSL) | `dict ephemeral`, `color #89b4fa` |
| `unit` | **Unit Converter** (`10 km to miles`, `100 C to F`, data/mass/speed) | `unit 10 km to miles` |
| `time` | **World Clock** (IANA timezones & major cities with UTC/local delta) | `time Tokyo` |
| `ai` | **AI Search** (local Ollama, Gemini/OpenAI key in `config.json`, or web AI fallback) | `ai explain wayland` |
| `win` | **Window Switcher** (`hyprctl` live Hyprland windows) | `win` |
| `find` / `fd` / `~/` | **File Finder** (`fd` home search) & **Direct Path Browser** | `find waybar`, `~/Desktop` |
| `sys` / `kill` | **System Monitor** & **Process Killer** (`SIGTERM` by PID/name) | `sys`, `kill firefox` |
| `wifi` / `bt` | **Wi-Fi Manager** (`nmcli` + passphrase prompt) & **Bluetooth Toggle** | `wifi`, `bt` |
| `note` | **Quick Notes** (persistent local notes add/copy/delete) | `note buy coffee` |
| `theme` / `shot` / `timer` | **Waybar/Rofi Theme Switcher**, **Region Screenshot** & **Countdown Timer** | `theme`, `shot`, `timer 10` |
| `power` | **Power Menu** (`lock`, `suspend`, `hibernate`, `logout`, `reboot`, `shutdown`) | `power shutdown` |

---

## Unified Lock Screen

Bundled under [`lock/`](lock/) with Quickshell (`WlSessionLock`, default) and `hyprlock` fallback:

- **Palette Sync (`theme = waybar`):** Automatically adopts active Waybar colors, `$on-accent`, surface style (`glass` / `minimal`), 12h/24h setting, and configurable blur intensity (`soft` / `balanced` / `deep`) via [`generate-colors.sh`](waybar/scripts/generate-colors.sh) and [`Theme.qml`](lock/components/Theme.qml).
- **Clock Styles, User Image & Multi-Monitor:** Switch between **`Minimal`**, **`Split`**, and **`Compact`** clock styles and update/reset your circular **`~/.face`** user avatar directly from **Waybar (`󰒓` / `⏻` Middle-Click)** or **Settings → `Lock`** ([`set-avatar.sh`](lock/scripts/set-avatar.sh)); secondary monitors render a quiet ambient clock.
- **Interactive Lock HUD & Hardened Security:** Isolated `lock.sh` process supervisor (`flock` single-instance guard, zero IPC unlock, cryptographic unlock nonce, automatic `hyprlock` crash-recovery fallback, lock-before-suspend verification), concurrent PAM support (**Password** + `fprintd` + optional FIDO2/U2F templates in `lock/pam/`), **pre-lock dim grace warning**, immediate **`Alt + P` Strict Privacy** enforced inside data providers (requires PAM auth to disable), local sanitized **intrusion monitor** (`"N unsuccessful unlock attempts"` pill + post-unlock dashboard / `milkyway lock --audit`), live Timer/Pomodoro & Next Event pills, Volume/Brightness/Wi-Fi/Bluetooth popovers, `cava` `MediaPill`, auto-clear input, and `Esc` display sleep.
- **Safe Preview Mode (no session lock):**

  ```bash
  ~/.config/lock/lock.sh --preview
  ```

---

## Architecture & Low-RAM Design

```mermaid
flowchart LR
    HYPR["Hyprland + IPC Watcher"] -->|events / RTMIN+12| BUS["milkywayd Unix Event Bus"]
    DAEMONS["Daemons (clock, media, notif, clip)"] -->|publish| BUS
    BUS -->|atomic state + RTMIN+7/8/9| WB["Waybar (active-config + active-style)"]
    BUS --> EWW["Eww Daemon (0.5.0)"]
    WB -->|Left / Right Click| TOGGLE["popup-toggle.sh (focus monitor + single-popup guard)"]
    TOGGLE --> EWW
    ENGINE["style-engine.py (minimal) + generate-colors.sh"] -->|CSS / SCSS / JSON / RASI| WB & EWW & LOCK["Quickshell / hyprlock / Wlogout / SwayNC"]
```

- **Systemd User Target (`waybar-shell.target`):** Manages `milkyway-daemon.service`, `eww-daemon.service`, `waybar-shell.service`, `waybar-clock.service`, `waybar-media.service`, `waybar-notif-watcher.service`, `waybar-hypr-ipc.service`, and `waybar-clipboard.service`.
- **Packaging Templates:** Starter distribution packaging manifests live under [`packaging/arch/PKGBUILD`](packaging/arch/PKGBUILD) and [`packaging/fedora/milkyway-shell.spec`](packaging/fedora/milkyway-shell.spec).
- **Signal Mapping:**
  - `RTMIN+7`: Date & Clock display (`clock-daemon.py`)
  - `RTMIN+8`: Album art & wallpaper accent refresh (`media-art.sh`)
  - `RTMIN+9`: Media playback / title changes (`media-daemon.py`)
  - `RTMIN+10`: Weather forecast update (`weather.sh`)
  - `RTMIN+11`: Pending updates check (`updates.sh`)
  - `RTMIN+12`: Hyprland submap & layout events (`hypr-ipc-watcher.py`)

---

## Configuration & Privacy

Runtime personal data and secrets are **never stored inside the repository**. Everything stays local to your XDG directories:

- **`~/.config/waybar-shell/config.json`** *(auto-generated by [`shell-config.py`](eww/scripts/shell-config.py) on first launch; see [`config.example.json`](config.example.json) for a full template):*

  ```json
  {
    "weather": { "lat": null, "lon": null, "city": "", "unit": "celsius", "provider": "auto" },
    "pomodoro": { "focus_min": 25, "short_break_min": 5, "long_break_min": 15, "cycles_before_long": 4 },
    "clock": { "format_24h": false },
    "calendar": {
      "source": "auto",
      "open_cmd": "",
      "ics_urls": [],
      "holiday_countries": ["IN"],
      "holidays_telugu": true
    },
    "transients": { "volume": true, "brightness": true, "charger": true, "low_battery": true, "notification": true }
  }
  ```

- **`~/.cache/waybar-shell/`:** Cached calendar events, private local events & tasks (`tasks.json`, `local-events.json`), clipboard history, and current theme/surface state.
- **Connecting External Calendars:** Open **Date → `Feeds`** (or `Agenda & Sync` in Eww fallback), toggle built-in countries/Telugu holidays, or paste any private `.ics` / `webcal://` URL or local `.ics` file path (or a 2-letter ISO country code like `FR`, `SG`, `AE`).

---

## Common Commands & Troubleshooting

```bash
# Check version, status, diagnostics, snapshots, styles, or test suite via the unified CLI
milkyway --version
milkyway status
milkyway daemon --ping
milkyway health
milkyway telemetry
milkyway snapshot create --label "manual"
milkyway settings            # opens Settings Studio (e.g. `milkyway settings launcher`)
milkyway lock --setup-pam    # read-only PAM capability check & template paths
milkyway lock --audit
milkyway extensions --list
milkyway security
milkyway doctor --lint
milkyway doctor --fix
milkyway test
milkyway theme --list
milkyway theme minimal-flat --palette catppuccin --ui-style minimal
milkyway ai --classify "ls -la"
milkyway privacy status
milkyway updates --json
milkyway logs 40

# Hot-reload Waybar + Eww styles (or: milkyway reload)
~/.config/waybar/scripts/reload.sh

# Restart all shell background services cleanly
systemctl --user restart waybar-shell.target

# Inspect live daemon logs
journalctl --user -u waybar-shell -u eww-daemon -u waybar-media -n 50 --no-pager

# Inspect live Eww widget logs (run briefly with timeout)
timeout 3 eww logs

# Apply bundled default Milkyway wallpaper (works with awww, swww, or hyprpaper)
~/.config/waybar/scripts/set-wallpaper.sh

# Regenerate & preview lockscreen config
~/.config/lock/scripts/apply-config.sh && ~/.config/lock/lock.sh --preview

# Verify symlinks, dependencies, JSON config & systemd service health (add --lint for syntax & JSONC smoke tests)
./scripts/doctor.sh --lint

# Export / import portable config, theme, tasks, notes & ~/.face snapshot
./install.sh --export
./install.sh --import ~/Milkyway-Shell-Backups/milkyway-backup-*.tar.gz

# Drop-in user launcher plugins: place JSON manifests in ~/.config/waybar-shell/plugins/*.json

# Cleanly stop units & unlink symlinks (add --restore to recover backups; preserves user config/cache)
./uninstall.sh
```

---

## Repository Layout

```text
milkyway-shell/
├── LICENSE                       # MIT License
├── .editorconfig                 # Consistent indentation & LF formatting rules
├── .gitattributes                # Enforces LF line endings for scripts, QML, JSON, CSS & Yuck
├── .github/workflows/lint.yml    # CI syntax checks (bash, Python, JSON/JSONC, hardcoded-path guard)
├── config.example.json           # Clean default template for ~/.config/waybar-shell/config.json
├── install.sh                    # One-command installer: backup, symlink, systemd enable & setup
├── install-deps.sh               # Cross-distro dependency, Nerd Font & Wayland eww installer
├── uninstall.sh                  # Reversible uninstaller (--restore supported; preserves user data)
├── assets/
│   ├── desktop/                  # XDG desktop entry for Milkyway Settings (Icon=milkyway-settings)
│   ├── icons/                    # Custom scalable cosmic SVG icon (`milkyway-settings.svg`)
│   └── wallpapers/               # 9 cosmic & night wallpapers bundled for desktop & lockscreen
├── core/                         # Zero-dependency Cargo workspace (`milkywayd`, `milkyway-ipc`, `milkyway-config`, `milkyway-state`, `milkyway-telemetry`)
├── config/schema/                # JSON Schema (`v800.schema.json`, `v900.schema.json`)
├── docs/                         # Architecture ADRs (ADR-001, ADR-002), IPC v2 protocol spec & v7->v8/v8->v9 migration guides
├── extensions/                   # Scoped out-of-process extension SDK & official extensions
├── ui/
│   ├── components/               # Reusable macOS-inspired QML UI primitives (`MWSurface`, `MWCard`, `MWButton`, `MWSwitch`, `MWSlider`, etc.)
│   ├── design-system/            # Unified macOS vibrancy Tokens & Motion singletons (`Auto/Light/Dark`, `Clear/Tinted/Minimal`)
│   └── quickshell/               # Bento Control Center (`control-center/`), 16-segment macOS Hardware OSD (`osd/`) & Floating Dock (`dock/`)
├── tests/performance/            # Automated startup, lookup & daemon RSS benchmark harness
├── scripts/
│   ├── code_engine.py / code_library.json  # 33-algorithm x 4-language compiler-verified DSA Code Engine
│   ├── extensions.py             # Manifest validator & clean-env extension sandbox runner
│   ├── doctor.sh                 # Health check for symlinks, binaries, active theme, JSON & services
│   ├── math_engine.py            # Pure-Python symbolic Calculus, Linear Algebra, Geometry, Complex & 2D plot solver
│   ├── milkyway                  # Unified CLI (`daemon`, `health`, `telemetry`, `lock`, `settings`, `extensions`, `snapshot`, etc.)
│   └── test.sh                   # Automated non-destructive schema, CLI, JSON contract & lint suite
├── hypr/waybar-eww.conf          # Hyprland env propagation, autostart, blur rules & Escape close bind
├── systemd/user/                 # Hyprland-scoped systemd services & waybar-shell.target umbrella
├── waybar/
│   ├── config.jsonc              # Shared Waybar module definitions & click bindings
│   ├── switch-theme.sh           # Palette + UI-Style + Bar Position + Wallpaper switcher
│   ├── themes/                   # Active minimal-flat Bar Layout (config.jsonc + style.css)
│   └── scripts/                  # Color/lock palette generation, accent extraction, IPC & launcher scripts
├── eww/
│   ├── eww.yuck / eww.scss       # Reactive variables, listeners, popup_frame (Glass & Normal Minimal)
│   ├── windows/                  # 20 modular popups (calendar, clock, settings, notifications, wifi, sysperf, etc.)
│   └── scripts/                  # Event-driven daemons & handlers
├── lock/                         # Quickshell WlSessionLock + hyprlock fallback synced with Waybar
│   ├── shell.qml / components/   # Clock, PasswordField, NotifPanel, QuickControlsPanel, WifiPanel, Theme
│   └── scripts/                  # blur-background, render-hyprlock, notifs-ctl, quick-ctl, caffeine
├── launcher/                     # Animated Quickshell glass launcher (shell.qml, Theme.qml, search-engine.py)
├── rofi/                         # Theme-synced Dark Glass Rofi fallback, continuous scrollbar & trigger scripts (`scripts/`)
├── settings/                     # Redesigned GNOME/macOS-style Milkyway Settings & Wallpapers (Quickshell + GTK3 fallback)
├── wlogout/                      # Power menu layout & palette-synced styling
└── swaync/                       # Companion swaync notification daemon configuration & styling
```

---

## Changelog

See [CHANGELOG.md](CHANGELOG.md) for the full release history from v1 to the current release (including Meeting & Screen-Share Privacy, Video-Call Audio fixes, GPU/Battery health telemetry, Notification Center upgrades, and Launcher actions).
