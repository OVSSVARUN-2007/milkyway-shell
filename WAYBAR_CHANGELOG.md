# Waybar Changelog — Milkyway Shell

Complete chronological history of **Waybar** changes, layouts, modules, bugfixes, performance optimizations, and style-engine upgrades from the initial `v1` release through **`v8.0.5`**.

---

## v8.0.5 — Quickshell Calendar & Bluetooth Bridges, Meridian Arch Crest Centering & Jan 2027 Security Patch

*Highlights:*

- **Quickshell Meridian Calendar & Bluetooth Bridges ([`popup-toggle.sh`](eww/scripts/popup-toggle.sh), [`ui/quickshell/calendar/`](ui/quickshell/calendar/), [`ui/quickshell/bluetooth/`](ui/quickshell/bluetooth/)):** Clicking `custom/date` (or right-clicking `custom/clock`) opens the two-pane Quickshell Meridian Calendar (`IpcHandler` + `--set-ym` Month/Year dropdowns), and clicking `bluetooth` opens the rebuilt Quickshell Meridian Bluetooth Popover (with Middle-Click power toggle, Right-Click quick scan, `#bluetooth.connected` teal underline, and `eww/windows/bluetooth.yuck` fallback).
- **Optically Centered Launcher Crest ([`waybar/themes/meridian/style.css`](waybar/themes/meridian/style.css) & [`waybar/config.jsonc`](waybar/config.jsonc)):** Tuned padding/alignment inside `#custom-launcher` so the Arch Linux glyph sits dead-center inside the `[ 󰣇 ]` console key.
- **Power Keybind (`Super + F4`), Palette Polish & Jan 2027 Security Hardening:** Added `Super + F4` (`wlogout`) global shortcut parity, upgraded palette swatch tokens across [`generate-colors.sh`](waybar/scripts/generate-colors.sh), and moved shared Waybar reload lockfiles from `/tmp/` into `0700` private runtime storage (`XDG_RUNTIME_DIR`).

---

## v8.0.1 — "Milkyway Meridian" Complete Blank-Page Console Rail Rebuild

*Highlights:*

- **New Flush Meridian Console Rail ([`waybar/themes/meridian/`](waybar/themes/meridian/), replacing `minimal-flat`):** Rebuilt Waybar from a blank page as a `36px` flush edge-anchored architectural rail (`margin: 0`, bottom `1px` hairline rule in top mode / top `1px` hairline rule in bottom mode) using four distinct functional component geometries instead of lookalike pills.
- **Distinct Left / Center / Right Architecture:**
  - **Left Zone:** Square-chamfered `[M]` accent notch key (`custom/launcher`), `4px`-radius segmented workspace strip with `2px` bottom active accent underline and occupied indicator dots, inline mode flag (`custom/submap`, `custom/recording`), and unboxed typographic `hyprland/window`.
  - **Center Zone:** Typographic `custom/clock │ custom/date` readout with live activity pip + docked `group/flat-media` cassette deck (styled dynamically by [`media-daemon.py`](eww/scripts/media-daemon.py) at `5px` radius).
  - **Right Zone:** Hairline-joined telemetry meter (`group/hw-meter`: `custom/weather`, `custom/updates`, `cpu#icon`, `memory`, `battery`), inline hardware icon rail with `group/tray-drawer` (`group/hw-rail`), and chamfered console action cluster (`group/console-keys`: notifications badge, settings, power).
- **Porcelain Light & Carbon Dark + All 12 Palettes:** Rewrote [`generate-colors.sh`](waybar/scripts/generate-colors.sh) and [`style-engine.py`](scripts/style-engine.py) so Porcelain Light (`color_scheme = light`), Carbon Dark (`color_scheme = dark`, `minimal-dark`), and all 12 palettes propagate seamlessly to Waybar, Eww, SwayNC, and Quickshell (while skipping protected `rofi/`).
- **Clean Helper & Config Alignment:** Updated [`switch-theme.sh`](waybar/switch-theme.sh) (mapping `minimal-flat` aliases transparently), [`sysperf.sh`](eww/scripts/sysperf.sh), [`quicksettings.sh`](eww/scripts/quicksettings.sh), [`settings-backend.py`](settings/settings-backend.py), [`milkyway`](scripts/milkyway), and [`install.sh`](install.sh) to default to `meridian` + `minimal-dark`.

