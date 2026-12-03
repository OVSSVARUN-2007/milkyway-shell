# waybar-arch-V

A modular, ultra-low-RAM **Waybar + eww** desktop shell for **Arch Linux + Hyprland**, built around event-driven Python/Bash helpers, 7 decoupled bar layouts, 7 color palettes (+ dynamic wallpaper extraction), frosted glass popups, Live Activities, a synced Calendar + Tasks hub, and clean systemd user services.

Works out of the box on both **laptops** (battery, charging Live Activity, backlight controls, power profiles, Bluetooth, Wi-Fi) and **desktops** (battery/backlight indicators gracefully stay inactive when hardware is absent).

---

## Key Features

- **9 Switchable Bar Layouts × 12 Color Palettes + Dropdown Surface Toggle:** Mix any bar geometry (`glassmorphism`, `liquid-glass`, `floating-islands`, `neumorphism`, `cyberpunk-neon`, `minimal-flat`, `minimal-solid`, `split-pills`, `dock-center`) with any palette (`style-default`, `minimal-dark`, `catppuccin`, `rose-pine`, `tokyo-night`, `dracula`, `everforest`, `kanagawa`, `nord`, `gruvbox`, `obsidian`, `synthwave`) or `--wallpaper` dynamic colors, plus toggle **Dropdown Style** between `Frosted Glass` and matte `Normal Minimal` (`--popup-style glass|minimal`).
- **Separated Date & Clock Controls:** Clicking the **Date** opens **Calendar & Tasks** (`Month` | `Agenda & Sync` | `Tasks`); clicking the **Time** opens **Clock Tools** (`Timer`, `Alarm`, `Stopwatch` with laps, `Pomodoro`, `12h/24h` toggle).
- **Live Activities Pill:** Dynamically surfaces active Screen Recording (`wf-recorder`), running `Timer` / `Pomodoro` / `Stopwatch`, Microphone privacy indicator (`󰍬 Mic`), or AC/Battery charging state—and routes clicks directly to the matching popup (`Battery`, `Clock`, or stop recording).
- **MPRIS Media Player & 1s Scroller:** Background player prioritization (`followed-player` → active `Playing` → `Paused`), live second-by-second track marquee & seek slider (`media_popup`, `dynamic_island`, `standby_overlay`), dynamic album-art accent tinting, 24–30 FPS Cava audio bars, and synced lyrics (`lyrics.py`).
- **Multi-Source Calendar, Holidays & Synced Tasks:** Clickable month grid with gold holiday markers, built-in **Multi-Country (`IN`, `US`, `UK`, `CA`, `AU`, `DE`, `JP`, `SG`, + any ISO code) & Telugu Regional Holidays**, `https://` / `webcal://` / local `.ics` sync with `RRULE` support, `khal`/`gcalcli` fallback, and shared persistent **Tasks** across Calendar and Control Center.
- **Unified Quickshell + Hyprlock Lock Screen:** Palette-synced (`theme = waybar` across all 12 palettes + `--wallpaper`), notification privacy masking (`Private`/`Preview`), interactive quick controls (Volume & Brightness sliders, Bluetooth, DND, Power Profile cycle, Caffeine), Wi-Fi selector, and configurable idle/suspend timers from **Shell Settings → `Lock`**.
- **Actionable Notifications & Network Telemetry:** `Stacks` / `All` notification views with per-item dismiss & click-to-focus app window; Network popup with live `↓/↑` interface throughput, inline Wi-Fi passphrase prompt, and VPN / Tailscale toggle; `rofi` launcher with visible rounded scrollbar.
- **Control Center Bento & Productivity Hub:** Quick toggles for Wi-Fi, Bluetooth, DND, Night Light (`hyprsunset`), Awake/Caffeine (`systemd-inhibit` + bar `idle_inhibitor`), Focus Profiles (`Work`, `Deep`, `Gaming`), Color Picker (`hyprpicker`), Screenshot/Recording (`Capture`), Window Overview, Clipboard History (`wl-paste` + `rofi`), and 1 Hz System Performance sparklines (`sysperf.sh`).
- **Ultra-Low-RAM Architecture:** Event-driven `RTMIN` signal modules (`interval: once`), `PYTHONDONTWRITEBYTECODE=1` / `PYTHONOPTIMIZE=1`, and lazy Cava/SVG sparklines that only stream while playing or viewing telemetry.
- **Hyprland-Scoped Services:** Every systemd user unit uses `ConditionEnvironment=HYPRLAND_INSTANCE_SIGNATURE`, so other compositors/desktop sessions on the same machine remain completely untouched.

---

## Version History (v1 → Present)

