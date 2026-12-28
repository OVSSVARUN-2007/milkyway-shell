# Milkyway Shell Extension Architecture (`v8.0.0`)

Extensions allow adding custom status items, launcher actions, or productivity workflows without modifying `milkywayd` or core UI code.

- **Placement:** `extensions/official/<id>/`, `extensions/community/<id>/`, or `$XDG_CONFIG_HOME/waybar-shell/extensions/<id>/`
- **Security Isolation:** Extensions NEVER run inside `milkywayd`. `scripts/extensions.py` validates every `manifest.json` against explicit allowlisted permissions (`state.read:*`, `notify`, `launcher.items`) and launches entrypoints in a minimal environment with strict timeouts.
