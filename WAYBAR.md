# Waybar in Milkyway Shell (`v7.2.0`)

A complete technical and functional reference describing how Waybar looks, behaves, styles itself, responds to events, and integrates across **Milkyway Shell (`v7.2.0`)**.

---

## 1. Design Philosophy & Visual Nature

Milkyway Shell's Waybar implementation is engineered as a **layered, decoupled Wayland status bar** running under GTK Layer Shell (`"layer": "top"`, `"exclusive": true`, `"gtk-layer-shell": true`):

- **Three Independent Visual Dimensions:**
  1. **Bar Layout (9 Active Presets + 2 Legacy Aliases):** Defines geometric positioning, bar margins, outer vs. floating container grouping, media pill flavor (`island-pill` vs `flat-media`), and module arrangement.
  2. **Color Palette (12 Presets + Adaptive Wallpaper Mode):** Supplies semantic surface, text, border, shadow, glow, warning, danger, and accent tokens via [`colors.css`](waybar/colors.css).
  3. **UI Surface Style (28 Styles):** Applies consistent design-system characteristics (corner radius, button shape, border thickness/style `solid|double|outset`, shadow geometry, font family/weight, transitions, tooltips, and active states) via [`style-tokens.css`](waybar/style-tokens.css).
- **Dynamic Collapse at Rest:** Conditional modules (`custom/submap`, `custom/recording`, `custom/live-activity`, `custom/updates`) collapse to `min-width: 0; padding: 0; margin: 0; border: none; background: transparent;` via `.hidden` / `.empty` classes when idle so unused indicators occupy zero pixels.
- **Smooth Motion & Tactile Feedback:** Uses cubic-bezier hover/active curves (`220ms–280ms cubic-bezier(0.22, 1, 0.36, 1)`) scaled by `appearance.animation_scale`, zero-width pill collapse/expand transitions, and GTK drawers (`group/tray-drawer`, `group/flat-media-controls`) that expand smoothly on hover.
- **Typography:** Combines clean UI sans-serif (`Inter`, `Rubik`, `11.5px`) with Nerd Font glyphs (`JetBrainsMono Nerd Font`, `AtkynsonMono Nerd Font`) and switches cleanly to monospace typography on technical/HUD/terminal UI styles (`cyberpunk`, `tui`, `crt-terminal`, `tactical-hud`, `pixel-art`).

---

## 2. File Layout & Runtime Symlinks

```text
waybar/
├── config.jsonc               # Shared module definitions, clicks, scrolls, intervals & signals
├── active-config.jsonc        # Active layout (symlink or generated config when bottom/scaled/filtered)
├── active-style.css           # Symlink to active theme's style.css
├── colors.css                 # Generated palette variables (@bar_bg, @accent, @surface, etc.)
├── style-tokens.css           # Generated 28-style design-token overrides (@ui_*, tooltips, pills)
├── island-state.css           # Runtime rule hiding #island-pill / #flat-media when idle
├── switch-theme.sh            # Layout/palette/UI-style/bar-position switcher
├── themes/                    # 9 active layouts + 2 legacy aliases (each with config.jsonc + style.css)
└── scripts/                   # Modular Waybar helper scripts
```

`~/.config/waybar` symlinks directly to `waybar/` in the repository. Generated runtime files (`active-config.jsonc`, `active-style.css`, `colors.css`, `style-tokens.css`, `island-state.css`) are ignored by Git (`.gitignore`) so theme switches never dirty repository status.

---

## 3. Bar Layouts (`waybar/themes/`)

| Layout | Height | Margins (T/L/R/B) | Center Fixed | Visual Structure & Key Modules |
| --- | --- | --- | --- | --- |
| **`glassmorphism`** | `42px` | `8 / 44 / 44 / 0` | `false` | Frosted translucent gradient bar (`16px` radius, subtle `1px` border, `inset` top highlight) with separated frosted pills and `group/island-pill`. |
| **`liquid-glass`** | `47px` | `8 / 44 / 44 / 0` | `false` | Full capsule bar (`999px` radius), `1.5px` specular top edge (`@glass_highlight`), `@water_rim` sides, outer glow, and glossy capsule controls. |
| **`floating-islands`** | `47px` | `6 / 44 / 44 / 0` | `false` | Transparent outer bar suspending independent capsule islands (`#workspaces`, `group/island-pill`, `group/islands-sys`, `group/islands-status`). |
| **`neumorphism`** | `46px` | `8 / 44 / 44 / 0` | `false` | Soft monochromatic surface (`18px` radius) with paired light/dark directional shadows (`@neu_light` / `@neu_dark`) instead of glow. |
| **`cyberpunk-neon`** | `40px` | `6 / 40 / 40 / 0` | `false` | High-contrast HUD bar with `3px` sharp corners, `1.5px` neon border (`@bar_border`), outer glow, and monospace typography. |
| **`minimal-flat`** | `32px` | `0 / 0 / 0 / 0` | `true` | Full-width edge strip with flat text/icons, `2px` underline active workspace indicator, `hyprland/window`, `custom/flat-datetime`, and `group/flat-media`. |
| **`minimal-solid`** | `34px` | `0 / 0 / 0 / 0` | `true` | Opaque matte full-width bar (zero background bleed-through) with flat iconography, `hyprland/window`, `custom/flat-datetime`, and `group/flat-media`. |
| **`dock-center`** | `42px` | `8 / 14 / 14 / 0` | `true` | Compact centered floating pill container (`modules-left: []`, `modules-right: []`) keeping workspaces, media, status, and controls centered together. |
| **`split-pills`** | `38px` | `6 / 18 / 18 / 0` | `true` | Three floating capsule clusters (`group/split-left`, `group/split-center`, `group/split-right`) paired alongside `group/island-pill`. |

