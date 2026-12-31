# Waybar in Milkyway Shell (`v8.0.5` — Milkyway Meridian)

A complete technical and functional reference describing how Waybar looks, behaves, styles itself, responds to events, and integrates across **Milkyway Shell (`v8.0.5`)**.

---

## 1. Design Philosophy & Visual Nature

Milkyway Shell's Waybar implementation is engineered as a **layered, flush edge-anchored Wayland status rail** running under GTK Layer Shell (`"layer": "top"`, `"exclusive": true`, `"gtk-layer-shell": true`):

- **Streamlined Single-Style Architecture ("Milkyway Meridian"):**
  1. **Bar Layout (`meridian`, alias `minimal-flat`):** Active full-width flush console rail ([`waybar/themes/meridian/`](waybar/themes/meridian/)) featuring a `36px` edge-anchored strip, `[ M ]` accent notch launcher key, precision `2px` underline segmented workspace strip, unboxed active window readout, split typographic `Clock │ Date`, docked `group/flat-media` cassette deck, joined hairline `group/hw-meter`, `group/hw-rail` (`group/tray-drawer`), and `group/console-keys`.
  2. **Color Palette (12 Presets + Adaptive Wallpaper Mode):** Defaulting to **Meridian Carbon** (`minimal-dark`: Carbon Ink `#111317` / Mineral Teal `#2dd4bf` / Copper `#e5a95c`), with all 12 color palettes and Porcelain Light / Carbon Dark support via [`colors.css`](waybar/colors.css).
  3. **UI Surface Style (`minimal` — *Milkyway Meridian*):** Applies crisp matte/frosted surfaces, subtle `1px` borders, `10px` card radius, `4px` control radius, and zero web-CSS dependencies via [`style-tokens.css`](waybar/style-tokens.css) compiled from [`styles/registry.json`](styles/registry.json).
- **Dynamic Collapse at Rest:** Conditional modules (`custom/submap`, `custom/recording`, `custom/live-activity`, `custom/updates`) collapse to `min-width: 0; padding: 0; margin: 0; border: none; background: transparent;` via `.hidden` / `.empty` classes when idle so unused indicators occupy zero pixels.
- **Smooth Motion & Tactile Feedback:** Uses cubic-bezier hover/active curves (`110ms–220ms cubic-bezier(0.22, 1, 0.36, 1)`) scaled by `appearance.animation_scale`, hover drawers (`group/tray-drawer`, `group/flat-media-controls`), and instant signal updates (`RTMIN+7/12/13/14`).
- **Typography:** Combines clean UI sans-serif (`Inter`, `12px`) with Nerd Font glyphs and tabular monospace (`JetBrainsMono Nerd Font`) across meters, clocks, and telemetry readouts.

---

## 2. File Layout & Runtime Symlinks

```text
waybar/
├── config.jsonc               # Shared module definitions, clicks, scrolls, intervals & signals
├── active-config.jsonc        # Active layout (symlink or generated config when bottom/scaled/filtered)
├── active-style.css           # Symlink to active theme's style.css
├── colors.css                 # Generated palette variables (@bar_bg, @accent, @surface, etc.)
├── style-tokens.css           # Generated design-token overrides (@ui_*, tooltips, pills)
├── island-state.css           # Runtime rule hiding #island-pill / #flat-media when idle
├── switch-theme.sh            # Layout/palette/UI-style/bar-position switcher
├── themes/                    # Active meridian layout directory (config.jsonc + style.css)
└── scripts/                   # Modular Waybar helper scripts
```

`~/.config/waybar` symlinks directly to `waybar/` in the repository. Generated runtime files (`active-config.jsonc`, `active-style.css`, `colors.css`, `style-tokens.css`, `island-state.css`) are ignored by Git (`.gitignore`) so theme switches never dirty repository status.

---

## 3. Active Bar Layout (`waybar/themes/meridian/`)

