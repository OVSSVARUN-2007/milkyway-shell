#!/usr/bin/env bash
# launcher.sh — Toggles the application launcher (rofi drun / wofi fallback).

set -euo pipefail

if pgrep -x rofi >/dev/null 2>&1; then
  pkill -x rofi
  exit 0
fi

if command -v rofi >/dev/null 2>&1; then
  exec rofi -show Search
elif command -v wofi >/dev/null 2>&1; then
  exec wofi --show drun
fi
