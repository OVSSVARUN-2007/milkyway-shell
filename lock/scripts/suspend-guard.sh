#!/usr/bin/env bash
# suspend-guard.sh — Suspends on idle unless audio or a fullscreen window/video is active.

set -euo pipefail

# Skip suspend if any MPRIS player is actively playing
if command -v playerctl >/dev/null 2>&1; then
  if playerctl -a status 2>/dev/null | grep -qx "Playing"; then
    exit 0
  fi
fi

# Skip suspend if any PulseAudio/PipeWire stream is uncorked (playing audio)
if command -v pactl >/dev/null 2>&1; then
  if pactl list sink-inputs 2>/dev/null | grep -q 'Corked: no'; then
    exit 0
  fi
fi

# Skip suspend if ALSA PCM stream is actively running
if grep -qr '^state: RUNNING$' /proc/asound/card*/pcm*/sub*/status 2>/dev/null; then
  exit 0
fi

# Skip suspend if a fullscreen window (e.g. video player) is open on an active workspace
if command -v hyprctl >/dev/null 2>&1 && [[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]]; then
  if hyprctl activewindow -j 2>/dev/null | jq -e '(.fullscreen // 0) != 0' >/dev/null 2>&1; then
    exit 0
  fi
fi

exec systemctl suspend
