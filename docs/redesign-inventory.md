# Milkyway Shell `v8.0.1` — Complete UI Redesign Inventory

**Branch:** `redesign/v8.0.1`  
**Target Design Spec:** [`docs/design-v10.md`](design-v10.md) ("Milkyway Meridian")

---

## Explicitly Excluded (Protected per Directive)

| Component | Path(s) | Status | Notes |
| --- | --- | --- | --- |
| Window Manager / Hyprland | `hypr/*`, `~/.config/hypr/*` | **DO NOT TOUCH** | Existing layer namespaces (`waybar`, `eww-popup`, `eww-island`, `quickshell-control-center`, `quickshell-osd`, `quickshell-dock`) reused unchanged. |
| Quickshell Launcher ("window manager") | `launcher/*` | **DO NOT TOUCH** | Search engine, custom tabs, Code tab isolation preserved verbatim. |
| Rofi Launcher | `rofi/*` | **DO NOT TOUCH** | Config, modes, and `.rasi` themes left untouched. |
| Lockscreen Auth & Security | `lock/lock.sh`, `lock/scripts/{auth-caps,dpms-ctl,fprint-check,lib.sh,prelock-warn.sh,privacy-ctl,sec-audit.py,suspend-guard.sh}` | **DO NOT TOUCH** | PAM verification, nonces, `Alt+P` strict privacy, cooldowns, crash fallback unchanged. |
| Backend Daemons & Data Logic | `core/*`, `scripts/{milkywayd.py,bus_client.py,math_engine.py,code_engine.py,ai-assist.py,extensions.py,snapshot.py}`, `eww/scripts/{clock-daemon.py,media-daemon.py,notif-watcher.py,calendar.sh,weather.sh,productivity.sh,sysperf.sh,battery.sh,audio.sh,network.sh,bluetooth.sh,clipboard.sh,privacy.sh,overview.sh}` | **PRESERVE CONTRACT** | Data/IPC contracts kept 100% compatible with existing user config (`schema_version` compatibility preserved). |

---

## Complete Redesign Inventory & Component Mapping

### 1. Design Tokens, Styles & Color/Theme Generators
| Item | Action | Old Files Replaced / Removed | New Files Created | Verification |
| --- | --- | --- | --- | --- |
| Style Registry | Replace | `styles/registry.json` (v9 `Milkyway macOS` default) | `styles/registry.json` (`minimal` "Milkyway Meridian" default + legacy alias support) | `verified` |
| Style Compiler | Rewrite | `scripts/style-engine.py` (v9 pill-forcing Waybar rules) | `scripts/style-engine.py` (Meridian tokens, light/dark, 12 palettes, no pill overrides, skips `rofi/`) | `verified` |
| Palette Generator (12 Palettes) | Rewrite | `waybar/scripts/generate-colors.sh` | `waybar/scripts/generate-colors.sh` (Meridian Carbon default `#111317`/`#2dd4bf` + all 12 palettes + wallpaper mode, skips `rofi/`) | `verified` |
| Theme Switcher | Update | `waybar/switch-theme.sh` | `waybar/switch-theme.sh` (`meridian` layout + `minimal-flat` normalization, top/bottom parity, height scaling) | `verified` |
| Quickshell Design System | Delete & Rewrite | `ui/design-system/Tokens.qml`, `DesignTokens.qml`, `Motion.qml`, `qmldir` | `ui/design-system/Tokens.qml` (with `rgba()` parser), `DesignTokens.qml`, `Motion.qml`, `qmldir` | `verified` |
| Quickshell Shared Primitives | Delete & Rewrite | `ui/components/MW*.qml` (v9 capsules/buttons/surfaces) | `ui/components/MW*.qml` (Meridian sharp-chamfered controls, hairline gauges, tabs) | `verified` |

### 2. Waybar Status Bar
| Component / Module | Old Implementation | New Replacement (`waybar/themes/meridian/`) | Verification |
| --- | --- | --- | --- |
| Bar Shell Layout | `waybar/themes/minimal-flat/config.jsonc` & `style.css` (deleted) | Edge-anchored **Meridian Console Rail** (`36px`, flush top/bottom `1px` hairline rule) | `verified` |
| Brand / Launcher Trigger | `custom/launcher` bubble pill | `custom/launcher` chamfered accent notch emblem + hairline divider | `verified` |
| Workspaces | `hyprland/workspaces` gradient round pills | Precision segmented track with 2px active bar indicator + dot for occupied | `verified` |
| Submap / Caps | `custom/submap` pill | Inline crisp rectangular mode flag (0px when idle) | `verified` |
| Active Window | `hyprland/window` dark rounded card | Unboxed editorial typography with app glyph | `verified` |
| Clock & Date | Centered `Clock · Date · Activity` island | Split typographic readout (`HH:MM │ Day DD Mon`) + inline live activity pip | `verified` |
| Media Deck | `group/flat-media` / `group/island-pill` | Compact docked album thumbnail (`4px` radius) + inline controls + mini spectrum + idle collapse | `verified` |
| System Telemetry | `group/island-sys` pill | Single hairline-bordered joined meter (`custom/weather`, `custom/updates`, `cpu#icon`, `memory`, `battery`) with `1px` vertical rules | `verified` |
| Hardware Rail & Tray | `group/island-hw` pill | Unified inline icon rail (`pulseaudio`, `backlight`, `network`, `bluetooth`, `idle_inhibitor`, `group/tray-drawer`) | `verified` |
| Inbox / Settings / Power | `group/island-ctrl` pill | Dedicated console key cluster (`custom/notifications`, `custom/quicksettings`, `custom/power`) | `verified` |
| Bottom Bar Position | Mirrored rounded margins | Flush bottom rail (`border-top: 1px solid`) with clean Eww/OSD bottom anchoring | `verified` |