| Layout | Height | Margins (T/L/R/B) | Center Fixed | Visual Structure & Key Modules |
| --- | --- | --- | --- | --- |
| **`meridian`** *(alias `minimal-flat`)* | `36px` | `0 / 0 / 0 / 0` | `true` | **Milkyway Meridian Console Rail:** flush edge-anchored full-width rail (`36px` dark/light bar with bottom hairline border) — optically centered `[ 󰣇 ]` Distro Crest key, precision segmented Workspaces strip, unboxed Active App label, split Clock │ Date + Live Activity + docked Media cassette deck, and right-aligned `custom/weather`, joined `group/hw-meter`, `group/hw-rail` (with click-to-toggle `group/tray-drawer`), & `group/console-keys`. |

*Legacy `minimal-flat` and earlier bar layouts automatically resolve to `waybar/themes/meridian/`.*

---

## 4. Color Palettes & Normal Minimal UI Style

### 4.1 Color Palettes (12 Presets + `--wallpaper`)
Managed by [`waybar/scripts/generate-colors.sh`](waybar/scripts/generate-colors.sh):
- **12 Built-In Presets:** `style-default`, `catppuccin`, `rose-pine`, `tokyo-night`, `nord`, `gruvbox`, `obsidian`, `minimal-dark`, `dracula`, `everforest`, `kanagawa`, `synthwave`.
- **Adaptive Wallpaper Mode (`--wallpaper`):** Extracts palette colors directly from the active wallpaper using `matugen` with [`waybar/scripts/extract-accent.py`](waybar/scripts/extract-accent.py) fallback, keeping Waybar, Eww popups, SwayNC, Rofi, Wlogout, Settings, Launcher, and Lockscreen visually unified.

### 4.2 Active UI Surface Style (`minimal`)
Compiled from [`styles/registry.json`](styles/registry.json) by [`scripts/style-engine.py`](scripts/style-engine.py) into [`waybar/style-tokens.css`](waybar/style-tokens.css):
- **Active Style:** `minimal` (*Normal Minimal* — solid matte card surfaces, `12px` card radius, `1px` border, zero visual clutter).
- Waybar imports `colors.css`, `island-state.css`, and `style-tokens.css` so custom edge borders, corner radii, active/urgent workspace highlights, and hover transitions stay synchronized with Eww, SwayNC, Rofi, Settings, Launcher, and Lockscreen.

### 4.3 Top/Bottom Parity, Height Scaling & Module Filtering
Implemented inside [`waybar/switch-theme.sh`](waybar/switch-theme.sh):
- **Bottom Bar Support (`appearance.bar_position = "bottom"`):** Rewrites `"position": "bottom"` in `active-config.jsonc`, swaps `"margin-top"` ↔ `"margin-bottom"`, flips `border-bottom` → `border-top` in `style-tokens.css`, and updates [`eww/scripts/popup-toggle.sh`](eww/scripts/popup-toggle.sh) & [`eww/scripts/transient.sh`](eww/scripts/transient.sh) to anchor Eww popups to `bottom left` / `bottom center`.
- **Relative Height Scaling (`appearance.bar_height`):** Adjusts each layout relative to `32px` (`base_h + (bar_height - 32)`, clamped `24..68`) so taller capsule themes retain proportions cleanly.
- **Selective Module Visibility (`appearance.bar_hidden_modules`):** Strips hidden module IDs (and hides `group/tray-drawer` automatically when `tray` is hidden) out of top-level bars and `group/*` clusters without modifying tracked theme templates.
- **Single-Monitor Mode (`appearance.bar_primary_only`):** Binds Waybar `"output"` to the focused/primary monitor name when enabled.

---

## 5. Modules Reference & Complete Interactions

### 5.1 Left Zone (System Logo, Workspaces, Submap, Window)

#### `custom/launcher` (Distro Logo)
- **Source:** [`waybar/scripts/distro-logo.sh`](waybar/scripts/distro-logo.sh) `--bar` (`interval: 3600`).
- **Look & Tooltip:** Scans `/etc/os-release`, `/etc/lsb-release`, and Omarchy version markers to display your Linux distribution's Nerd Font glyph (`distro-*` CSS class). Hover tooltip shows distro name/version, `Milkyway v8.0.5`, Linux kernel, uptime, and active bar layout + UI style.
- **Actions:**
  - **Left Click:** Opens Quickshell / Rofi Launcher ([`waybar/scripts/launcher.sh`](waybar/scripts/launcher.sh)).
  - **Right Click:** Opens Eww Open Windows Overview (`overview_popup`).
  - **Middle Click:** Opens Spotlight Quick Actions ([`waybar/scripts/spotlight.sh`](waybar/scripts/spotlight.sh) `--actions`).

