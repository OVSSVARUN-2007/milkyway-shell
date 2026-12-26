#!/usr/bin/env bash
# prelock-warn.sh — Pre-lock dim grace warning BEFORE locking (never passwordless unlock after locking).

set -euo pipefail

RUNTIME_DIR="${XDG_RUNTIME_DIR:-/tmp/milkyway-lock-$UID}/milkyway-lock"
WARN_ID_FILE="$RUNTIME_DIR/prelock-notify-id"

case "${1:---warn}" in
  --warn)
    secs="${2:-12}"
    mkdir -p "$RUNTIME_DIR"
    chmod 700 "$RUNTIME_DIR" 2>/dev/null || true
    if command -v notify-send >/dev/null 2>&1; then
      # Replace existing pre-lock warning cleanly if notify-send supports -p / -r
      rep_arg=()
      if [[ -f "$WARN_ID_FILE" ]]; then
        old_id="$(cat "$WARN_ID_FILE" 2>/dev/null || true)"
        [[ "$old_id" =~ ^[0-9]+$ ]] && rep_arg=(-r "$old_id")
      fi
      new_id="$(notify-send -p "${rep_arg[@]}" -u low -t "$(( secs * 1000 ))" -a "Milkyway Lock" \
        "Locking in ${secs}s" "Move pointer or press a key to stay unlocked" 2>/dev/null || true)"
      if [[ "$new_id" =~ ^[0-9]+$ ]]; then
        printf '%s\n' "$new_id" > "$WARN_ID_FILE"
        chmod 600 "$WARN_ID_FILE" 2>/dev/null || true
      fi
    fi
    ;;
  --clear)
    if [[ -f "$WARN_ID_FILE" ]] && command -v notify-send >/dev/null 2>&1; then
      old_id="$(cat "$WARN_ID_FILE" 2>/dev/null || true)"
      if [[ "$old_id" =~ ^[0-9]+$ ]]; then
        notify-send -r "$old_id" -t 10 -u low -a "Milkyway Lock" "Lock Cancelled" "" >/dev/null 2>&1 || true
      fi
    fi
    rm -f "$WARN_ID_FILE"
    ;;
esac