*Legacy compatibility aliases maintained in `waybar/themes/`: `floating-purple` (→ `floating-islands`) and `flat-blue` (→ `minimal-flat`).*

---

## 4. Color Palettes & 28 UI Styles

### 4.1 Color Palettes (12 Presets + `--wallpaper`)
Managed by [`waybar/scripts/generate-colors.sh`](waybar/scripts/generate-colors.sh):
- **12 Built-In Presets:** `style-default`, `catppuccin`, `rose-pine`, `tokyo-night`, `nord`, `gruvbox`, `obsidian`, `minimal-dark`, `dracula`, `everforest`, `kanagawa`, `synthwave`.
- **Adaptive Wallpaper Mode (`--wallpaper`):** Extracts palette colors directly from the active wallpaper using `matugen` with [`waybar/scripts/extract-accent.py`](waybar/scripts/extract-accent.py) fallback, keeping Waybar, Eww popups, SwayNC, Rofi, Wlogout, Settings, Launcher, and Lockscreen visually unified.

### 4.2 28 System-Wide UI Surface Styles
Compiled from [`styles/registry.json`](styles/registry.json) by [`scripts/style-engine.py`](scripts/style-engine.py) into [`waybar/style-tokens.css`](waybar/style-tokens.css):
- **8 Core:** `glass`, `liquid`, `minimal`, `neumorphic`, `cyberpunk`, `oled`, `material`, `tui`.
- **20 Extended:** `skeuomorphic`, `bauhaus`, `y2k`, `swiss`, `vaporwave`, `brutalist`, `claymorphism`, `synthwave`, `editorial`, `biophilic`, `pixel-art`, `monochrome`, `art-deco`, `retro-desktop`, `holographic`, `japanese-zen`, `tactical-hud`, `constructivist`, `crt-terminal`, `parametric`.

Every theme's `style.css` imports `colors.css`, `island-state.css`, and `style-tokens.css`. Non-default styles automatically apply custom borders (`solid`, `double`, `outset`), corner radii, box shadows (`neon`, `retro_bevel`, `hard`/`brutal`/`pixel`, `neumorphic`, `clay`, `crt`), fonts, active/urgent workspace styles, and hover states across bars and module clusters.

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
- **Look & Tooltip:** Scans `/etc/os-release`, `/etc/lsb-release`, and Omarchy version markers to display your Linux distribution's Nerd Font glyph (`distro-*` CSS class). Hover tooltip shows distro name/version, `Milkyway v7.2.0`, Linux kernel, uptime, and active bar layout + UI style.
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

#### `hyprland/window` *(used in `minimal-flat`, `minimal-solid`, `split-pills`)*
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
  - Collapses completely (zero width) when none apply.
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
| `group/tray-drawer` | Hover `drawer` (`200ms`): `custom/tray-toggle` (`󰅁`) collapses `tray` (`15px` icons, `6px` spacing) cleanly until hovered | **Hover:** Expand system tray icons |
| `custom/quicksettings` | Settings gear glyph (`󰒓`) | **Left:** Quick Settings Bento · **Right:** Eww Settings · **Middle:** Set lock `~/.face` avatar |
| `custom/power` | Power glyph (`⏻`) | **Left:** [`power-menu.sh`](waybar/scripts/power-menu.sh) (`wlogout` / Rofi) · **Right:** Lock Screen · **Middle:** Set lock `~/.face` avatar |

---

## 6. Runtime Signals, IPC Watcher & Systemd Integration

- **Systemd User Unit ([`systemd/user/waybar-shell.service`](systemd/user/waybar-shell.service)):** Runs Waybar under `waybar-shell.target` only when `HYPRLAND_INSTANCE_SIGNATURE` is present, with automatic preflight theme/color generation and failure restarts.
- **Session Bootstrap ([`waybar/scripts/start-shell.sh`](waybar/scripts/start-shell.sh)):** Starts Polkit agent fallback, resolves `swaync.service` duplicate-start errors, ensures active wallpaper is loaded, exports Wayland environment variables to systemd/D-Bus, and launches `waybar-shell.target` (with standalone fallback supervisor loops for non-systemd distros).
- **Hyprland IPC Watcher ([`waybar/scripts/hypr-ipc-watcher.py`](waybar/scripts/hypr-ipc-watcher.py)):**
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
