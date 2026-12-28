# ADR-001: Hybrid Rust Core + Qt6/Quickshell + Waybar + Python Coexistence (`v8.0.0`)

## Context
In `v7.2.0`, Milkyway Shell ran 6 separate long-running Python daemons (~140 MiB combined RSS), spawned nested bash+python subshells on bar polling cycles (`live-activity.sh`), and rendered popups via Eww GTK3 alongside Quickshell Qt6 lockscreen/launcher UIs.

## Decision
1. **Rust Core (`core/`):** Build `milkywayd`, `milkyway-ipc`, `milkyway-config`, `milkyway-state`, and `milkyway-telemetry` with zero external crates for instant offline cross-distro builds.
2. **Waybar Kept as Default Bar:** Waybar v0.16 (`minimal-flat`) remains the primary bar while progressive Quickshell Control Center / Notification / Media popovers replace Eww GTK3 popups (`ui.popup_backend: quickshell | eww`).
3. **Python Coexistence:** Keep Python for high-leverage engines (`math_engine.py`, `code_engine.py`, `ai-assist.py`, `weather.sh`, `style-engine.py`) with Unix-socket compatibility so old and new subsystems operate together cleanly during migration.
