#!/usr/bin/env bash
# doctor.sh — Diagnostic health check for Milkyway Shell symlinks, deps, config, and services.

set -uo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CFG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}"

PASS=0
WARN=0
FAIL=0

ok()   { echo "  [PASS] $*"; PASS=$((PASS + 1)); }
warn() { echo "  [WARN] $*"; WARN=$((WARN + 1)); }
fail() { echo "  [FAIL] $*"; FAIL=$((FAIL + 1)); }

echo "=== Milkyway Shell Doctor ==="
echo "Repo:   $REPO_DIR"
echo "Config: $CFG_DIR"
echo

echo "1. Symlinks"
for pair in \
  "waybar:$CFG_DIR/waybar" \
  "eww:$CFG_DIR/eww" \
  "lock:$CFG_DIR/lock" \
  "launcher:$CFG_DIR/launcher" \
  "rofi:$CFG_DIR/rofi" \
  "wlogout:$CFG_DIR/wlogout" \
  "swaync:$CFG_DIR/swaync" \
  "hypr/waybar-eww.conf:$CFG_DIR/hypr/waybar-eww.conf"; do
  src="$REPO_DIR/${pair%%:*}"
  dst="${pair##*:}"
  if [[ -L "$dst" ]]; then
    resolved="$(readlink -f "$dst" || true)"
    expected="$(readlink -f "$src" || true)"
    if [[ "$resolved" == "$expected" ]]; then
      ok "$dst -> $src"
    else
      warn "$dst points to $resolved (expected $expected)"
    fi
  elif [[ -e "$dst" ]]; then
    warn "$dst exists as a real file/dir (not symlinked to repo)"
  else
    fail "$dst is missing"
  fi
done

for unit in "$REPO_DIR"/systemd/user/*.service "$REPO_DIR"/systemd/user/*.target; do
  [[ -e "$unit" ]] || continue
  name="$(basename "$unit")"
  dst="$CFG_DIR/systemd/user/$name"
  if [[ -L "$dst" && "$(readlink -f "$dst" || true)" == "$(readlink -f "$unit" || true)" ]]; then
    ok "systemd unit $name linked"
  else
    fail "systemd unit $name not linked at $dst"
  fi
done

if [[ -f "$CFG_DIR/hypr/hyprland.conf" ]]; then
  if grep -q "waybar-eww.conf" "$CFG_DIR/hypr/hyprland.conf"; then
    ok "hyprland.conf sources waybar-eww.conf"
  else
    warn "hyprland.conf does not source waybar-eww.conf"
  fi
fi
echo

echo "2. Active theme & user config"
if [[ -e "$CFG_DIR/waybar/active-config.jsonc" && -e "$CFG_DIR/waybar/active-style.css" ]]; then
  ok "Waybar active-config.jsonc and active-style.css present"
else
  fail "Waybar active theme links missing (run waybar/switch-theme.sh)"
fi

SHELL_CFG="$CFG_DIR/waybar-shell/config.json"
if [[ -f "$SHELL_CFG" ]]; then
  if python3 -m json.tool "$SHELL_CFG" >/dev/null 2>&1; then
    ok "waybar-shell/config.json is valid JSON"
  else
    fail "waybar-shell/config.json is invalid JSON"
  fi
else
  warn "waybar-shell/config.json not initialized yet (created on first run)"
fi
echo

echo "3. Binaries (core & optional)"
CORE_BINS=(waybar eww hyprlock hypridle rofi jq python3 socat curl pamixer playerctl inotifywait)
for bin in "${CORE_BINS[@]}"; do
  if command -v "$bin" >/dev/null 2>&1; then
    ok "core binary: $bin"
  else
    fail "missing core binary: $bin"
  fi
done

OPT_BINS=(swaync wlogout quickshell cava brightnessctl grim slurp wf-recorder hyprsunset matugen khal wl-copy nmcli bluetoothctl powerprofilesctl pactl)
for bin in "${OPT_BINS[@]}"; do
  if command -v "$bin" >/dev/null 2>&1; then
    ok "optional binary: $bin"
  else
    warn "optional binary not found: $bin"
  fi
done
echo

echo "4. Systemd user services"
if command -v systemctl >/dev/null 2>&1; then
  for unit in "$REPO_DIR"/systemd/user/*.target "$REPO_DIR"/systemd/user/*.service; do
    [[ -e "$unit" ]] || continue
    name="$(basename "$unit")"
    state="$(systemctl --user is-active "$name" 2>/dev/null || true)"
    case "$state" in
      active) ok "$name is active" ;;
      activating|reloading) warn "$name is $state" ;;
      *) warn "$name is ${state:-inactive}" ;;
    esac
  done
else
  warn "systemctl not found"
fi
echo

echo "Summary: $PASS passed, $WARN warnings, $FAIL failed"
[[ "$FAIL" -eq 0 ]]
