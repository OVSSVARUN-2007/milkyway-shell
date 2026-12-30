# Milkyway Meridian (`v8.0.1`) — Desktop Design System Specification

> **Design Identity:** *Precision Instrumentation Console.* Inspired by modern audio mastering desks, automotive digital cockpits, GNOME Libadwaita structure, and Omarchy restraint — uniting architectural hairline grids, typographic clarity, and functional shape differentiation across every surface.

---

## 1. Structural Departure from v9

| Dimension | Legacy v9 ("Celestial Islands") | New v8.0.1 ("Milkyway Meridian") |
| --- | --- | --- |
| **Bar Silhouette** | Detached floating pill capsules with `margin: 6px 12px` | **Flush Edge-Anchored Rail** (`height: 36px`, `margin: 0`) separated by a `1px` crisp structural hairline rule |
| **Component Shape Language** | Nearly every widget used identical dark `999px` / `16px` capsules | **4 Intentional Shapes**: Segmented Track (Workspaces), Unboxed Typography (Window / Time / Date), Joined Gauge Meter (CPU/RAM/Bat), Square Chamfered Keys (Brand / Actions) |
| **Workspaces** | Glowing cyan-indigo gradient blobs | Flat segmented cells (`4px` radius) with a sharp `2px` active indicator bar + subtle occupied pip |
| **Default Palette** | Deep space slate + cyan/indigo/purple neon highlights | **Carbon Ink & Mineral Teal / Copper** (`#111317` base, `#181b21` elevated surface, `#edf1f7` primary text, `#2dd4bf` Mineral Teal primary accent, `#e5a95c` Copper secondary status, ZERO neon purple/blue) |
| **Radius Scale** | Large bubbly `16px–22px` cards everywhere | Crisp architectural **`4px` (controls) · `8px` (subcards/OSD) · `10px` (popups/dock/panels)** |
| **Elevation Model** | Heavy blurred glow shadows and stacked glass borders | **Tonal Surface Stepping + `1px` Hairline Borders** (recessed `<->` base `<->` raised `<->` hover) cleanly functional in both **Dark** and **Light** schemes |

---

## 2. Color & Palette Tokens (`generate-colors.sh` + `style-engine.py`)

Every surface reads generated tokens from a single pipeline (`waybar/colors.css`, `waybar/style-tokens.css`, `eww/colors.scss`, `eww/style-tokens.scss`, `ui/design-system/design-tokens.json`, `swaync/colors-waybar.css`, `wlogout/style-tokens.css`, `lock/colors` + `lock/style-tokens.json`).

### Semantic Surface Hierarchy
- **`bgCanvas` (`solid_bg`):** Deepest matte panel backdrop (`#111317` dark / `#f4f5f7` light)
- **`bgSurface` (`surface`):** Primary floating popover / window canvas (`rgba(17, 19, 23, 0.94)` dark / `rgba(248, 249, 251, 0.95)` light)
- **`bgElevated` (`solid_alt` / `surface_alt`):** Grouped instrument panels, sliders troughs, and Bento cards (`#181b21` / `#ffffff`)
- **`bgHover` (`surface_hover`):** Interactive hover lift (`#22262f` / `#e8ebf0`)
- **`borderHairline` (`border_subtle`):** `1px` structural grid separator (`rgba(255, 255, 255, 0.09)` dark / `rgba(17, 19, 23, 0.10)` light)
- **`borderActive`:** Crisp accent rim on focus/selection

### Default Palettes & Cross-Palette Contract
1. **Default (`style-default` / `minimal-dark`):** **Meridian Carbon** — Carbon `#111317`, Surface `#181b21`, Mineral Teal `#2dd4bf`, Copper `#e5a95c`, Sage Green `#4ade80`, Crimson `#f87171`.
2. **All 12 Presets Preserved:** `style-default`, `minimal-dark`, `catppuccin`, `rose-pine`, `tokyo-night`, `nord`, `gruvbox`, `obsidian`, `dracula`, `everforest`, `kanagawa`, `synthwave`, plus adaptive `--wallpaper`.
3. **Light & Dark Scheme Support (`appearance.color_scheme = light | dark | auto`):** Switching to `light` flips `solid_bg`, `solid_alt`, `text_primary`, `text_muted`, borders, and computes accessible foreground contrast (`on_accent`).

---

## 3. Typography, Spacing, Radius & Motion Scales

