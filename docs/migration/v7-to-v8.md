# Migrating Milkyway Shell from `v7.2.0` to `v8.0.0`

## Automatic Migration & Rollback
- On first load of [`eww/scripts/shell-config.py`](../../eww/scripts/shell-config.py) or `milkywayd`, existing `schema_version: 700` (or `601`) configs are backed up to `~/.config/waybar-shell/backups/pre-v800-...` before upgrading to `schema_version: 800`.
- Rollback anytime via: `milkyway config --rollback` or `milkyway snapshot restore <name>`.

## New v8.0.0 Options
- `ui.popup_backend`: `"quickshell"` (default Control Center/Notifications/Media QML) or `"eww"` (legacy fallback)
- `appearance.color_scheme`: `"auto" | "light" | "dark"`
- `appearance.glass_variant`: `"minimal" | "clear" | "tinted"`
- `appearance.reduced_motion`: `true | false`
- `intelligence`: `code_engine_enabled`, `math_plotting`, `contextual_desktop`, `ocr_context`
- `launcher`:
  - `tabs`: ordered list of enabled built-in launcher tabs (`["all", "ai", "code", "apps", "files", "clip", "emoji", "windows", "notes"]`). Removing `"code"` hides the Code tab completely (exam-safe mode), and DSA code snippets never appear in `"all"` or other tabs.
  - `custom_tabs`: user-defined launcher tabs (`Apps`, `Files`, `Web & Cmd`, `Windows`) created & managed via **Milkyway Settings → `Launcher Tabs`** (`milkyway settings launcher`).

## New v8.0.0 CLI & Runtime Commands
- `milkyway health` / `milkyway telemetry`: query `milkywayd` IPC v2 adapter health & native Linux `/proc`+`sysfs`+`power_supply` telemetry
- `milkyway extensions --list` / `--run <id> --status`: inspect & execute manifest-validated sandboxed extensions
- `milkyway lock --setup-pam`: read-only PAM hardware capability probe (`Password`, `fprintd`, `U2F`) & template locations
