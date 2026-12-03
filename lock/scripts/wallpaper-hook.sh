#!/usr/bin/env bash
# wallpaper-hook.sh — Regenerates cached lockscreen background on desktop wallpaper change.
exec "${XDG_CONFIG_HOME:-$HOME/.config}/lock/scripts/blur-background" --force