| Version | Highlights |
| --- | --- |
| **v1 — Dual-Theme Foundation** (`5f0ed9a`) | Initial **Waybar + eww** shell with two themes (`floating-purple` & `flat-blue`), Dynamic Island media pill, core hardware popups, and wallpaper color hooks. |
| **v2 — Black Glassmorphism & Monitor Polish** (`4838deb`–`0f8bd7f`) | Unified bar media pill, monitor-aware popup positioning (`hyprctl` cursor/monitor math), `:focusable` popups, Obsidian glass styling, live Bluetooth scanning, and frosted blur layer rules. |
| **v3 — Live Telemetry & Clock Tools** (`462ad23`) | 1 Hz CPU/RAM SVG sparkline charts (`sysperf`), full `Clock` daemon (`Timer`, `Alarm`, `Stopwatch` + laps, `Pomodoro`), Caffeine (`systemd-inhibit`), color picker, and clickable Styles popup. |
| **v4 — Water Glass, Calendar & Tasks** (`7f06c58`) | Liquid Water Glass surfaces, Google Calendar `.ics` / `khal` / `gcalcli` 7-day integration, Focus Mode, Quick Tasks checklist, and `wl-paste` Clipboard History. |
| **v4.1 — Decoupled Layouts & App Mixer** (`b48ea03`) | Split **7 Bar Layouts** from **7 Color Palettes**, Liquid Glass Dynamic Island (`24–30 FPS` Cava), PipeWire per-app audio mixer, `Capture`, `Overview`, and `Settings` popups. |
| **v5 — Live Activities, Bento & StandBy** (`e2897c1`–`cf331fc`) | iOS-style Live Activity center pill, Control Center Bento (`Quick Settings`), grouped Notification Center (`notif-watcher.py`), Focus Profiles (`Work`/`Deep`/`Gaming`), `StandBy` desk dashboard, and `rofi` Spotlight launcher. |
| **Present — Unified v5 Desktop + Lock + Holidays** (`current`) | Separated Date & Clock modules; fixed Live Activity click routing; **9 Bar Layouts × 12 Palettes + `Frosted Glass`/`Normal Minimal` dropdowns**; built-in Multi-Country & Telugu Holidays; `Stacks`/`All` focusable Notifications; Network live throughput + VPN/Tailscale toggle; expanded **Settings** (`General` \| `Lock` \| `Keybinds`); bundled Quickshell/Hyprlock **Lock Screen** synced to Waybar palettes + notification privacy + power/caffeine quick controls; `rofi` scrollbar; one-command `./install.sh`. |

---

## Installation on Any Arch Linux + Hyprland Laptop or Desktop

### 1. Clone from GitHub
```bash
git clone https://github.com/OVSSVARUN-2007/waybar-arch-V.git ~/Desktop/Projects/waybar-arch
cd ~/Desktop/Projects/waybar-arch
```
*(You can clone into any directory you prefer—adjust paths in Step 3 below accordingly.)*

### 2. Install Packages & Link Shell Files (One Command)
```bash
chmod +x ./install.sh ./install-deps.sh
./install.sh --with-deps
```
*(Already have packages installed? Run `./install.sh` directly to back up existing configs, link `waybar`, `eww`, `lock`, `rofi`, `hypr/waybar-eww.conf`, `systemd/user` units, initialize `~/.config/waybar-shell/config.json`, and enable `waybar-shell.target`.)*

<details>
<summary>View package list installed by <code>install-deps.sh</code> and manual symlink steps</summary>

- **Official Arch repos (`pacman`):**
  `waybar`, `hyprlock`, `hypridle`, `swaync`, `rofi`, `cava`, `playerctl`, `brightnessctl`, `grim`, `slurp`, `wf-recorder`, `hyprsunset`, `networkmanager`, `bluez`, `bluez-utils`, `power-profiles-daemon`, `matugen`, `python-pillow`, `imagemagick`, `jq`, `socat`, `curl`, `bc`, `pamixer`, `libpulse`, `pipewire-pulse`, `wireplumber`, `inotify-tools`, `wl-clipboard`, `inter-font`, `ttf-jetbrains-mono-nerd`, `khal`
- **AUR (`yay` / `paru`):**
  `eww`, `wlogout`, `quickshell`
</details>

### 4. Wire into Hyprland
Add `waybar-eww.conf` to your Hyprland config (and make sure you do **not** have a duplicate `exec-once = waybar` or `mako` competing with `swaync`):

- **Standard `hyprland.conf` (`~/.config/hypr/hyprland.conf`):**
  ```ini
  source = ~/.config/hypr/waybar-eww.conf
  ```
- **Lua-configured Hyprland (`~/.config/hypr/hyprland.lua`):**
  Inside `hl.on("hyprland.start", function () ... end)`, start `swaync` and `~/.config/waybar/scripts/start-shell.sh`, and keep the `hl.layer_rule` entries matching `^(waybar|eww-popup|eww-island)$`.