---

## v9.0.0 — Design System v9 Refinement, Flat Restraint & Hardware OSD Bridge

*Highlights:*

- **Milkyway Celestial Islands Floating Redesign (`minimal-flat` Scratch Rebuild):** Completely rebuilt [`waybar/themes/minimal-flat/config.jsonc`](waybar/themes/minimal-flat/config.jsonc) and [`style.css`](waybar/themes/minimal-flat/style.css) from scratch as a `36px` floating island bar (`margin: 6px 12px 0 12px`, `spacing: 8`) fusing Omarchy/HyDE kinetic workspaces (`linear-gradient(135deg, #38BDF8, #818CF8)` active morphing pill), sculpted translucent Distro Crest, collapsible Active Window focus pill, unified `group/island-center` (`Clock · Date · Live Activity`) + `group/flat-media`, and purposeful right Bento islands (`group/island-sys`, `group/island-hw` with `group/tray-drawer`, and `group/island-ctrl`).
- **Aurora Slate Vibrancy, Unified Popups & Pango Tooltip Fix:** Added `@define-color solid_bg/solid_alt/solid_hover` emission in [`generate-colors.sh`](waybar/scripts/generate-colors.sh), upgraded `minimal-dark` to Aurora Slate (`#38BDF8` -> `#818CF8`, `rgba(13, 16, 25, 0.76)`), escaped `&` in [`updates.sh`](eww/scripts/updates.sh) tooltips, aligned [`popup-toggle.sh`](eww/scripts/popup-toggle.sh) `popup_width()` dimensions, and unified every Eww pill popup (`.aurora-hero` / `.aurora-card` / `.metric-tile`) and companion overlay (`control-center`, `osd`, `dock`, `swaync`, `wlogout`, `rofi`) with the bar aesthetic.
- **Hardware OSD & `minimal-flat` Fix:** Fixed `eww/scripts/transient.sh` early exit when `bar_layout == "minimal-flat"` so volume, brightness, charger, and low-battery OSDs always surface via Quickshell OSD (`ui/quickshell/osd/`) or Eww `transient_island`.
- **v9.0.0 Distro Tooltips:** Updated central `VERSION` (`9.0.0`) surfaced in `custom/launcher` (`distro-logo.sh --bar`).

---

## v8.0.0 — Unified Design System, Quickshell Popover Bridge & Low-Overhead Live Activity

*Highlights:*

- **Rust Core & Quickshell Control Center Bridge:** Retained Waybar as the primary `minimal-flat` bar backed by the compiled Rust `milkywayd` daemon (`core/`, `milkyway health`, `protocol: 2`), while bridging `quicksettings`, `notifications`, and `media` clicks in [`popup-toggle.sh`](eww/scripts/popup-toggle.sh) cleanly to the new GPU-accelerated Quickshell Control Center (`ui/quickshell/control-center/shell.qml` + `cc-backend.py`, with Eww fallback via `ui.popup_backend`).
- **Centralized Design System Cascade:** [`style-engine.py`](scripts/style-engine.py) drives `color_scheme` (`auto | light | dark`), `glass_variant` (`minimal | clear | tinted`), and `reduced_motion` into both Waybar CSS tokens and `ui/design-system/DesignTokens.qml`.
- **Zero-Spawn `live-activity.sh` Idle Path:** Eliminated unnecessary `python3` subprocess bursts on idle Waybar cycles using fast `/dev/video*` (`fuser -s`) and recording/flag gates before shelling out to `privacy.sh`.
- **Bar Distro Launcher Sync:** `custom/launcher` (`distro-logo.sh` displaying `Milkyway v8.0.0` in tooltip) opens the customizable Quickshell Launcher ([`launcher/shell.qml`](launcher/shell.qml)) with dynamic `launcher.tabs` / `launcher.custom_tabs` and exam-safe `Code` tab isolation.

