#!/usr/bin/env bash
# suspend-guard.sh — Suspends on idle unless Caffeine, audio, or a fullscreen window/video is active.

set -euo pipefail

LOCK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# Skip suspend if manual Caffeine mode is active
if [[ -x "$LOCK_DIR/scripts/caffeine" ]]; then
  _caf="$("$LOCK_DIR/scripts/caffeine" status 2>/dev/null || true)"
  grep -Fq '"active"' <<<"$_caf" && exit 0
fi

# Skip suspend if any MPRIS player is actively playing
if command -v playerctl >/dev/null 2>&1; then
  _pstat="$(playerctl -a status 2>/dev/null || true)"
  grep -Fxq "Playing" <<<"$_pstat" && exit 0
fi

# Skip suspend if any PulseAudio/PipeWire stream is uncorked (playing audio)
if command -v pactl >/dev/null 2>&1; then
  _sinks="$(pactl list sink-inputs 2>/dev/null || true)"
  grep -Fq 'Corked: no' <<<"$_sinks" && exit 0
fi

# Skip suspend if ALSA PCM stream is actively running
if grep -qr '^state: RUNNING$' /proc/asound/card*/pcm*/sub*/status 2>/dev/null; then
  exit 0
fi

# Skip suspend if any visible workspace has a fullscreen window (works across monitors)
if command -v hyprctl >/dev/null 2>&1 && [[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]]; then
  if python3 - <<'PY' >/dev/null 2>&1
import json, subprocess, sys
mons = json.loads(subprocess.check_output(["hyprctl", "monitors", "-j"], text=True, stderr=subprocess.DEVNULL))
vis_ws = {m.get("activeWorkspace", {}).get("id") for m in mons}
clients = json.loads(subprocess.check_output(["hyprctl", "clients", "-j"], text=True, stderr=subprocess.DEVNULL))
sys.exit(0 if any(c.get("workspace", {}).get("id") in vis_ws and int(c.get("fullscreen", 0) or 0) != 0 for c in clients) else 1)
PY
  then
    exit 0
  fi
fi

exec systemctl suspend