#### `hyprland/workspaces`
- **Look:** Displays numeric workspaces `1..5` (`persistent-workspaces: { "*": 5 }`), sorted by number, scoped per monitor (`all-outputs: false`).
- **States:** Distinct styling for `.active`/`.focused`, occupied (`:not(.empty):not(.active)`), `.empty`, and `.urgent`.
- **Actions:**
  - **Left Click:** Switches to clicked workspace (`activate`).
  - **Scroll Up / Down:** Cycles workspaces `e-1` / `e+1` via [`waybar/scripts/workspace-scroll.sh`](waybar/scripts/workspace-scroll.sh) (supports both `hyprland.lua` and `hyprland.conf`).

#### `custom/submap`
- **Source:** [`eww/scripts/submap.sh`](eww/scripts/submap.sh) (`interval: 8`, `signal: 12`).
- **Look:** Shows `󰌌 <SUBMAP>` when a Hyprland submap is active, or `󰪛 CAPS` in warning color when Caps Lock LED is active; emits `.hidden` (zero-width) otherwise.

#### `hyprland/window` *(used in `meridian`, alias `minimal-flat`)*
- **Look:** Shows active application icon (`16px`) + window title (`max-length: 42`, `separate-outputs: true`), stripping redundant browser/IDE suffixes (Firefox, Chromium, Google Chrome, VS Code, Antigravity) and falling back to `"Desktop"`.
- **Actions:**
  - **Left Click:** Opens Windows Overview ([`waybar/scripts/window-act.sh`](waybar/scripts/window-act.sh) `--overview`).
  - **Middle Click:** Toggles floating state on active window (`--float`).

---

### 5.2 Center Zone (Date, Clock & Live Activity)

#### `custom/date` & `custom/clock` (and `custom/flat-datetime`)
- **Sources:** [`eww/scripts/clock-bar.sh`](eww/scripts/clock-bar.sh) `--date` (`interval: 60`, `signal: 7`), `--clock` (`interval: 15`, `signal: 7`), and `--flat` (`interval: 15`, `signal: 7`).
- **Look:** Date (`󰃭  Day, DD Mon YYYY`), Clock (`󰥔  HH:MM` or `hh:mm AM/PM` per `clock.format_24h`), and inline Pomodoro remaining badge (`󰔟 MM:SS`) when active.
- **Actions:**
  - `custom/date` & `custom/flat-datetime`: **Left Click** opens Calendar & Tasks (`calendar_popup`), **Right Click** opens Clock Tools (`clock_popup`).
  - `custom/clock`: **Left Click** opens Clock Tools, **Right Click** opens Calendar & Tasks.

#### `custom/live-activity`
- **Source:** [`eww/scripts/live-activity.sh`](eww/scripts/live-activity.sh) (`interval: 8`, `signal: 14`).
- **Look (Strict Priority Order):**
  1. Active Screen Recording (`󰑊  REC`, red `.recording`)
  2. Active Privacy / Screen Share / Camera / Microphone Capture / Shielded window (`.privacy-*`)
  3. Running Timer (`󰔛`), Pomodoro (`󱎫`), or Stopwatch (`󰄉`)
  4. Fast Charging status (`󰂄  Charging X%` when AC is online and `< 99%`)
  - Collapses completely (zero width, zero Python spawns at idle in `v8.0.0`) when none apply.
- **Actions:**
  - **Left Click:** Context-aware action (`--click`).
  - **Right Click:** Toggle microphone mute (`audio.sh --mic-mute`).
  - **Middle Click:** Toggle active-window privacy redaction (`privacy.sh --redact-active`).

---

### 5.3 Media Zone (`group/island-pill` & `group/flat-media`)

