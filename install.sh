#!/usr/bin/env bash
# install.sh — One-command installer for Milkyway Shell (Waybar + Eww + Quickshell + Rofi + Lockscreen + systemd units).

set -euo pipefail

export PATH="$HOME/.local/bin:$HOME/.cargo/bin:$PATH"
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CFG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}"
TS="$(date +%Y%m%d-%H%M%S)"
WITH_DEPS=0
NO_DEPS=0
MODE="install"
ARCHIVE_PATH=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --with-deps) WITH_DEPS=1; shift ;;
    --no-deps) NO_DEPS=1; shift ;;
    --version)
      cat "$REPO_DIR/VERSION" 2>/dev/null || echo "6.1.0"
      exit 0
      ;;
    --export)
      MODE="export"
      if [[ $# -gt 1 && "${2:-}" != --* ]]; then
        ARCHIVE_PATH="$2"
        shift 2
      else
        shift
      fi
      ;;
    --import)
      MODE="import"
      ARCHIVE_PATH="${2:-}"
      shift $(( $# > 1 ? 2 : 1 ))
      ;;
    -h|--help)
      cat <<EOF
Usage: ./install.sh [--with-deps | --no-deps | --export [file.tar.gz] | --import <file.tar.gz> | --version]

Options:
  --with-deps           Install system dependencies, wallpaper backend & Nerd Font first
  --no-deps             Skip automatic prompt/install of missing dependencies
  --export [PATH]       Export Milkyway Shell config, tasks, notes, theme & ~/.face snapshot
  --import <PATH>       Restore an exported snapshot tarball and reload shell theme
  --version             Print installed Milkyway Shell version
EOF
      exit 0
      ;;
    *) shift ;;
  esac
done

STATE_CACHE="${XDG_CACHE_HOME:-$HOME/.cache}/waybar-shell"
DATA_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/waybar-shell"

if [[ "$MODE" == "export" ]]; then
  OUT_DIR="$HOME/Milkyway-Shell-Backups"
  mkdir -p "$OUT_DIR"
  DEST="${ARCHIVE_PATH:-$OUT_DIR/milkyway-backup-${TS}.tar.gz}"
  TMP_STAGE="$(mktemp -d)"
  trap 'rm -rf "$TMP_STAGE"' EXIT
  mkdir -p "$TMP_STAGE/config/waybar-shell" "$TMP_STAGE/cache/waybar-shell" "$TMP_STAGE/data/waybar-shell"
  [[ -f "$CFG_DIR/waybar-shell/config.json" ]] && cp -f "$CFG_DIR/waybar-shell/config.json" "$TMP_STAGE/config/waybar-shell/"
  for f in theme palette popup-style wallpaper-mode wallpaper-path tasks.json local-events.json; do
    [[ -f "$STATE_CACHE/$f" ]] && cp -f "$STATE_CACHE/$f" "$TMP_STAGE/cache/waybar-shell/"
  done
  for f in notes.json bookmarks.json; do
    [[ -f "$DATA_DIR/$f" ]] && cp -f "$DATA_DIR/$f" "$TMP_STAGE/data/waybar-shell/"
  done
  [[ -f "$HOME/.face" ]] && cp -Lf "$HOME/.face" "$TMP_STAGE/face.png"
  [[ -f "$REPO_DIR/VERSION" ]] && cp -f "$REPO_DIR/VERSION" "$TMP_STAGE/VERSION"
  tar -czf "$DEST" -C "$TMP_STAGE" .
  echo "Snapshot exported -> $DEST"
  exit 0
fi

if [[ "$MODE" == "import" ]]; then
  if [[ -z "$ARCHIVE_PATH" || ! -f "$ARCHIVE_PATH" ]]; then
    echo "Usage: ./install.sh --import <snapshot.tar.gz>" >&2
    exit 1
  fi
  TMP_STAGE="$(mktemp -d)"
  trap 'rm -rf "$TMP_STAGE"' EXIT
  tar -xzf "$ARCHIVE_PATH" -C "$TMP_STAGE"
  mkdir -p "$CFG_DIR/waybar-shell" "$STATE_CACHE" "$DATA_DIR"
  [[ -f "$TMP_STAGE/config/waybar-shell/config.json" ]] && cp -f "$TMP_STAGE/config/waybar-shell/config.json" "$CFG_DIR/waybar-shell/"
  [[ -d "$TMP_STAGE/cache/waybar-shell" ]] && cp -rf "$TMP_STAGE/cache/waybar-shell/." "$STATE_CACHE/"
  [[ -d "$TMP_STAGE/data/waybar-shell" ]] && cp -rf "$TMP_STAGE/data/waybar-shell/." "$DATA_DIR/"
  [[ -f "$TMP_STAGE/face.png" ]] && cp -f "$TMP_STAGE/face.png" "$HOME/.face"
  [[ -x "$CFG_DIR/waybar/scripts/generate-colors.sh" ]] && "$CFG_DIR/waybar/scripts/generate-colors.sh" >/dev/null 2>&1 || true
  [[ -x "$CFG_DIR/lock/scripts/apply-config.sh" ]] && "$CFG_DIR/lock/scripts/apply-config.sh" >/dev/null 2>&1 || true
  echo "Snapshot imported cleanly from $ARCHIVE_PATH"
  exit 0
fi

if [[ "$WITH_DEPS" -eq 1 ]]; then
  "$REPO_DIR/install-deps.sh"
elif [[ "$NO_DEPS" -eq 0 ]]; then
  MISSING_CRITICAL=0
  for dep_bin in waybar eww rofi jq hyprlock hypridle; do
    command -v "$dep_bin" >/dev/null 2>&1 || MISSING_CRITICAL=1
  done
  if command -v eww >/dev/null 2>&1; then
    _eww_real="$(readlink -f "$(command -v eww)" 2>/dev/null || command -v eww)"
    _eww_ldd="$(ldd "$_eww_real" 2>/dev/null || true)"
    if [[ "$(basename "$_eww_real")" == *x11* ]] || [[ "${_eww_ldd,,}" != *"gtk-layer-shell"* ]]; then
      MISSING_CRITICAL=1
    fi
  fi
  if ! command -v awww >/dev/null 2>&1 && ! command -v swww >/dev/null 2>&1 && ! command -v hyprpaper >/dev/null 2>&1 && ! command -v swaybg >/dev/null 2>&1; then
    MISSING_CRITICAL=1
  fi
  if [[ "$MISSING_CRITICAL" -eq 1 ]]; then
    if [[ -t 0 ]]; then
      printf 'Some Milkyway Shell dependencies (waybar/eww/wallpaper/etc.) are missing. Install now via ./install-deps.sh? [Y/n] '
      read -r REPLY || REPLY="y"
      if [[ -z "$REPLY" || "${REPLY,,}" == y* ]]; then
        "$REPO_DIR/install-deps.sh"
      fi
    else
      echo "Note: Missing dependencies detected. Run ./install-deps.sh (or ./install.sh --with-deps) to install them."
    fi
  fi
  "$REPO_DIR/install-deps.sh" --fonts-only >/dev/null 2>&1 || true
fi

backup_if_real() {
  local target="$1"
  if [[ -e "$target" && ! -L "$target" ]]; then
    mv "$target" "${target}.bak-${TS}"
    echo "Backed up existing $target -> ${target}.bak-${TS}"
  fi
}

mkdir -p "$CFG_DIR/hypr" "$CFG_DIR/systemd/user" "$HOME/.local/bin"

ln -sfn "$REPO_DIR/scripts/milkyway" "$HOME/.local/bin/milkyway"
ln -sfn "$REPO_DIR/hypr/waybar-eww.conf" "$CFG_DIR/hypr/milkyway-shell.conf"

for pair in \
  "waybar:$CFG_DIR/waybar" \
  "eww:$CFG_DIR/eww" \
  "lock:$CFG_DIR/lock" \
  "launcher:$CFG_DIR/launcher" \
  "rofi:$CFG_DIR/rofi" \
  "settings:$CFG_DIR/settings" \
  "ui/quickshell/dock:$CFG_DIR/dock" \
  "wlogout:$CFG_DIR/wlogout" \
  "swaync:$CFG_DIR/swaync" \
  "hypr/waybar-eww.conf:$CFG_DIR/hypr/waybar-eww.conf"; do
  src="$REPO_DIR/${pair%%:*}"
  dst="${pair##*:}"
  backup_if_real "$dst"
  ln -sfn "$src" "$dst"
done

for unit in "$REPO_DIR"/systemd/user/*.service "$REPO_DIR"/systemd/user/*.target; do
  [[ -e "$unit" ]] || continue
  ln -sfn "$unit" "$CFG_DIR/systemd/user/$(basename "$unit")"
done

# Build optional Rust core daemon (`milkywayd`) when Cargo is available
if command -v cargo >/dev/null 2>&1 && cargo --version >/dev/null 2>&1 && [[ -f "$REPO_DIR/core/Cargo.toml" ]]; then
  echo "Building Rust core daemon (milkywayd)..."
  cargo build --manifest-path "$REPO_DIR/core/Cargo.toml" --release --bin milkywayd >/dev/null 2>&1 || true
fi

# Install desktop entry & scalable icon so Milkyway Settings appears with its logo in App Launchers
mkdir -p "$DATA_DIR/../applications" "$DATA_DIR/../icons/hicolor/scalable/apps"
if [[ -f "$REPO_DIR/assets/icons/milkyway-settings.svg" ]]; then
  ln -sfn "$REPO_DIR/assets/icons/milkyway-settings.svg" "$DATA_DIR/../icons/hicolor/scalable/apps/milkyway-settings.svg"
  command -v gtk-update-icon-cache >/dev/null 2>&1 && gtk-update-icon-cache -f -t "$DATA_DIR/../icons/hicolor" >/dev/null 2>&1 || true
fi
if [[ -f "$REPO_DIR/assets/desktop/milkyway-settings.desktop" ]]; then
  ln -sfn "$REPO_DIR/assets/desktop/milkyway-settings.desktop" "$DATA_DIR/../applications/milkyway-settings.desktop"
  command -v update-desktop-database >/dev/null 2>&1 && update-desktop-database "$DATA_DIR/../applications" >/dev/null 2>&1 || true
fi

# Install git post-merge hook so every `git pull` automatically runs security checks
if [[ -d "$REPO_DIR/.git/hooks" && -x "$REPO_DIR/scripts/hooks/post-merge" ]]; then
  ln -sfn "$REPO_DIR/scripts/hooks/post-merge" "$REPO_DIR/.git/hooks/post-merge"
fi

# Run security audit cleanly during installation
[[ -x "$REPO_DIR/scripts/security-check.sh" ]] && "$REPO_DIR/scripts/security-check.sh" --quiet || true

# Ensure default config.json exists without overwriting user customizations
python3 "$REPO_DIR/eww/scripts/shell-config.py" >/dev/null 2>&1 || true
if [[ ! -e "$CFG_DIR/milkyway-shell" ]]; then
  ln -sfn "$CFG_DIR/waybar-shell" "$CFG_DIR/milkyway-shell"
fi

# Apply bundled default Milkyway wallpaper if user hasn't set one yet (or re-apply on install when missing backend)
STATE_CACHE="${XDG_CACHE_HOME:-$HOME/.cache}/waybar-shell"
if [[ ! -f "$STATE_CACHE/wallpaper-path" ]] && [[ -x "$CFG_DIR/waybar/scripts/set-wallpaper.sh" ]]; then
  "$CFG_DIR/waybar/scripts/set-wallpaper.sh" "$REPO_DIR/assets/wallpapers/milkyway-default.jpg" >/dev/null 2>&1 || true
fi

# Apply default theme and lockscreen configuration if active files are missing
if [[ ! -L "$CFG_DIR/waybar/active-config.jsonc" ]]; then
  "$CFG_DIR/waybar/switch-theme.sh" meridian --palette minimal-dark --popup-style minimal --fixed >/dev/null 2>&1 || true
else
  "$CFG_DIR/waybar/scripts/generate-colors.sh" >/dev/null 2>&1 || true
fi
[[ -x "$CFG_DIR/lock/scripts/apply-config.sh" ]] && "$CFG_DIR/lock/scripts/apply-config.sh" >/dev/null 2>&1 || true

# On Debian/Ubuntu where fd is packaged as fdfind, expose fd in ~/.local/bin if missing
if command -v fdfind >/dev/null 2>&1 && ! command -v fd >/dev/null 2>&1; then
  ln -sfn "$(command -v fdfind)" "$HOME/.local/bin/fd"
fi
# Some distros package Quickshell only as `quickshell` or only as `qs`; expose both in ~/.local/bin
if command -v quickshell >/dev/null 2>&1 && ! command -v qs >/dev/null 2>&1; then
  ln -sfn "$(command -v quickshell)" "$HOME/.local/bin/qs"
elif command -v qs >/dev/null 2>&1 && ! command -v quickshell >/dev/null 2>&1; then
  ln -sfn "$(command -v qs)" "$HOME/.local/bin/quickshell"
fi

# Auto-wire Hyprland (hyprland.lua or hyprland.conf) with Milkyway Shell autostart, shortcuts & glass rules
HYPR_CONF="$CFG_DIR/hypr/hyprland.conf"
HYPR_LUA="$CFG_DIR/hypr/hyprland.lua"
if [[ -f "$HYPR_LUA" ]]; then
  LUA_BAK_DONE=0
  backup_lua_once() {
    if [[ "$LUA_BAK_DONE" -eq 0 ]]; then
      cp -a "$HYPR_LUA" "${HYPR_LUA}.bak-${TS}"
      LUA_BAK_DONE=1
    fi
  }

  # Point Hyprland's $menu / local menu to Milkyway launcher so SUPER+R opens Milkyway Launcher
  if grep -Eq '^[[:space:]]*local[[:space:]]+menu[[:space:]]*=' "$HYPR_LUA" && ! grep -q 'waybar/scripts/launcher\.sh' "$HYPR_LUA"; then
    backup_lua_once
    sed -i -E 's|^([[:space:]]*local[[:space:]]+menu[[:space:]]*=).*|\1 "~/.config/waybar/scripts/launcher.sh"|' "$HYPR_LUA"
    echo "Updated launcher menu in $HYPR_LUA -> ~/.config/waybar/scripts/launcher.sh"
  fi

  if ! grep -q "start-shell\.sh" "$HYPR_LUA"; then
    backup_lua_once
    cat >> "$HYPR_LUA" <<'LUA_EOF'

-- Milkyway Shell autostart
hl.on("hyprland.start", function ()
  hl.exec_cmd("~/.config/waybar/scripts/start-shell.sh")
end)
LUA_EOF
    echo "Added start-shell.sh autostart to $HYPR_LUA"
  fi

  if ! grep -qE "lock\.sh|loginctl lock-session|milkyway lock" "$HYPR_LUA"; then
    backup_lua_once
    cat >> "$HYPR_LUA" <<'LUA_EOF'

-- Milkyway Shell lockscreen shortcuts
hl.bind("SUPER + L", hl.dsp.exec_cmd("~/.config/lock/lock.sh"))
hl.bind("SUPER + SHIFT + L", hl.dsp.exec_cmd("~/.config/lock/lock.sh --lock-suspend"), { locked = true })
LUA_EOF
    echo "Added SUPER+L lockscreen shortcuts to $HYPR_LUA"
  fi

  if ! grep -q 'popup-toggle\.sh --escape' "$HYPR_LUA"; then
    backup_lua_once
    cat >> "$HYPR_LUA" <<'LUA_EOF'

-- Milkyway Shell popups & shortcuts
hl.bind("Escape", hl.dsp.exec_cmd("~/.config/eww/scripts/popup-toggle.sh --escape"), { non_consuming = true })
hl.bind("SUPER + SHIFT + V", hl.dsp.exec_cmd("~/.config/eww/scripts/popup-toggle.sh clipboard"))
hl.bind("SUPER + SHIFT + C", hl.dsp.exec_cmd("~/.config/eww/scripts/popup-toggle.sh capture"))
hl.bind("SUPER + ALT + K", hl.dsp.exec_cmd("~/.config/eww/scripts/popup-toggle.sh settings"))
hl.bind("Print", hl.dsp.exec_cmd("~/.config/eww/scripts/capture.sh --shot-screen"))
hl.bind("SHIFT + Print", hl.dsp.exec_cmd("~/.config/eww/scripts/capture.sh --shot-region"))
hl.bind("CTRL + Print", hl.dsp.exec_cmd("~/.config/eww/scripts/capture.sh --shot-window"))
LUA_EOF
    echo "Added Milkyway Shell popup shortcuts to $HYPR_LUA"
  fi

  if ! grep -q 'waybar-eww-glass' "$HYPR_LUA"; then
    backup_lua_once
    cat >> "$HYPR_LUA" <<'LUA_EOF'

-- Milkyway Shell glass layer rules
hl.layer_rule({
  name         = "waybar-eww-glass",
  match        = { namespace = "^(waybar|eww-popup|eww-island|quickshell-launcher|rofi)$" },
  blur         = true,
  blur_popups  = true,
  ignore_alpha = 0.08,
})
LUA_EOF
    echo "Added Milkyway glass layer rules to $HYPR_LUA"
  fi
elif [[ -f "$HYPR_CONF" ]]; then
  if grep -Eq '^[[:space:]]*\$menu[[:space:]]*=' "$HYPR_CONF" && ! grep -q 'waybar/scripts/launcher\.sh' "$HYPR_CONF"; then
    cp -a "$HYPR_CONF" "${HYPR_CONF}.bak-${TS}"
    sed -i -E 's|^([[:space:]]*\$menu[[:space:]]*=).*|\1 ~/.config/waybar/scripts/launcher.sh|' "$HYPR_CONF"
    echo "Updated \$menu in $HYPR_CONF -> ~/.config/waybar/scripts/launcher.sh"
  elif ! grep -Eq ',\s*[rR]\s*,' "$HYPR_CONF"; then
    cp -a "$HYPR_CONF" "${HYPR_CONF}.bak-${TS}"
    printf '\nbind = SUPER, R, exec, ~/.config/waybar/scripts/launcher.sh\n' >> "$HYPR_CONF"
  fi
  if ! grep -qE "waybar-eww\.conf|milkyway-shell\.conf" "$HYPR_CONF"; then
    [[ -f "${HYPR_CONF}.bak-${TS}" ]] || cp -a "$HYPR_CONF" "${HYPR_CONF}.bak-${TS}"
    printf '\n# Milkyway Shell\nsource = ~/.config/hypr/waybar-eww.conf\n' >> "$HYPR_CONF"
    echo "Added source = ~/.config/hypr/waybar-eww.conf to $HYPR_CONF"
  fi
else
  cat > "$HYPR_CONF" <<'CONF_EOF'
# Minimal Hyprland configuration for Milkyway Shell
source = ~/.config/hypr/waybar-eww.conf
bind = SUPER, R, exec, ~/.config/waybar/scripts/launcher.sh
CONF_EOF
  echo "Created starter $HYPR_CONF sourcing Milkyway Shell"
fi

if command -v systemctl >/dev/null 2>&1 && systemctl --user status >/dev/null 2>&1; then
  systemctl --user import-environment PATH WAYLAND_DISPLAY XDG_CURRENT_DESKTOP HYPRLAND_INSTANCE_SIGNATURE >/dev/null 2>&1 || true
  systemctl --user daemon-reload >/dev/null 2>&1 || true
  systemctl --user enable --now waybar-shell.target >/dev/null 2>&1 || true
else
  echo "Note: systemd user session not active (e.g. Void/Alpine/OpenRC). Ensure ~/.config/waybar/scripts/start-shell.sh starts with Hyprland."
fi

# Apply wallpaper, reload Hyprland bindings, and restart/start shell immediately inside live Hyprland
if [[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]]; then
  command -v fc-cache >/dev/null 2>&1 && fc-cache -f >/dev/null 2>&1 || true
  command -v hyprctl >/dev/null 2>&1 && hyprctl reload >/dev/null 2>&1 || true
  WP_CUR="$REPO_DIR/assets/wallpapers/milkyway-default.jpg"
  [[ -f "$STATE_CACHE/wallpaper-path" ]] && WP_CUR="$(<"$STATE_CACHE/wallpaper-path")"
  [[ -x "$CFG_DIR/waybar/scripts/set-wallpaper.sh" && -f "$WP_CUR" ]] && "$CFG_DIR/waybar/scripts/set-wallpaper.sh" "$WP_CUR" >/dev/null 2>&1 || true
  if command -v systemctl >/dev/null 2>&1 && systemctl --user status >/dev/null 2>&1; then
    systemctl --user restart milkyway-daemon.service eww-daemon.service waybar-shell.service waybar-hypr-ipc.service waybar-launcher.service waybar-dock.service waybar-clock.service waybar-media.service waybar-notif-watcher.service >/dev/null 2>&1 || true
  fi
  [[ -x "$CFG_DIR/waybar/scripts/start-shell.sh" ]] && "$CFG_DIR/waybar/scripts/start-shell.sh" >/dev/null 2>&1 || true
fi

DISTRO_MSG=""
[[ -x "$CFG_DIR/waybar/scripts/distro-logo.sh" ]] && DISTRO_MSG="$("$CFG_DIR/waybar/scripts/distro-logo.sh" --info 2>/dev/null || true)"
echo "Milkyway Shell installed cleanly.${DISTRO_MSG:+ ($DISTRO_MSG)}"