---

## v7.2.0 — Event-Driven Bar, Bottom Parity, Tray Drawer & Streamlined Minimal Style

*Highlights:*

- **Streamlined Single-Style Cleanup:**
  - Removed extra preset Bar Layouts and the 27 alternate UI surface styles, standardizing the shell on the active **`minimal-flat`** bar layout and **`minimal` (*Normal Minimal*)** UI surface style across [`styles/registry.json`](styles/registry.json), [`waybar/switch-theme.sh`](waybar/switch-theme.sh), [`waybar/themes/`](waybar/themes/), [`eww/`](eww/), [`settings/`](settings/), packaging manifests, and tests while retaining all **12 Color Palettes** and adaptive `--wallpaper` mode.
  - Added legacy fallback normalization in [`switch-theme.sh`](waybar/switch-theme.sh) and [`style-engine.py`](scripts/style-engine.py) so older configs cleanly resolve to `minimal-flat` and `minimal`.
- **Event-Driven Signal Upgrades ([`waybar/config.jsonc`](waybar/config.jsonc)):**
  - Replaced `2s` polling loops on `custom/submap`, `custom/live-activity`, and `custom/recording` with signal-driven triggers (`signal: 12`, `14`, and `13`) and slower fallback intervals (`8s` / `15s`), firing `RTMIN+13` and `RTMIN+14` directly from [`eww/scripts/quicksettings.sh`](eww/scripts/quicksettings.sh).
  - Routed `custom/date` through [`eww/scripts/clock-bar.sh`](eww/scripts/clock-bar.sh) `--date` (`signal: 7`) instead of standalone `date` polling.
- **Collapsible Tray Drawer & New Module Interactions:**
  - Added `custom/tray-toggle` + hover `drawer` (`group/tray-drawer`, `200ms`) in `waybar/themes/minimal-flat/config.jsonc`.
  - Added cross-config workspace scrolling (`on-scroll-up` / `on-scroll-down` via [`waybar/scripts/workspace-scroll.sh`](waybar/scripts/workspace-scroll.sh)) and active-window click/middle-click actions (Overview / Toggle Float via [`waybar/scripts/window-act.sh`](waybar/scripts/window-act.sh)) supporting both `hyprland.lua` and `hyprland.conf`.
  - Added middle-click **Power Profile** cycling on `battery` (`battery.sh --cycle-profile`) and cleaner browser/IDE window title rewrite patterns (`Firefox`, `Chromium`, `Chrome`, `VS Code`, `Antigravity`).
  - Enriched [`waybar/scripts/distro-logo.sh`](waybar/scripts/distro-logo.sh) tooltips with Milkyway version (`v7.2.0`), kernel release, uptime, and active layout/UI style.
- **Bottom-Bar Parity, Height Scaling & Settings Toggles:**
  - Updated [`waybar/switch-theme.sh`](waybar/switch-theme.sh) to mirror `margin-top` ↔ `margin-bottom` on bottom bars, scale `bar_height` relative to each layout's base height, apply `appearance.bar_primary_only` monitor output scoping, and strip `appearance.bar_hidden_modules` dynamically (automatically hiding `group/tray-drawer` when `tray` is disabled).
  - Synced [`eww/scripts/popup-toggle.sh`](eww/scripts/popup-toggle.sh) and [`eww/scripts/transient.sh`](eww/scripts/transient.sh) to anchor Eww popups/toasts to `bottom left` / `bottom center` when `bar_position == "bottom"`.
  - Added Waybar bottom-edge `border-top` rules, zero-width `.hidden`/`.empty` idle collapse rules, and `#tray-drawer` / `#workspaces button.urgent` rules in [`scripts/style-engine.py`](scripts/style-engine.py) ([`waybar/style-tokens.css`](waybar/style-tokens.css)).
  - Added Waybar **Module Visibility** & **Primary Monitor Scope** controls into Milkyway Settings ([`settings/shell.qml`](settings/shell.qml), [`settings/settings-backend.py`](settings/settings-backend.py)) and fixed fullscreen `SIGUSR1` Waybar PID restart desync in [`waybar/scripts/hypr-ipc-watcher.py`](waybar/scripts/hypr-ipc-watcher.py).