### 5. Pick Default Bar Style, Enable Services & Launch
```bash
# Set default bar style & color palette (change anytime via GUI or CLI)
"$HOME/.config/waybar/switch-theme.sh" floating-islands --palette style-default --fixed

# Enable systemd user units and start immediately
systemctl --user daemon-reload
systemctl --user enable --now waybar-shell.target
"$HOME/.config/waybar/scripts/start-shell.sh"
```
> **Note for desktops:** On systems without a battery (`BAT*`) or laptop panel backlight, the battery/charging Live Activity stays hidden automatically, and brightness controls no-op harmlessly. On **laptops**, make sure `power-profiles-daemon` (`sudo systemctl enable --now power-profiles-daemon`), `NetworkManager`, and `bluetooth` are enabled if you want power-profile cycling, Wi-Fi, and Bluetooth toggles.

---

## Usage & Shortcuts

### Switching Styles & Color Palettes
Open **Control Center (`󰒓`) → `Styles`**, or use CLI:
```bash
# Built-in Bar Layouts: glassmorphism, liquid-glass, floating-islands, neumorphism, cyberpunk-neon, minimal-flat, minimal-solid, split-pills, dock-center
~/.config/waybar/switch-theme.sh minimal-solid --fixed

# Built-in Palettes: style-default, minimal-dark, catppuccin, rose-pine, tokyo-night, dracula, everforest, kanagawa, nord, gruvbox, obsidian, synthwave
~/.config/waybar/switch-theme.sh split-pills --palette dracula --fixed

# Dropdown Surface Style: Frosted Glass vs Normal Minimal (zero bleed-through)
~/.config/waybar/switch-theme.sh --popup-style minimal

# Wallpaper-derived palette (auto-detects wallpaper or takes an explicit path)
~/.config/waybar/switch-theme.sh liquid-glass --wallpaper
~/.config/waybar/switch-theme.sh glassmorphism --wallpaper /path/to/wallpaper.jpg
```

### Connecting External Calendars & Using Tasks
1. Click the **Date** pill on the bar → open the **`Agenda & Sync`** tab.
2. Paste an `.ics` URL (Google Calendar **Secret address in iCal format**, Nextcloud, iCloud `webcal://`, Outlook, or a local `/path/to/file.ics`) and click **Add** (or press `Enter`).
3. Switch to the **`Tasks`** tab (synced automatically with **Control Center → `Focus` → `Quick Tasks`**) to add, complete (`󰄲`), delete (`󰅖`), or clear finished tasks.

### Hot Reload & Troubleshooting
```bash
# Hot-reload Waybar + eww styling
~/.config/waybar/scripts/reload.sh

# Restart all shell daemons via systemd
systemctl --user restart waybar-shell.target

# Inspect daemon logs if anything fails
journalctl --user -u waybar-shell -u eww-daemon -u waybar-media -n 50 --no-pager
```

---

## Shell Config (`~/.config/waybar-shell/config.json`)

Created automatically on first run:
```json
{
  "weather": { "lat": null, "lon": null, "city": "", "unit": "celsius" },
  "pomodoro": { "focus_min": 25, "short_break_min": 5, "long_break_min": 15, "cycles_before_long": 4 },
  "clock": { "format_24h": false },
  "calendar": { "source": "auto", "open_cmd": "", "ics_urls": [] },
  "transients": { "volume": true, "brightness": true, "charger": true, "low_battery": true, "notification": true }
}
```

---

## Repository Layout

```text
waybar-arch/
├── install.sh                    # One-command config backup, symlink, systemd enable & setup
├── install-deps.sh               # Arch pacman + AUR (yay/paru) dependency installer
├── hypr/waybar-eww.conf          # Hyprland env propagation, autostart, blur rules & Escape close bind
├── systemd/user/                 # Hyprland-scoped systemd services & waybar-shell.target umbrella
├── waybar/
│   ├── config.jsonc              # Shared Waybar module definitions
│   ├── switch-theme.sh           # Layout + Palette + Dropdown Surface + Wallpaper color switcher
│   ├── themes/                   # 9 Bar Styles (config.jsonc + style.css each)
│   └── scripts/                  # Color/lock palette generation, accent extraction, start-shell, reload, ipc
├── eww/
│   ├── eww.yuck / eww.scss       # Reactive variables, listeners, popup_frame (Glass & Normal Minimal)
│   ├── windows/                  # Popups (calendar, clock, settings, notifications, wifi, quicksettings, etc.)
│   └── scripts/                  # Event-driven daemons & handlers (media-daemon, clock-daemon, calendar, etc.)
├── lock/                         # Quickshell WlSessionLock + hyprlock fallback synced to Waybar palettes
└── rofi/                         # Dark Minimal Glass launcher theme with scrollbar & Ctrl+A front jump
```
