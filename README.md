# waybar-arch-V

A modular, ultra-low-RAM **Waybar + eww** desktop shell for **Arch Linux + Hyprland**, built around event-driven Python/Bash helpers, 7 decoupled bar layouts, 7 color palettes (+ dynamic wallpaper extraction), frosted glass popups, Live Activities, a synced Calendar + Tasks hub, and clean systemd user services.

Works out of the box on both **laptops** (battery, charging Live Activity, backlight controls, power profiles, Bluetooth, Wi-Fi) and **desktops** (battery/backlight indicators gracefully stay inactive when hardware is absent).

---

## Key Features

- **9 Switchable Bar Layouts × 12 Color Palettes + Dropdown Surface Toggle:** Mix any bar geometry (`glassmorphism`, `liquid-glass`, `floating-islands`, `neumorphism`, `cyberpunk-neon`, `minimal-flat`, `minimal-solid`, `split-pills`, `dock-center`) with any palette (`style-default`, `minimal-dark`, `catppuccin`, `rose-pine`, `tokyo-night`, `dracula`, `everforest`, `kanagawa`, `nord`, `gruvbox`, `obsidian`, `synthwave`) or `--wallpaper` dynamic colors, plus toggle **Dropdown Style** between `Frosted Glass` and matte `Normal Minimal` (`--popup-style glass|minimal`).
- **Separated Date & Clock Controls:** Clicking the **Date** opens **Calendar & Tasks** (`Month` | `Agenda & Sync` | `Tasks`); clicking the **Time** opens **Clock Tools** (`Timer`, `Alarm`, `Stopwatch` with laps, `Pomodoro`, `12h/24h` toggle).
- **Live Activities Pill:** Dynamically surfaces active Screen Recording (`wf-recorder`), running `Timer` / `Pomodoro` / `Stopwatch`, Microphone privacy indicator (`󰍬 Mic`), or AC/Battery charging state—and routes clicks directly to the matching popup (`Battery`, `Clock`, or stop recording).
- **MPRIS Media Player & 1s Scroller:** Background player prioritization (`followed-player` → active `Playing` → `Paused`), live second-by-second track marquee & seek slider (`media_popup`, `dynamic_island`, `standby_overlay`), dynamic album-art accent tinting, 24–30 FPS Cava audio bars, and synced lyrics (`lyrics.py`).
- **Multi-Source Calendar & Synced Tasks:** Built-in month grid with event dots, `https://` / `webcal://` / local `.ics` calendar sync (with `RRULE` recurring events + clear HTTP/sync status errors), `khal` / `gcalcli` fallback, and a shared persistent **Tasks** checklist across Calendar and Quick Settings.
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
| **Present — Low-RAM, Lock Sync & UX Fixes** (`a987433`–current) | Signal-driven low-RAM optimizations; `idle_inhibitor` ("Keep Screen On") bar control; separated Date (`Calendar & Tasks`) and Clock (`Clock Tools`) modules across all bars; fixed `Live Activity` click routing; multi-source `.ics`/`webcal`/local Calendar sync with `RRULE` & error diagnostics; shared interactive **Tasks** tab inside Calendar & Quick Settings; smooth 1s media progress scroller + bar title marquee. |

---

## Installation on Any Arch Linux + Hyprland Laptop or Desktop

### 1. Clone from GitHub
```bash
git clone https://github.com/OVSSVARUN-2007/waybar-arch-V.git ~/Desktop/Projects/waybar-arch
cd ~/Desktop/Projects/waybar-arch
```
*(You can clone into any directory you prefer—adjust paths in Step 3 below accordingly.)*

### 2. Install Dependencies
Run the included dependency installer (uses `pacman` plus `yay` or `paru` for AUR packages `eww` and `wlogout`):
```bash
chmod +x ./install-deps.sh
./install-deps.sh
```
<details>
<summary>View full package list installed by <code>install-deps.sh</code></summary>

- **Official Arch repos (`pacman`):**
  `waybar`, `swaync`, `rofi`, `cava`, `playerctl`, `brightnessctl`, `grim`, `slurp`, `wf-recorder`, `hyprsunset`, `networkmanager`, `bluez`, `bluez-utils`, `power-profiles-daemon`, `matugen`, `python-pillow`, `imagemagick`, `jq`, `socat`, `curl`, `bc`, `pamixer`, `libpulse`, `pipewire-pulse`, `wireplumber`, `inotify-tools`, `wl-clipboard`, `inter-font`, `ttf-jetbrains-mono-nerd`, `khal`
- **AUR (`yay` / `paru`):**
  `eww`, `wlogout`
</details>

### 3. Back Up Existing Configs & Link Shell Files
Back up any existing configs and create the symlinks into `~/.config/`:
```bash
REPO="$HOME/Desktop/Projects/waybar-arch"
TS="$(date +%Y%m%d-%H%M%S)"

for target in "$HOME/.config/waybar" "$HOME/.config/eww" "$HOME/.config/hypr/waybar-eww.conf"; do
  [ -e "$target" ] && [ ! -L "$target" ] && mv "$target" "${target}.bak-${TS}"
done

mkdir -p "$HOME/.config/hypr" "$HOME/.config/systemd/user"
ln -sfn "$REPO/waybar" "$HOME/.config/waybar"
ln -sfn "$REPO/eww" "$HOME/.config/eww"
ln -sfn "$REPO/hypr/waybar-eww.conf" "$HOME/.config/hypr/waybar-eww.conf"

for unit in "$REPO"/systemd/user/*.service "$REPO"/systemd/user/*.target; do
  ln -sfn "$unit" "$HOME/.config/systemd/user/$(basename "$unit")"
done
```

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
├── install-deps.sh               # Arch pacman + AUR (yay/paru) dependency installer
├── hypr/waybar-eww.conf          # Hyprland env propagation, autostart, blur rules & Escape close bind
├── systemd/user/                 # Hyprland-scoped systemd services & waybar-shell.target umbrella
├── waybar/
│   ├── config.jsonc              # Shared Waybar module definitions
│   ├── switch-theme.sh           # Layout + Palette + Wallpaper color switcher
│   ├── themes/                   # 7 Bar Styles (config.jsonc + style.css each)
│   └── scripts/                  # color generation, accent extraction, start-shell, reload, hypr-ipc-watcher, spotlight, power-menu
└── eww/
    ├── eww.yuck / eww.scss       # Reactive variables, listeners, popup_frame & theme styles
    ├── windows/                  # Popups (calendar, clock, media-popup, dynamic-island, quicksettings, sysperf, wifi, bluetooth, etc.)
    └── scripts/                  # Event-driven daemons & handlers (media-daemon, clock-daemon, notif-watcher, calendar, productivity, etc.)
```