---

## v7.0.0 — 28 UI Styles Cascade, Event Bus Integration & Symlink Fixes

*Major commits: `73b2582`, `ebbc643`, `99545a4` (2026-12-20)*

- **28 System-Wide UI Surface Styles on Waybar:**
  - Imported `@import "style-tokens.css";` into all 11 theme stylesheets under `waybar/themes/*/style.css` and expanded [`scripts/style-engine.py`](scripts/style-engine.py) to compile borders (`solid`, `double`, `outset`), corner radii, button shapes, font family/weight, transitions, and shadows (`neon`, `retro_bevel`, `hard`/`brutal`/`pixel`, `neumorphic`, `clay`, `crt`, `flat`) across bar shells, grouped clusters (`#islands-sys`, `#islands-status`, `#split-*`), `#workspaces`, `#island-pill`, `#flat-media`, and tooltips.
  - Kept **9 Bar Layouts × 12 Palettes × 28 UI Styles** independent with optional `--auto-pair`.
- **Root-Cause Fixes Discovered in [`waybar/scripts/generate-colors.sh`](waybar/scripts/generate-colors.sh) & [`waybar/scripts/set-wallpaper.sh`](waybar/scripts/set-wallpaper.sh):**
  - Fixed symlink resolution bug (`$WAYBAR_DIR/..` resolving to `~/.config` instead of the repository root via `readlink -f`) that prevented `style-engine.py` from running.
  - Fixed Rofi color block overwriting `POPUP_STYLE` back to `glass` for all non-`minimal` styles right before token emission.
- **Event Bus & Config Migration:**
  - Wired [`waybar/scripts/hypr-ipc-watcher.py`](waybar/scripts/hypr-ipc-watcher.py) to publish Hyprland monitor/fullscreen events over `milkywayd` (`milkyway-daemon.service`) and added `monitoradded`/`monitoraddedv2`/`monitorremoved` hotplug handling.
  - Migrated Bar/Layout/Height/Position settings cleanly into unified `schema_version: 700` ([`eww/scripts/shell-config.py`](eww/scripts/shell-config.py)).

---

## v6.1.0 – v6.1.4 — Multi-Distro Distro Logo, Unified Media Pill & Stability

*Major commits: `47e47f6` – `f6ab326` (2026-12-11 – 2026-12-14)*

- **Dynamic Distro Logo (`custom/launcher`):** Replaced static Arch icon with [`waybar/scripts/distro-logo.sh`](waybar/scripts/distro-logo.sh), scanning `/etc/os-release`, `/etc/lsb-release`, and Omarchy markers for 40+ distros/families, launching Launcher on left click (`--rofi-ai` mode added across [`waybar/scripts/launcher.sh`](waybar/scripts/launcher.sh)).
- **Media Pill Parity (`group/flat-media` & `group/island-pill`):** Added hover-expanding GTK drawer (`group/flat-media-controls` with `Prev`, `Play`, `Next` beside `custom/flat-media-bars`) on flat themes, per-app PipeWire volume scroll, and album-art CSS color syncing (`f33baf3`, `61b7432`, `62c88e4`).
- **Multi-Distro Wayland Hardening:** Untracked generated `active-*` / `colors.*` files (`4580dfa`), hardened `eww` Wayland detection & `PATH` exports (`87c0250`, `818164e`), and synced SwayNC notification badge + Waybar CSS variables (`f6ab326`).

---

## v6.0.0 – v6.0.1 — AI Search Launchers & System Compatibility

*Major commits: `76a9aff` (2026-12-11)*

