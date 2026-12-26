#!/usr/bin/env bash
# lib.sh — Shared config reader and path constants for ~/.config/lock scripts.

LOCK_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/lock"
LOCK_CFG="$LOCK_DIR/config"
LOCK_CACHE="${XDG_CACHE_HOME:-$HOME/.cache}/lock"

# Read a key from ~/.config/lock/config with a fallback default.
lock_cfg_get() {
  local key="$1" default="${2:-}" val=""
  if [[ -f "$LOCK_CFG" ]]; then
    val="$(awk -F'=' -v k="$key" '
      /^[[:space:]]*(#|$)/ { next }
      {
        lhs=$1; gsub(/^[[:space:]]+|[[:space:]]+$/, "", lhs)
        if (lhs == k) {
          sub(/^[^=]*=/, "", $0)
          gsub(/^[[:space:]]+|[[:space:]]+$/, "", $0)
          gsub(/^["'\'']|["'\'']$/, "", $0)
          print $0
          exit
        }
      }
    ' "$LOCK_CFG")"
  fi
  printf '%s' "${val:-$default}"
}

# Set or update key = value inside ~/.config/lock/config cleanly.
lock_cfg_set() {
  local key="$1" val="$2"
  python3 - "$LOCK_CFG" "$key" "$val" <<'PY'
import pathlib, re, sys
p = pathlib.Path(sys.argv[1])
k, v = sys.argv[2], sys.argv[3]
lines = p.read_text(encoding="utf-8").splitlines() if p.exists() else []
pat = re.compile(rf"^\s*{re.escape(k)}\s*=")
replaced = False
for i, ln in enumerate(lines):
    if pat.match(ln):
        lines[i] = f"{k} = {v}"
        replaced = True
        break
if not replaced:
    lines.append(f"{k} = {v}")
p.parent.mkdir(parents=True, exist_ok=True)
p.write_text("\n".join(lines) + "\n", encoding="utf-8")
PY
}

# Resolve active graphical logind session ID when XDG_SESSION_ID is unset.
resolve_graphical_session() {
  if [[ -n "${XDG_SESSION_ID:-}" ]]; then
    printf '%s' "$XDG_SESSION_ID"
    return 0
  fi
  command -v loginctl >/dev/null 2>&1 || return 1
  local uid sid stype sclass sactive
  uid="$(id -u)"
  while read -r sid _suid _suser _sseat _stty; do
    [[ -n "$sid" ]] || continue
    sactive="$(loginctl show-session "$sid" -p Active --value 2>/dev/null || echo no)"
    sclass="$(loginctl show-session "$sid" -p Class --value 2>/dev/null || true)"
    stype="$(loginctl show-session "$sid" -p Type --value 2>/dev/null || true)"
    if [[ "$sclass" == "user" && "$sactive" == "yes" && ( "$stype" == "wayland" || "$stype" == "x11" || "$stype" == "tty" ) ]]; then
      printf '%s' "$sid"
      return 0
    fi
  done < <(loginctl list-sessions --no-legend 2>/dev/null | awk -v u="$uid" '$2 == u { print $1, $2, $3, $4, $6 }')
  return 1
}

# Resolve ImageMagick binary (v7 'magick' or v6 'convert').
resolve_magick() {
  command -v magick 2>/dev/null || command -v convert 2>/dev/null || true
}

# Resolve fd file finder binary ('fd' or Debian/Ubuntu 'fdfind').
resolve_fd() {
  command -v fd 2>/dev/null || command -v fdfind 2>/dev/null || true
}

# Trigger loginctl lock-session safely against the active graphical session.
lock_active_session() {
  local sid
  if sid="$(resolve_graphical_session 2>/dev/null)" && [[ -n "$sid" ]]; then
    loginctl lock-session "$sid" >/dev/null 2>&1 && return 0
  fi
  loginctl lock-session >/dev/null 2>&1
}

# Check whether Strict Privacy mode is active (persistent config or live session lock toggle).
is_strict_privacy() {
  local rfile="${XDG_RUNTIME_DIR:-/tmp/milkyway-lock-$UID}/milkyway-lock/strict-privacy"
  [[ -f "$rfile" ]] && return 0
  [[ "$(lock_cfg_get strict_privacy false)" == "true" ]] && return 0
  return 1
}