- **Typography:**
  - UI Sans: `"Inter", "Noto Sans", sans-serif` (clean labels, `12.5px` body, `14px` section headings, `10px` uppercase tracked labels).
  - Monospace Telemetry: `"JetBrainsMono Nerd Font", monospace` with tabular numerals (`tnum`) for clocks, percentages, CPU/RAM/Battery gauges, and timestamps.
- **Spacing Grid (`4px` base unit):** `4px` micro, `8px` standard gap, `12px` card padding, `16px` window padding.
- **Corner Radii:** `2px` bar indicators, `4px` inputs/buttons/thumbs/segments, `8px` sub-panels & sliders, `10px` primary floating panels & tiles (`radius_px: 10`).
- **Motion Curves:** Fast crisp state snap (`110ms` / `130ms OutCubic`), panel entrance (`150ms`), honoring `appearance.reduced_motion = true` (`0ms` transitions) and zero continuous idle animations.

---

## 4. Waybar Architecture (`waybar/themes/meridian/`)

```text
+----------------------------------------------------------------------------------------------------------+
| [M] | 1  2  3  4  5 | App Title          ||  20:48 │ Tue 30 Dec │ ▶ Track [❚❚] || 26°C | CPU RAM BAT | 🔊 ☀ 📶 ᛒ ▾ | 🔔 ⚙ ⏻ |
+----------------------------------------------------------------------------------------------------------+
  Left                                      Center                                  Right
```

- **Zones:**
  - **Left:** `custom/launcher` (sharp emblem key) -> `hyprland/workspaces` (segmented track w/ active indicator strip) -> `custom/submap` (collapsed when idle) -> `hyprland/window` (unboxed clean app title).
  - **Center:** `custom/clock` + `1px` vertical divider + `custom/date` + `custom/live-activity` + docked `group/media-deck` (collapsed cleanly to `0px` via `island-state.css` when stopped).
  - **Right:** `custom/weather` -> `group/hw-meter` (`custom/updates`, `cpu#icon`, `memory`, `battery` joined inside one hairline grid block) -> `group/hw-rail` (`pulseaudio`, `backlight`, `network`, `bluetooth`, `idle_inhibitor`, `group/tray-drawer`) -> `group/console-keys` (`custom/notifications`, `custom/quicksettings`, `custom/power`).
- **Top & Bottom Symmetry:** `margin: 0`; top mode renders a bottom `1px` hairline rule (`border-bottom`), bottom mode swaps cleanly to `border-top` and anchors all popups/OSDs appropriately.

---

## 5. Surface-by-Surface Implementation Rules

1. **Quickshell Control Center (`ui/quickshell/control-center/`):** Master-detail architectural console (`520px` width, `10px` corners). Fixed explicit pixel column allocations prevent Qt Layout collapse: 3-card radio strip (`Wi-Fi`, `Bluetooth`, `Focus+Switches`), split middle (`Audio/Display Sliders` left + `System Telemetry & Power Profile` right), tabbed `Inbox` stacks, and widescreen `Media` console.
2. **Quickshell OSD (`ui/quickshell/osd/`):** Slim horizontal telemetry toast (`320x52`, `8px` radius, `3px` colored left bar, icon square, label + value, sharp linear progress meter).
3. **Quickshell Dock (`ui/quickshell/dock/`):** `52px` Meridian bottom shelf (`10px` corners, `34x34` chamfered icon tiles, `14x2px` active underline mark, clean Settings & Launcher divider).
4. **Eww Popups (`eww/`):** Pure GTK-compliant CSS (zero web-only properties). Uses bordered cells, tabular readouts, hairline internal dividers, and non-overlapping `compute_geometry` placement.
5. **Settings Studio (`settings/`):** Left index list with `3px` left accent bar (removing macOS stoplight window dots), inline top-bar Search, structured `8px` cards, live Dark/Light + 12-palette switcher, and synced GTK3 fallback (`settings-gtk.py`).
6. **Lock Screen (`lock/`):** Retains 100% of PAM/nonce/`Alt+P`/hyprlock/audit security code untouched while replacing bubbly glass pills with Meridian sharp-chamfered `8px` cards, clean tabular clock typography, precision underline-accented password field, and matching `render-hyprlock` geometry.
7. **SwayNC & Wlogout:** `10px` chamfered notification frames (`3px` left status bar) and `3x2` Bento Console logout tiles.
