# ADR-002: Milkyway Design System v9, Reusable QML Primitives & Unified Visual Language (`v9.0.0`)

## Context
In `v8.0.0`, Quickshell surfaces (`launcher`, `settings`, `ui/quickshell/control-center`, `lock`) each maintained separate `FileView`-backed `Theme.qml` singletons, resulting in duplicated style watchers, inconsistent colors/radii/margins, leftover purple-neon glow treatments, and missing CSS tokens across Eww and SwayNC.

## Decision
1. **Single Authoritative QML Design System (`ui/design-system/`):**
   - `Tokens.qml` owns the single `FileView` watching `~/.config/lock/style-tokens.json` (plus appearance mode, elevation, surface hierarchy, hairline border tokens, tabular numerals, icon sizing, and reduced-motion timing) emitted by [`scripts/style-engine.py`](../../scripts/style-engine.py).
   - `Motion.qml` centralizes easing curves and `reducedMotion`-aware durations (`hover`, `open`, `close`, `press`, `drawer`).
   - `DesignTokens.qml`, `launcher/Theme.qml`, and `settings/Theme.qml` delegate cleanly to `Tokens` instead of spawning redundant file watchers.
2. **Neutral Graphite & Silver Default Visual Language:**
   - Default palette shifts to `minimal-dark` (`#101216` / `#171A21` graphite surfaces, `#5E9BFF` restrained sapphire accent) paired with crisp `minimal` surface geometry, hairline borders (`borderHairline`), and no unprompted neon shadows or loud gradients across Waybar, Eww, Quickshell, SwayNC, Rofi, Wlogout, and Lockscreen.
   - `Light` / `Dark` / `Auto` schemes and `Minimal` / `Clear` / `Tinted` surface modes cascade consistently through `style-engine.py` into both QML and CSS/SCSS/RASI targets.
3. **Reusable QML Component Library (`ui/components/`):**
   - Standardized primitives (`MWSurface`, `MWCard`, `MWButton`, `MWSwitch`, `MWSlider`, `MWSegmentedControl`, `MWTextField`, `MWBadge`, `MWSectionHeader`, `MWSettingRow`) enforce consistent hover/focus/pressed/selected/disabled states across Settings Studio v9, Control Center Bento, Hardware OSD (`ui/quickshell/osd/`), and Universal Launcher.
4. **Sharp Lockscreen Wallpaper Default Without Weakening Security:**
   - `lock.blur_level` defaults to `"sharp"` (full-bleed resolution-matched crop + restrained readability vignette via `blur-background`), while preserving every `v7.2`/`v8.0` security invariant (`flock`, single-use unlock nonce, zero IPC unlock, `Alt+P` strict privacy redaction at data providers, PAM-only authentication, `hyprlock` crash supervisor, `--confirm-locked` before suspend).
