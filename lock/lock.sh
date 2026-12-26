#!/usr/bin/env bash
# lock.sh — Isolated single-instance lockscreen supervisor with nonce-verified unlock & hyprlock crash recovery.

set -euo pipefail

LOCK_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/lock"
EWW_POPUP_CTL="${XDG_CONFIG_HOME:-$HOME/.config}/eww/scripts/popup-toggle.sh"
# shellcheck source=scripts/lib.sh
source "$LOCK_DIR/scripts/lib.sh"

RUNTIME_DIR="${XDG_RUNTIME_DIR:-/tmp/milkyway-lock-$UID}/milkyway-lock"
AUDIT_PY="$LOCK_DIR/scripts/sec-audit.py"
INSTANCE_LOCK="$RUNTIME_DIR/instance.lock"
EXPECTED_NONCE="$RUNTIME_DIR/expected.nonce"
VERIFIED_NONCE="$RUNTIME_DIR/verified.nonce"
STRICT_FILE="$RUNTIME_DIR/strict-privacy"

mkdir -p "$RUNTIME_DIR"
chmod 700 "$RUNTIME_DIR" 2>/dev/null || true

PREVIEW=0
LOCK_SUSPEND=0
CONFIRM_LOCKED=0
for arg in "$@"; do
  case "$arg" in
    --preview) PREVIEW=1 ;;
    --lock-suspend) LOCK_SUSPEND=1 ;;
    --confirm-locked) CONFIRM_LOCKED=1 ;;
  esac
done

is_lock_active() {
  # Live lock requires EITHER an active lock supervisor flock OR an active locker process
  if command -v flock >/dev/null 2>&1 && [[ -f "$INSTANCE_LOCK" ]]; then
    if ! flock -n "$INSTANCE_LOCK" true 2>/dev/null; then
      pgrep -x hyprlock >/dev/null 2>&1 && return 0
      pgrep -f "quickshell.*lock/shell\.qml" >/dev/null 2>&1 && return 0
    fi
  fi
  pgrep -x hyprlock >/dev/null 2>&1 && return 0
  pgrep -f "quickshell.*lock/shell\.qml" >/dev/null 2>&1 && return 0
  return 1
}

ensure_locked_wait() {
  if ! is_lock_active; then
    lock_active_session || setsid -f "$0" >/dev/null 2>&1 || true
    for _ in $(seq 1 40); do
      is_lock_active && break
      sleep 0.1
    done
  fi
  is_lock_active
}

if [[ "$CONFIRM_LOCKED" -eq 1 && "$PREVIEW" -eq 0 ]]; then
  if ensure_locked_wait; then
    exit 0
  fi
  [[ -f "$AUDIT_PY" ]] && python3 "$AUDIT_PY" --record-event suspend_aborted supervisor unconfirmed_lock >/dev/null 2>&1 || true
  exit 1
fi

if [[ "$LOCK_SUSPEND" -eq 1 && "$PREVIEW" -eq 0 ]]; then
  if ensure_locked_wait; then
    exec systemctl suspend
  fi
  [[ -f "$AUDIT_PY" ]] && python3 "$AUDIT_PY" --record-event suspend_aborted supervisor lock_failed >/dev/null 2>&1 || true
  command -v notify-send >/dev/null 2>&1 && notify-send -u critical "Lock Failed" "Aborted suspend because screen lock did not engage." >/dev/null 2>&1 || true
  exit 1
fi

LOCAL_QS="$HOME/.local/bin/quickshell"
if [[ -x "$LOCAL_QS" ]]; then
  export QML_IMPORT_PATH="$HOME/.local/lib/qt6/qml${QML_IMPORT_PATH:+:$QML_IMPORT_PATH}"
  export QML2_IMPORT_PATH="$HOME/.local/lib/qt6/qml${QML2_IMPORT_PATH:+:$QML2_IMPORT_PATH}"
  QS_BIN="$LOCAL_QS"
else
  QS_BIN="quickshell"
fi

BACKEND="$(lock_cfg_get backend quickshell)"
if [[ "$PREVIEW" -eq 0 && "$BACKEND" != "hyprlock" ]] && ! command -v "$QS_BIN" >/dev/null 2>&1; then
  BACKEND="hyprlock"
fi

if [[ "$PREVIEW" -eq 1 ]]; then
  export LOCK_PREVIEW=1
  exec "$QS_BIN" -p "$LOCK_DIR/shell.qml"
fi

# Atomic single-instance lock prevents duplicate authentication sessions
exec 9>"$INSTANCE_LOCK"
chmod 600 "$INSTANCE_LOCK" 2>/dev/null || true
if ! flock -n 9; then
  exit 0
fi

# Close overlays so keyboard/pointer focus transfers immediately to the lock surface
pkill -x wlogout >/dev/null 2>&1 || true
pkill -x rofi >/dev/null 2>&1 || true
if [[ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ]] && command -v swaync-client >/dev/null 2>&1 && pgrep -x swaync >/dev/null 2>&1; then
  if command -v timeout >/dev/null 2>&1; then
    timeout 0.5 swaync-client -cp >/dev/null 2>&1 || true
  else
    swaync-client -cp >/dev/null 2>&1 || true
  fi
fi

if [[ -x "$EWW_POPUP_CTL" ]]; then
  "$EWW_POPUP_CTL" --close-all >/dev/null 2>&1 || true
