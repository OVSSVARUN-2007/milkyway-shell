#!/usr/bin/env bash
# doctor.sh — Diagnostic health check for Milkyway Shell symlinks, deps, config, and services.

set -uo pipefail

export PATH="$HOME/.local/bin:$HOME/.cargo/bin:$PATH"
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CFG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}"
SHELL_VER="$(cat "$REPO_DIR/VERSION" 2>/dev/null || echo "dev")"
LINT_MODE=0
[[ "${1:-}" == "--lint" || "${1:-}" == "--smoke" ]] && LINT_MODE=1

PASS=0
WARN=0
FAIL=0

ok()   { echo "  [PASS] $*"; PASS=$((PASS + 1)); }
warn() { echo "  [WARN] $*"; WARN=$((WARN + 1)); }
fail() { echo "  [FAIL] $*"; FAIL=$((FAIL + 1)); }

echo "=== Milkyway Shell Doctor (v${SHELL_VER}) ==="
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
  "settings:$CFG_DIR/settings" \
  "wlogout:$CFG_DIR/wlogout" \
  "swaync:$CFG_DIR/swaync" \
  "hypr/waybar-eww.conf:$CFG_DIR/hypr/waybar-eww.conf" \
  "hypr/waybar-eww.conf:$CFG_DIR/hypr/milkyway-shell.conf" \
  "scripts/milkyway:$HOME/.local/bin/milkyway"; do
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

if [[ -L "$CFG_DIR/milkyway-shell" ]]; then
  ok "$CFG_DIR/milkyway-shell -> $(readlink -f "$CFG_DIR/milkyway-shell" || true)"
elif [[ -e "$CFG_DIR/milkyway-shell" ]]; then
  ok "$CFG_DIR/milkyway-shell present"
else
  warn "$CFG_DIR/milkyway-shell alias missing (run ./install.sh)"
fi

if [[ -f "$CFG_DIR/hypr/hyprland.lua" ]]; then
  if grep -q "start-shell\.sh" "$CFG_DIR/hypr/hyprland.lua"; then
    ok "hyprland.lua launches start-shell.sh"
  else
    warn "hyprland.lua does not launch start-shell.sh"
  fi
  if grep -qE "lock\.sh|loginctl lock-session|milkyway lock" "$CFG_DIR/hypr/hyprland.lua"; then
    ok "hyprland.lua configures a lock keybinding"
  else
    warn "hyprland.lua missing lock keybinding"
  fi
elif [[ -f "$CFG_DIR/hypr/hyprland.conf" ]]; then
  if grep -qE "waybar-eww\.conf|milkyway-shell\.conf" "$CFG_DIR/hypr/hyprland.conf"; then
    ok "hyprland.conf sources Milkyway Shell config"
  else
    warn "hyprland.conf does not source waybar-eww.conf or milkyway-shell.conf"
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
if command -v eww >/dev/null 2>&1; then
  eww_real="$(readlink -f "$(command -v eww)" 2>/dev/null || command -v eww)"
  eww_ldd="$(ldd "$eww_real" 2>/dev/null || true)"
  if [[ "$(basename "$eww_real")" == *x11* ]] || [[ "${eww_ldd,,}" != *"gtk-layer-shell"* ]]; then
    warn "eww ($eww_real) is X11-only; run ./install-deps.sh to install Wayland eww into ~/.local/bin/eww"
  else
    ok "eww built with Wayland layer-shell support"
  fi
fi
if command -v magick >/dev/null 2>&1 || command -v convert >/dev/null 2>&1; then
  ok "optional binary: imagemagick ($(command -v magick 2>/dev/null || command -v convert 2>/dev/null))"
else
  warn "optional binary not found: imagemagick (magick/convert)"
fi
if command -v fd >/dev/null 2>&1 || command -v fdfind >/dev/null 2>&1; then
  ok "optional binary: fd ($(command -v fd 2>/dev/null || command -v fdfind 2>/dev/null))"
else
  warn "optional binary not found: fd/fdfind"
fi
if command -v awww >/dev/null 2>&1 || command -v swww >/dev/null 2>&1 || command -v hyprpaper >/dev/null 2>&1 || command -v swaybg >/dev/null 2>&1; then
  ok "wallpaper backend installed (awww/swww/hyprpaper/swaybg)"
else
  warn "no wallpaper backend found (install swww, hyprpaper, awww, or swaybg)"
fi
font_fams="$(fc-list : family 2>/dev/null || true)"
if [[ "${font_fams,,}" == *"jetbrainsmono nerd font"* ]]; then
  ok "font: JetBrainsMono Nerd Font installed"
else
  warn "JetBrainsMono Nerd Font not found (run ./install-deps.sh --fonts-only)"
fi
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
      *)
        if [[ "$name" == "waybar-launcher.service" ]] && ! command -v qs >/dev/null 2>&1; then
          ok "$name skipped (optional quickshell not installed)"
        else
          warn "$name is ${state:-inactive}"
        fi
        ;;
    esac
  done
else
  warn "systemctl not found"
fi
echo

if [[ "$LINT_MODE" -eq 1 ]]; then
  echo "5. Static Lint & Smoke Checks (--lint)"
  sh_bad=0
  while IFS= read -r -d '' sf; do
    if ! bash -n "$sf" 2>/dev/null; then
      fail "bash syntax error in $sf"
      sh_bad=$((sh_bad + 1))
    fi
  done < <(find "$REPO_DIR" -maxdepth 4 -type f \( -name '*.sh' -o -path "$REPO_DIR/scripts/milkyway" -o -path "$REPO_DIR/lock/scripts/*" \) -print0)
  [[ "$sh_bad" -eq 0 ]] && ok "All repo .sh scripts pass bash -n"

  if python3 -B - "$REPO_DIR" <<'PY'; then
import json, pathlib, py_compile, re, sys, tempfile
root = pathlib.Path(sys.argv[1])
for p in sorted(root.rglob("*.py")):
    if ".git" in p.parts:
        continue
    with tempfile.NamedTemporaryFile(suffix=".pyc") as tmp:
        py_compile.compile(str(p), cfile=tmp.name, doraise=True)
for jp in sorted(root.rglob("*.json*")):
    if ".git" in jp.parts:
        continue
    raw = jp.read_text(encoding="utf-8")
    if jp.suffix == ".jsonc":
        raw = re.sub(r"//.*", "", raw)
        raw = re.sub(r"/\*.*?\*/", "", raw, flags=re.S)
    json.loads(raw)
PY
    ok "All repo .py files compile and .json/.jsonc configs parse cleanly"
  else
    fail "Python compile or JSON/JSONC lint failed"
  fi
  echo
fi

echo "Summary: $PASS passed, $WARN warnings, $FAIL failed"
[[ "$FAIL" -eq 0 ]]