- Exposed `launcher.sh --rofi-ai` alongside Waybar launcher integration and bumped shell config schema to `v600`/`v601`.
- Added automatic `hyprland.lua` & `hyprland.conf` detection (`milkyway-shell.conf` symlink compatibility) and default Milkyway wallpaper setup (`e0df02e`).

---

## v5.5.1 – v5.5.6 — Wi-Fi Telemetry, Privacy Pill, Keep-Awake & Idle Inhibition

*Major commits: `a987433` – `0b9d0cf` (2026-11-30 – 2026-12-08)*

- **`idle_inhibitor` & Caffeine:** Added native Waybar `idle_inhibitor` keep-awake icon on bars (`a987433`) alongside fullscreen + media automatic `systemd-inhibit --what=idle` inside [`waybar/scripts/hypr-ipc-watcher.py`](waybar/scripts/hypr-ipc-watcher.py).
- **Network & Battery Telemetry:** Upgraded `network` tooltip with live `↓ bandwidthDownBytes · ↑ bandwidthUpBytes`, right-click Wi-Fi rescan notification, and middle-click toggle (`80826ce`); enhanced USB-C/AC charging detection cleanly (`d1982a4`).
- **Notifications & Privacy:** Fixed notification bar badge updates (`84730c9`), added meeting/screen-share privacy state classes to `custom/live-activity` (`7adb8be`), and eliminated duplicate `swaync.service` failures cleanly inside [`waybar/scripts/start-shell.sh`](waybar/scripts/start-shell.sh).
- **Token Overrides & RAM Optimization:** Added `card_radius` and `accent_override` sync through [`waybar/scripts/generate-colors.sh`](waybar/scripts/generate-colors.sh) (`0b9d0cf`) and cut idle script/subprocess overhead (`455fc81`).

---

## v5.0 – v5.4 — 9 Bar Layouts, Live Activity Pill & Popups Evolution

*Major commits: `e2897c1`, `cf331fc`, `9b3000b`, `477b48d`, `f3a025b` (2026-11-29)*

- **Expanded from 2 to 9 Switchable Layouts (`cf331fc`):** Replaced dual-theme setup with `glassmorphism`, `liquid-glass`, `floating-islands`, `neumorphism`, `cyberpunk-neon`, `minimal-flat`, `dock-center`, `minimal-solid`, and `split-pills` in [`waybar/switch-theme.sh`](waybar/switch-theme.sh).
- **Live Activity Pill & Separated Date/Clock:** Added `custom/live-activity` (`e2897c1`), separated clickable `custom/date` and `custom/clock` modules, added smooth workspace & center-inward Arch/Power glyph spacing (`9b3000b`, `477b48d`), and dynamically collapsed `#island-pill` / `#flat-media` borders via `island-state.css` when no player is active (`713d9e4`, `9fedf26`).

---

## v2.0 – v4.1 — Decoupled Palettes, Dynamic Island & Monitor Geometry

*Major commits: `4838deb` – `b48ea03` (2026-11-29)*

- **Decoupled Layouts × Palettes (`b48ea03`):** Separated `switch-theme.sh` geometry from 12 reusable color palettes (`generate-colors.sh`), added 24–30 FPS Cava bars in `island-pill` (`f3a025b`), added per-app PipeWire volume scroll, and switched popups to cursor/monitor-aware positioning (`477b48d`).
- **Glassmorphism & `minimal-flat` Foundation (`7f06c58`, `462ad23`, `0f8bd7f`):** Introduced Obsidian glass, Liquid Water sheen, `custom/weather`, `custom/updates`, CPU/RAM sparkline triggers, and Hyprland blur layer rules.

---

## v1.0 — Initial Dual-Theme Foundation

*Commit: `5f0ed9a` (2026-11-29)*

- Created the initial **Waybar + Eww** shell with two base themes (`floating-purple` and `flat-blue`), shared [`waybar/config.jsonc`](waybar/config.jsonc), integrated bar media pill, wallpaper color hook ([`waybar/scripts/wallpaper-hook.sh`](waybar/scripts/wallpaper-hook.sh)), and core status modules.