Two synchronized MPRIS media pill implementations kept mutually hidden when stopped via [`island-state.css`](waybar/island-state.css):

- **`group/island-pill`** *(floating/glass/capsule themes)*:
  - `image#island-art` (`24px`, `signal: 8`) + `custom/island-title` (marquee/stream) + inline `custom/island-prev`, `custom/island-play`, `custom/island-next` (`interval: once`, `signal: 9`) + `custom/island-bars` (live Cava audio spectrum).
  - **Left Click (art/title/bars):** Toggle expanded Eww `dynamic_island` · **Left Click (transport):** Prev/Play-Pause/Next · **Middle Click:** Play/Pause · **Right Click:** Player Switcher · **Scroll:** Per-app player volume ±.
- **`group/flat-media`** *(edge-to-edge themes)*:
  - `image#flat-art` (`22px`, `signal: 8`) + `custom/flat-media-title` + GTK hover `drawer` (`group/flat-media-controls`, `220ms`) containing `custom/flat-media-bars` and hover-revealed `Prev / Play / Next`.
  - **Left Click:** Opens `media_popup` · **Middle Click:** Play/Pause · **Right Click:** Player Switcher · **Scroll:** Per-app player volume ±.

---

### 5.4 Right Zone (Notifications, Telemetry, Status, Tray & Power)

| Module | Data & Look | Interactions |
| --- | --- | --- |
| `custom/notifications` | `notifications.sh --bar`: unread badge count + Pango tooltip listing recent alerts, timestamps, and control hints; styles `.unread`, `.unread.critical`, `.dnd` | **Left:** Notification Center · **Right:** Toggle DND · **Middle:** Clear All |
| `cpu` / `cpu#icon` & `memory` | CPU usage (`3s`/`5s`) and RAM % (`5s`) with GiB used/total/avail tooltip | **Left:** SysPerf live sparklines (`sysperf_popup`) |
| `pulseaudio` | Output device icon (speaker/headphone/headset/Bluetooth) + muted output (`󰝟`) / muted mic (`󰍭`) badge + `{desc}: {volume}%` tooltip | **Left:** Volume & App Mixer · **Right:** Mute Mic · **Middle:** Mute Output · **Scroll:** Volume ±5% |
| `backlight` | Screen brightness icon (`󰃞/󰃟/󰃠`) + percentage tooltip | **Left:** Brightness popup · **Scroll:** Brightness ±5% |
| `bluetooth` | Adapter status (`󰂯`/`󰂱`/`󰂲`) + connected device names & battery % tooltip (hidden if no BT controller) | **Left:** Bluetooth popup |
| `network` | Wi-Fi strength / Ethernet / Disconnected (`2s`) + SSID/IP and live `↓/↑` bandwidth tooltip | **Left:** Wi-Fi popup · **Right:** Rescan Wi-Fi (`--rescan-notify`) · **Middle:** Toggle Wi-Fi |
| `battery` | Battery icon + `%` (`15s`), state colors (`warning <= 25%`, `critical <= 12%`, charging green), ETA + wattage tooltip | **Left:** Battery telemetry popup · **Middle:** Cycle power profile (`battery.sh --cycle-profile`) |
| `custom/weather` | `weather.sh --bar` (`180s`, `signal: 10`): temp & weather glyph backed by METAR/MET Norway/Open-Meteo/wttr | **Left:** Detailed Weather popup |
| `custom/updates` | `updates.sh --bar` (`10800s`, `signal: 11`): pending distro + shell update count | **Left:** Run updater · **Right:** Refresh check |
| `custom/recording` | `quicksettings.sh --recording-bar` (`15s`, `signal: 13`): visible red `󰑊 REC` badge only while recording | **Left:** Stop recording |
| `idle_inhibitor` | Keep-awake icon (`󰅶`), `.activated` warning amber tint when inhibiting sleep/DPMS | **Left:** Waybar idle inhibit · **Right:** Persistent Caffeine (`systemd-inhibit`) toggle |
| `group/tray-drawer` | Click-to-reveal `drawer`: `custom/tray-toggle` (`󰅁`) collapses hardware icons & `tray` (`15px` icons, `6px` spacing) cleanly until toggled | **Left Click `<`:** Expand / collapse hardware tray icons |
| `custom/quicksettings` | Settings gear glyph (`󰒓`) | **Left:** Quick Settings Bento · **Right:** Eww Settings · **Middle:** Set lock `~/.face` avatar |
| `custom/power` | Power glyph (`⏻`) | **Left:** [`power-menu.sh`](waybar/scripts/power-menu.sh) (`wlogout` / Rofi) · **Right:** Lock Screen · **Middle:** Set lock `~/.face` avatar |

