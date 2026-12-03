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
