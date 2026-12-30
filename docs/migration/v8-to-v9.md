# Migrating Milkyway Shell from `v8.0.0` to `v9.0.0`

## Automatic Migration & Rollback
- On first invocation of [`eww/scripts/shell-config.py`](../../eww/scripts/shell-config.py) or `milkywayd`, existing `schema_version: 800` (or `700`/`601`) configs are backed up to `~/.config/waybar-shell/backups/pre-v900-...` before migrating cleanly to `schema_version: 900`.
- All existing user customizations (`appearance.palette`, `weather.city`, `pomodoro`, `launcher.tabs`, `launcher.custom_tabs`, `lock.*`, etc.) are preserved intact; missing v9 keys are populated safely without overwriting user values.
- Rollback anytime via `milkyway config --rollback` or `milkyway snapshot restore <name>`.

## New Schema `v900` Defaults & Additions
- **Defaults for fresh installs:** `appearance.palette = "minimal-dark"`, `lock.blur_level = "sharp"`, `lock.fido2 = true`, `lock.grace_warning_seconds = 12`.
- **`desktop` section (`widgets_enabled`, `standby_clock_24h`, `standby_show_agenda`, `standby_show_weather`, `standby_show_media`):** Unified widget & StandBy presentation toggles.
- **`launcher` additions:** `search_history` (recent non-code queries, excluding exam-isolated `code` tab entries) and `show_hints` (keyboard hint footer toggle).
- **`lock/scripts/shell-config.py` sync:** `sync_lock_ini()` now synchronizes `fido2` and `grace_warning_seconds` into `~/.config/lock/config` alongside `blur_level = sharp|soft|balanced|deep`.

## Component & UI Upgrades in `v9.0.0`
- **Design System (`ui/design-system/` + `ui/components/`):** Unified `Tokens.qml`, `Motion.qml`, and 10 shared `MW*` QML components driving Settings Studio (15 searchable categories + Preview/Apply/Cancel/Rollback), Bento Control Center, Notification Center, Universal Launcher, and Hardware OSD (`ui/quickshell/osd/`).
- **Bug Fixes:**
  - `cc-backend.py` now routes Night Light toggles to `brightness.sh --toggle-nightlight` and notification clear-all to `notifications.sh --clear-all`.
  - `wlogout/layout` suspend calls `lock/lock.sh --lock-suspend` instead of raw `systemctl suspend`.
  - `eww/scripts/transient.sh` no longer exits early on `minimal-flat` and forwards transient hardware OSD events to Quickshell OSD when `ui.popup_backend == "quickshell"`.
  - `scripts/style-engine.py` preserves `minimal-flat`'s signature underline workspace indicator and emits full Light/Dark neutral graphite & porcelain surface tokens.