---

## 6. Runtime Signals, IPC Watcher & Systemd Integration

- **Systemd User Unit ([`systemd/user/waybar-shell.service`](systemd/user/waybar-shell.service)):** Runs Waybar under `waybar-shell.target` only when `HYPRLAND_INSTANCE_SIGNATURE` is present, with automatic preflight theme/color generation and failure restarts.
- **Session Bootstrap ([`waybar/scripts/start-shell.sh`](waybar/scripts/start-shell.sh)):** Starts Polkit agent fallback, resolves `swaync.service` duplicate-start errors, ensures active wallpaper is loaded, exports Wayland environment variables to systemd/D-Bus, and launches `waybar-shell.target` (with standalone fallback supervisor loops for non-systemd distros).
- **Runtime Bridge (`v8.0.5` Quickshell Control Center, Calendar & Hardware OSD):** Clicking **Notifications**, **Quick Settings**, **Media**, **Calendar/Date**, or **Audio/Network/Bluetooth** toggles (`quicksettings_popup`, `notifications_popup`, `media_popup`, `calendar_popup`) routes cleanly through [`eww/scripts/popup-toggle.sh`](eww/scripts/popup-toggle.sh) to the Quickshell Control Center ([`ui/quickshell/control-center/`](ui/quickshell/control-center/)) and Two-Pane Meridian Calendar ([`ui/quickshell/calendar/`](ui/quickshell/calendar/) via Quickshell `IpcHandler` when `ui.popup_backend == "quickshell"`), while volume/brightness/notification transients route through [`eww/scripts/transient.sh`](eww/scripts/transient.sh) to `ui/quickshell/osd/`, retaining full Eww fallback when switched to `"eww"`.
- **IPC Event Bus (`milkywayd`):** Rust [`milkywayd`](core/crates/milkyway-daemon/src/main.rs) connects directly to Hyprland `.socket2.sock` alongside [`hypr-ipc-watcher.py`](waybar/scripts/hypr-ipc-watcher.py) for `RTMIN` signal propagation and `protocol: 2` pub/sub updates.
  - Listens to `.socket2.sock` for fullscreen transitions (hiding Waybar via `SIGUSR1` while tracking Waybar PID across restarts so toggle state never inverts), submaps (`RTMIN+12`), workspace changes (auto-closing unpinned popups), monitor connect/disconnect hotplug events (refreshing dock & moving `dynamic_island`), wallpaper changes (`wallpaper-hook.sh`), and automatic fullscreen/media idle inhibition (`systemd-inhibit --what=idle`).
- **Real-Time Signal Map:**
  - `SIGUSR1`: Fullscreen bar visibility toggle
  - `SIGUSR2`: Hot CSS reload (`reload.sh`)
  - `RTMIN+7`: Date, clock & Pomodoro update (`clock-daemon.py`)
  - `RTMIN+8`: Album art & wallpaper accent refresh (`media-art.sh`, `wallpaper-hook.sh`)
  - `RTMIN+9`: Media playback/title/transport refresh (`media-daemon.py`)
  - `RTMIN+10`: Weather refresh (`weather.sh`)
  - `RTMIN+11`: Pending system/shell updates (`updates.sh`)
  - `RTMIN+12`: Hyprland submap changes (`hypr-ipc-watcher.py`)
  - `RTMIN+13`: Screen recording state (`quicksettings.sh`)
  - `RTMIN+14`: Live Activity pill refresh (`quicksettings.sh`)