elif command -v eww >/dev/null 2>&1 && pgrep -x 'eww(-wayland|-x11)?' >/dev/null 2>&1; then
  eww close-all >/dev/null 2>&1 || true
fi

THEME_CUR="$(lock_cfg_get theme waybar)"
BG_SETTING="$(lock_cfg_get background wallpaper)"
CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/lock"
mkdir -p "$CACHE_DIR"
chmod 700 "$CACHE_DIR" 2>/dev/null || true
BG_CACHE="$CACHE_DIR/bg-$THEME_CUR.png"
if [[ "$BG_SETTING" == "screenshot" || ! -f "$BG_CACHE" ]]; then
  "$LOCK_DIR/scripts/blur-background" >/dev/null 2>&1 || true
else
  "$LOCK_DIR/scripts/blur-background" >/dev/null 2>&1 &
fi

printf '%s launching lock backend=%s theme=%s\n' "$(date -Is)" "$BACKEND" "$THEME_CUR" >> "$CACHE_DIR/lock.log"
chmod 600 "$CACHE_DIR/lock.log" 2>/dev/null || true

if [[ "$(lock_cfg_get mute_mic_on_lock false)" == "true" ]]; then
  if command -v wpctl >/dev/null 2>&1; then
    wpctl set-mute @DEFAULT_AUDIO_SOURCE@ 1 >/dev/null 2>&1 || true
  elif command -v pactl >/dev/null 2>&1; then
    pactl set-source-mute @DEFAULT_SOURCE@ 1 >/dev/null 2>&1 || true
  fi
fi

# Reset session strict-privacy unless persistently enabled in lock/config
if [[ "$(lock_cfg_get strict_privacy false)" == "true" ]]; then
  : > "$STRICT_FILE"
  chmod 600 "$STRICT_FILE" 2>/dev/null || true
else
  rm -f "$STRICT_FILE"
fi

[[ -f "$AUDIT_PY" ]] && python3 "$AUDIT_PY" --record-event lock_engage supervisor "$BACKEND" >/dev/null 2>&1 || true

if [[ "$BACKEND" == "hyprlock" ]]; then
  "$LOCK_DIR/scripts/render-hyprlock" >/dev/null 2>&1 || true
  if hyprlock --immediate-render; then
    rm -f "$STRICT_FILE" "$EXPECTED_NONCE" "$VERIFIED_NONCE"
    [[ -f "$AUDIT_PY" ]] && python3 "$AUDIT_PY" --on-unlock password >/dev/null 2>&1 || true
    exit 0
  fi
  exit 1
fi

# Pre-render hyprlock config asynchronously so emergency fallback stays fresh without delaying locker launch
"$LOCK_DIR/scripts/render-hyprlock" >/dev/null 2>&1 &
RENDER_PID=$!

# Issue per-session cryptographic unlock nonce (verified exclusively after PamResult.Success)
NONCE="$(python3 "$AUDIT_PY" --init-nonce 2>/dev/null || true)"
unset LOCK_PREVIEW || true
export LOCK_AUTH_NONCE="$NONCE"

# Keep supervisor alive if trapped by non-SIGTERM or if locker crashes
trap '' HUP
CHILD_PID=0
"$QS_BIN" -p "$LOCK_DIR/shell.qml" &
CHILD_PID=$!
set +e
wait "$CHILD_PID"
QS_RC=$?
set -e

verify_unlock_nonce() {
  [[ -n "$NONCE" && -f "$EXPECTED_NONCE" && -f "$VERIFIED_NONCE" ]] || return 1
  local exp ver
  exp="$(tr -d '[:space:]' < "$EXPECTED_NONCE" 2>/dev/null || true)"
  ver="$(tr -d '[:space:]' < "$VERIFIED_NONCE" 2>/dev/null || true)"
  [[ -n "$exp" && "$exp" == "$ver" && "$exp" == "$NONCE" ]]
}

if [[ "$QS_RC" -eq 0 ]] && verify_unlock_nonce; then
  rm -f "$EXPECTED_NONCE" "$VERIFIED_NONCE" "$STRICT_FILE"
  exit 0
fi

# Locker crashed or exited without verified PAM authentication -> STAY LOCKED via hyprlock fallback!
[[ -f "$AUDIT_PY" ]] && python3 "$AUDIT_PY" --record-event crash_recovery supervisor "qs_rc_${QS_RC}" >/dev/null 2>&1 || true
wait "${RENDER_PID:-}" 2>/dev/null || true
"$LOCK_DIR/scripts/render-hyprlock" >/dev/null 2>&1 || true

while true; do
  if command -v hyprlock >/dev/null 2>&1; then
    set +e
    hyprlock --immediate-render
    HL_RC=$?
    set -e
    if [[ "$HL_RC" -eq 0 ]]; then
      rm -f "$STRICT_FILE" "$EXPECTED_NONCE" "$VERIFIED_NONCE"
      [[ -f "$AUDIT_PY" ]] && python3 "$AUDIT_PY" --on-unlock password >/dev/null 2>&1 || true
      exit 0
    fi
    [[ -f "$AUDIT_PY" ]] && python3 "$AUDIT_PY" --record-event crash_recovery supervisor "hyprlock_rc_${HL_RC}" >/dev/null 2>&1 || true
  fi
  sleep 0.25
done
