#!/usr/bin/env bash
# launcher.sh — Toggles the animated Quickshell Fuzzy+Semantic Launcher (with Rofi Search fallback).

set -euo pipefail

export PATH="$HOME/.local/bin:$HOME/.cargo/bin:$PATH"
LAUNCHER_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/launcher"

if [[ "${1:-}" == "--rofi" ]]; then
  if pgrep -x rofi >/dev/null 2>&1; then
    pkill -x rofi
    exit 0
  fi
  exec rofi -show Search
fi

if [[ "${1:-}" == "--rofi-ai" ]]; then
  if pgrep -x rofi >/dev/null 2>&1; then
    pkill -x rofi
    exit 0
  fi
  exec rofi -show AI
fi

if command -v qs >/dev/null 2>&1 && [[ -f "$LAUNCHER_DIR/shell.qml" ]]; then
  if qs ipc -p "$LAUNCHER_DIR" call launcher toggle >/dev/null 2>&1; then
    exit 0
  fi

  # Warm daemon not running yet — start via systemd or detached qs, then open smoothly
  if command -v systemctl >/dev/null 2>&1; then
    systemctl --user start waybar-launcher.service >/dev/null 2>&1 || true
  fi
  if ! qs ipc -p "$LAUNCHER_DIR" call launcher open >/dev/null 2>&1; then
    setsid -f qs -d -n -p "$LAUNCHER_DIR" >/dev/null 2>&1
    for _ in $(seq 1 25); do
      if qs ipc -p "$LAUNCHER_DIR" call launcher open >/dev/null 2>&1; then
        exit 0
      fi
      sleep 0.06
    done
  fi
  exit 0
fi

if pgrep -x rofi >/dev/null 2>&1; then
  pkill -x rofi
  exit 0
fi

if command -v rofi >/dev/null 2>&1; then
  exec rofi -show Search
elif command -v wofi >/dev/null 2>&1; then
  exec wofi --show drun
fi