### 3. Quickshell Desktop Surfaces
| Surface | Old Files Replaced | New Structure | Verification |
| --- | --- | --- | --- |
| Control Center & Notification Inbox & Media Console | `ui/quickshell/control-center/shell.qml` | Master-detail Meridian Console Sheet (`520px`, 3-col radio strip, split audio/telemetry deck, inline stacks inbox, widescreen media deck, Carbon Dark + Porcelain Light) | `verified` |
| Calendar & Planner Popover *(added v8.0.5)* | `ui/quickshell/calendar/shell.qml` | Two-pane Meridian Planner (`728px`, Month/Year dropdowns `1900–2100`, 6×7 leap/future-year grid, `Planner` \| `Feeds` \| `Tasks`, `IpcHandler` toggle; `eww/windows/calendar.yuck` retained as fallback) | `verified` |
| Hardware OSD | `ui/quickshell/osd/shell.qml` | `320x52` Horizontal Meter Toast with category accent bar & linear precision gauge | `verified` |
| Application Dock | `ui/quickshell/dock/shell.qml` | Bottom-docked `52px` Meridian Shelf with `34x34` chamfered tiles & crisp active underline notches | `verified` |

### 4. Eww Popups (`eww/eww.scss`, `eww/eww.yuck`, `eww/windows/*.yuck`)
| Window | File | Redesign Focus | Verification |
| --- | --- | --- | --- |
| Global Eww Theme | `eww/eww.scss` | Blank-page GTK-safe Meridian stylesheet (`1px` hairline frames, `8–10px` radius, linear troughs, zero web CSS) | `verified` |
| Clock Tools | `eww/windows/clock.yuck` | Sunken chrono header + segmented 5-tab workspace (`Timer/Alarm/Stopwatch/Pomo/World`) | `verified` |
| Calendar & Tasks | `eww/windows/calendar.yuck` | Hairline 7-col cell grid (`Month`), Next 7 Days + holidays (`Agenda`), clean ledger (`Tasks`) | `verified` |
| Weather | `eww/windows/weather.yuck` | Station header + 2×3 bordered telemetry table + hourly ribbon + 5-day compact table | `verified` |
| System Performance | `eww/windows/sysperf.yuck` | 2×2 hairline stat ledger + utilization bars + dual SVG sparklines + sortable process list | `verified` |
| Battery | `eww/windows/battery.yuck` | Linear charge gauge + 3-col cell specs + Power Profile segmented bar | `verified` |
| Volume & Calls | `eww/windows/volume.yuck` | Broadcast mixer deck (Clean Mic/Fix Call header, master/mic faders, BT Call bar, app mixers, device lists) | `verified` |
| Brightness | `eww/windows/brightness.yuck` | Display calibration deck (internal backlight + external DDC/CI + Night Light switch) | `verified` |
| Wi-Fi / Network | `eww/windows/wifi.yuck` | Connection inspector + live `rx/tx` + VPN bar + inline passphrase prompt + nearby networks | `verified` |
| Bluetooth | `eww/windows/bluetooth.yuck` | Adapter bar + device table with codec & battery specs + HiFi/Mic profile toggle | `verified` |
| Notifications Fallback | `eww/windows/notifications.yuck` | Left-accented urgency rows, search, view tabs, stack children, OTP/URL chips, Privacy Shield | `verified` |
| QuickSettings Fallback | `eww/windows/quicksettings.yuck` | Meridian Quick Grid (`Controls \| Focus \| Palettes`) matching Control Center visual grammar | `verified` |
| Clipboard | `eww/windows/clipboard.yuck` | Recent captures strip + searchable snippet ledger + pin/delete + Privacy Shield | `verified` |
| Overview | `eww/windows/overview.yuck` | Workspace-tagged open window list + screen-share redaction toggle | `verified` |
| Capture Studio | `eww/windows/capture.yuck` | 3-key shot strip + screen recording deck + last screenshot shortcut | `verified` |
| Media Popup & Dynamic Island | `eww/windows/media-popup.yuck`, `dynamic-island.yuck`, `player-switcher.yuck` | Compact integrated media deck + transient event toast strip + player list | `verified` |
| StandBy & In-Shell Settings | `eww/windows/standby.yuck`, `settings.yuck`, `dock.yuck`, `popup-backdrop.yuck` | Clean fullscreen desk dashboard + tabbed fallback controls | `verified` |

### 5. Companion Applications & Lock Screen Visuals
| Component | Old Files Replaced | New Visual Structure | Verification |
| --- | --- | --- | --- |
| Settings Studio (Quickshell) | `settings/shell.qml`, `settings/Theme.qml` | Left grouped category index (2px accent selection rule, no macOS stoplights) + header search + non-clipping responsive cards | `verified` |
| Settings Fallback (GTK3) | `settings/settings-gtk.py` | Updated GTK CSS matching Meridian Carbon + Teal/Copper palette | `verified` |
| Lock Screen Visuals (QML) | `lock/components/{Avatar,Clock,MediaPill,PasswordField,StatusPills,SystemButtons}.qml` | Meridian Lock Console (restrained tabular clock, hairline chamfered auth input, crisp corner telemetry, clean visual cards; auth/security scripts untouched) | `verified` |
| Hyprlock Fallback Theme | `lock/scripts/render-hyprlock` | Updated visual geometry matching Meridian QML lock appearance | `verified` |
| SwayNC Notifications | `swaync/style.css` | Sharp chamfered notification frames (`10px`), left urgency accent rule, GTK-compliant rules | `verified` |
| Power Menu (`wlogout`) | `wlogout/style.css` | 3×2 hairline Bento tiles (`10px`), top accent hover bar, danger red on Shutdown | `verified` |
