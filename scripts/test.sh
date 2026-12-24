#!/usr/bin/env bash
# test.sh — Automated non-destructive verification suite for Milkyway Shell.

set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PASS=0
FAIL=0

check() {
  local label="$1"
  shift
  if "$@" >/dev/null 2>&1; then
    printf '  [PASS] %s\n' "$label"
    PASS=$((PASS + 1))
  else
    printf '  [FAIL] %s\n' "$label" >&2
    FAIL=$((FAIL + 1))
  fi
}

check_json() {
  local label="$1"
  shift
  local out
  if out="$("$@" 2>/dev/null)" && [[ -n "$out" ]] && jq -e . >/dev/null 2>&1 <<<"$out"; then
    printf '  [PASS] %s\n' "$label"
    PASS=$((PASS + 1))
  else
    printf '  [FAIL] %s\n' "$label" >&2
    FAIL=$((FAIL + 1))
  fi
}

echo "=== Milkyway Shell v$(cat "$REPO_DIR/VERSION") Test Suite ==="

# 1. Isolated schema migration & rollback test (v601 -> v700)
TMP_CFG="$(mktemp -d)"
trap 'rm -rf "$TMP_CFG"' EXIT
mkdir -p "$TMP_CFG/cfg/waybar-shell" "$TMP_CFG/cfg/lock" "$TMP_CFG/cache/waybar-shell" "$TMP_CFG/data"
cat > "$TMP_CFG/cfg/waybar-shell/config.json" <<'EOF'
{
  "schema_version": 601,
  "weather": { "city": "Hyderabad" },
  "pomodoro": { "focus_min": 40 }
}
EOF
cat > "$TMP_CFG/cfg/lock/config" <<'EOF'
clock_style = ring
blur_level = deep
EOF

MIG_OK=0
if XDG_CONFIG_HOME="$TMP_CFG/cfg" XDG_CACHE_HOME="$TMP_CFG/cache" python3 "$REPO_DIR/eww/scripts/shell-config.py" >/dev/null 2>&1; then
  if jq -e '.schema_version == 700 and .weather.city == "Hyderabad" and .pomodoro.focus_min == 40 and .pomodoro.auto_dnd == false and .idle.inhibit_on_fullscreen == true and .idle.inhibit_on_media == true and .lock.clock_style == "ring" and .lock.blur_level == "deep" and .dock.enabled == false' \
    "$TMP_CFG/cfg/waybar-shell/config.json" >/dev/null 2>&1 \
    && XDG_CONFIG_HOME="$TMP_CFG/cfg" XDG_CACHE_HOME="$TMP_CFG/cache" python3 "$REPO_DIR/eww/scripts/shell-config.py" --validate >/dev/null 2>&1 \
    && compgen -G "$TMP_CFG/cfg/waybar-shell/backups/pre-v700-from-v601-*" >/dev/null; then
    MIG_OK=1
  fi
fi
if [[ "$MIG_OK" -eq 1 ]]; then
  printf '  [PASS] schema migration v601 -> v700 preserves user values, lock config & creates backup\n'
  PASS=$((PASS + 1))
else
  printf '  [FAIL] schema migration v601 -> v700\n' >&2
  FAIL=$((FAIL + 1))
fi

# 1b. Rollback test
if XDG_CONFIG_HOME="$TMP_CFG/cfg" XDG_CACHE_HOME="$TMP_CFG/cache" python3 "$REPO_DIR/eww/scripts/shell-config.py" --rollback >/dev/null 2>&1 \
  && jq -e '.schema_version == 601 and .weather.city == "Hyderabad"' "$TMP_CFG/cfg/waybar-shell/config.json" >/dev/null 2>&1; then
  printf '  [PASS] schema migration rollback restores previous config cleanly\n'
  PASS=$((PASS + 1))
else
  printf '  [FAIL] schema migration rollback\n' >&2
  FAIL=$((FAIL + 1))
fi

# 1c. Isolated milkywayd Unix socket event bus test
BUS_SOCK="$TMP_CFG/test-bus.sock"
MILKYWAY_BUS_SOCK="$BUS_SOCK" XDG_CONFIG_HOME="$TMP_CFG/cfg" XDG_CACHE_HOME="$TMP_CFG/cache" python3 "$REPO_DIR/scripts/milkywayd.py" --serve >/dev/null 2>&1 &
BUS_PID=$!
sleep 0.35
BUS_OK=0
if MILKYWAY_BUS_SOCK="$BUS_SOCK" python3 "$REPO_DIR/scripts/milkywayd.py" --ping >/dev/null 2>&1 \
  && MILKYWAY_BUS_SOCK="$BUS_SOCK" python3 "$REPO_DIR/scripts/milkywayd.py" --pub style '{"ui_style":"oled"}' >/dev/null 2>&1 \
  && MILKYWAY_BUS_SOCK="$BUS_SOCK" python3 "$REPO_DIR/scripts/milkywayd.py" --get style | jq -e '.ui_style == "oled"' >/dev/null 2>&1; then
  BUS_OK=1
fi
kill "$BUS_PID" >/dev/null 2>&1 || true
wait "$BUS_PID" 2>/dev/null || true
if [[ "$BUS_OK" -eq 1 ]]; then
  printf '  [PASS] milkywayd Unix socket event bus ping/publish/get\n'
  PASS=$((PASS + 1))
else
  printf '  [FAIL] milkywayd Unix socket event bus\n' >&2
  FAIL=$((FAIL + 1))
fi

# 1d. Isolated snapshot create/list/restore test
SNAP_OK=0
if XDG_CONFIG_HOME="$TMP_CFG/cfg" XDG_CACHE_HOME="$TMP_CFG/cache" XDG_DATA_HOME="$TMP_CFG/data" python3 "$REPO_DIR/scripts/snapshot.py" create ci-test >/dev/null 2>&1; then
  printf '{"schema_version":700,"weather":{"city":"Mars"}}\n' > "$TMP_CFG/cfg/waybar-shell/config.json"
  if XDG_CONFIG_HOME="$TMP_CFG/cfg" XDG_CACHE_HOME="$TMP_CFG/cache" XDG_DATA_HOME="$TMP_CFG/data" python3 "$REPO_DIR/scripts/snapshot.py" list --json | jq -e 'length >= 1' >/dev/null 2>&1 \
    && XDG_CONFIG_HOME="$TMP_CFG/cfg" XDG_CACHE_HOME="$TMP_CFG/cache" XDG_DATA_HOME="$TMP_CFG/data" python3 "$REPO_DIR/scripts/snapshot.py" restore latest >/dev/null 2>&1 \
    && jq -e '.weather.city == "Hyderabad"' "$TMP_CFG/cfg/waybar-shell/config.json" >/dev/null 2>&1; then
    SNAP_OK=1
  fi
fi
if [[ "$SNAP_OK" -eq 1 ]]; then
  printf '  [PASS] snapshot create/list/restore preserves integrity & config\n'
  PASS=$((PASS + 1))
else
  printf '  [FAIL] snapshot create/list/restore\n' >&2
  FAIL=$((FAIL + 1))
fi

# 1e. Style Engine 28-style registry & token emission test
STYLE_OK=0
if python3 "$REPO_DIR/scripts/style-engine.py" --list --json | jq -e 'length == 28' >/dev/null 2>&1 \
  && python3 "$REPO_DIR/scripts/style-engine.py" --validate cyberpunk | jq -e '.valid == true and .resolved == "cyberpunk"' >/dev/null 2>&1 \
  && ! python3 "$REPO_DIR/scripts/style-engine.py" --validate nonexistent_style >/dev/null 2>&1 \
  && python3 "$REPO_DIR/scripts/style-engine.py" --auto-pair cyberpunk-neon | grep -qx "cyberpunk" \
  && XDG_CONFIG_HOME="$TMP_CFG/cfg" XDG_CACHE_HOME="$TMP_CFG/cache" bash -c '
       mkdir -p "$XDG_CONFIG_HOME/waybar" "$XDG_CONFIG_HOME/eww" "$XDG_CONFIG_HOME/swaync" "$XDG_CONFIG_HOME/rofi/themes" "$XDG_CONFIG_HOME/wlogout" "$XDG_CONFIG_HOME/lock"
       cp "'"$REPO_DIR"'/waybar/colors.css" "$XDG_CONFIG_HOME/waybar/colors.css" 2>/dev/null || : > "$XDG_CONFIG_HOME/waybar/colors.css"
       for id in glass liquid minimal neumorphic cyberpunk oled material tui skeuomorphic bauhaus y2k swiss vaporwave brutalist claymorphism synthwave editorial biophilic pixel-art monochrome art-deco retro-desktop holographic japanese-zen tactical-hud constructivist crt-terminal parametric; do
         python3 "'"$REPO_DIR"'/scripts/style-engine.py" --emit "$id" >/dev/null
         grep -q "ui-style-id: \"$id\"" "$XDG_CONFIG_HOME/eww/style-tokens.scss"
         jq -e --arg s "$id" ".id == \$s" "$XDG_CONFIG_HOME/lock/style-tokens.json" >/dev/null
       done
     '; then
  STYLE_OK=1
fi
if [[ "$STYLE_OK" -eq 1 ]]; then
  printf '  [PASS] style-engine emits valid multi-target tokens for all 28 UI styles\n'
  PASS=$((PASS + 1))
else
  printf '  [FAIL] style-engine 28-style test\n' >&2
  FAIL=$((FAIL + 1))
fi

# 2. CLI smoke checks
check "milkyway --version" "$REPO_DIR/scripts/milkyway" --version
check "milkyway status" "$REPO_DIR/scripts/milkyway" status
check "milkyway theme --list" "$REPO_DIR/scripts/milkyway" theme --list
check "install.sh --version" "$REPO_DIR/install.sh" --version

# 3. JSON output contracts
check_json "sysperf --bar-cpu JSON" "$REPO_DIR/eww/scripts/sysperf.sh" --bar-cpu
check_json "sysperf --bar-ram JSON" "$REPO_DIR/eww/scripts/sysperf.sh" --bar-ram
check_json "updates --bar JSON" "$REPO_DIR/eww/scripts/updates.sh" --bar
check_json "lock sys-status JSON" "$REPO_DIR/lock/scripts/sys-status"
check_json "lock battery JSON" "$REPO_DIR/lock/scripts/battery"
check_json "lock weather JSON" "$REPO_DIR/lock/scripts/weather"
check_json "lock quick-ctl JSON" "$REPO_DIR/lock/scripts/quick-ctl" --status
check_json "privacy --status-json" "$REPO_DIR/eww/scripts/privacy.sh" --status-json
check_json "distro-logo --bar JSON" "$REPO_DIR/waybar/scripts/distro-logo.sh" --bar
check_json "settings-backend --dump JSON" python3 "$REPO_DIR/settings/settings-backend.py" --dump
check "bundled wallpapers (9 cosmic presets)" bash -c "out=\$(python3 '$REPO_DIR/settings/settings-backend.py' --dump); jq -e '([.wallpapers[] | select(.bundled)] | length) == 9' <<<\"\$out\" >/dev/null"
check "distro-logo multi-distro detection" bash -c "
  set -e
  td=\$(mktemp -d)
  trap 'rm -rf \"\$td\"' EXIT
  for spec in \
    'arch|rolling|Arch Linux|distro-arch' \
    'fedora|41|Fedora Linux 41|distro-fedora' \
    'bazzite|41|Bazzite 41|distro-fedora' \
    'debian|12|Debian GNU/Linux 12|distro-debian' \
    'gentoo|2.17|Gentoo Linux|distro-gentoo' \
    'omarchy|1.8.0|Omarchy 1.8.0|distro-omarchy' \
    'ubuntu|24.04|Ubuntu 24.04 LTS|distro-ubuntu' \
    'nixos|24.11|NixOS 24.11|distro-nixos'; do
    IFS='|' read -r id ver pretty cls <<<\"\$spec\"
    printf 'ID=%s\nVERSION_ID=%s\nPRETTY_NAME=\"%s\"\n' \"\$id\" \"\$ver\" \"\$pretty\" > \"\$td/os-release\"
    out=\$(MILKYWAY_OS_RELEASE=\"\$td/os-release\" '$REPO_DIR/waybar/scripts/distro-logo.sh' --bar)
    jq -e --arg c \"\$cls\" '.class == \$c and (.text | length > 0) and (.tooltip | length > 0)' <<<\"\$out\" >/dev/null
  done
"
check "rofi AI mode startup" bash -c "out=\$(ROFI_RETV=0 python3 '$REPO_DIR/rofi/scripts/rofi-search.py' --mode ai); grep -Fq 'mode=ai' <<<\"\$out\""

test_install_deps_multidistro() {
  local td spec id fam mgr out
  td="$(mktemp -d)"
  for spec in \
    'arch|arch|pacman' \
    'omarchy|arch|pacman' \
    'fedora|fedora|dnf' \
    'nobara|fedora|dnf' \
    'bazzite|fedora-atomic|rpm-ostree' \
    'debian|debian|apt-get' \
    'ubuntu|debian|apt-get' \
    'opensuse-tumbleweed|opensuse|zypper' \
    'void|void|xbps-install' \
    'alpine|alpine|apk' \
    'gentoo|gentoo|emerge' \
    'nixos|nixos|nix-declarative'; do
    IFS='|' read -r id fam mgr <<<"$spec"
    printf 'ID=%s\nPRETTY_NAME="%s"\n' "$id" "$id" > "$td/os-release"
    if ! out="$(MILKYWAY_OS_RELEASE="$td/os-release" "$REPO_DIR/install-deps.sh" --dry-run 2>/dev/null)"; then
      rm -rf "$td"
      return 1
    fi
    if ! grep -q "family=${fam}" <<<"$out" || ! grep -q "manager=${mgr}" <<<"$out"; then
      rm -rf "$td"
      return 1
    fi
  done
  rm -rf "$td"
}
check "install-deps multi-distro dry-run" test_install_deps_multidistro
check "install-deps fedora copr/font dry-run" bash -c "out=\$(MILKYWAY_OS_RELEASE=/dev/null '$REPO_DIR/install-deps.sh' --distro fedora --dry-run); grep -Eq 'solopasha/hyprland|JetBrainsMono Nerd Font' <<<\"\$out\""
check "lock lib resolve_magick fallback" bash -c "source '$REPO_DIR/lock/scripts/lib.sh' && [[ -n \"\$(resolve_magick)\" || ! -x \"\$(command -v magick || command -v convert || echo /nonexistent)\" ]]"
check "install-deps --check" "$REPO_DIR/install-deps.sh" --check
check "milkyway security" "$REPO_DIR/scripts/milkyway" security --quiet
check "milkyway update --check" "$REPO_DIR/scripts/milkyway" update --check

# 4. Static lint & portability guard
check "doctor.sh --lint" "$REPO_DIR/scripts/doctor.sh" --lint
if grep -rnE '/home/[a-zA-Z0-9_-]+/|/Users/[a-zA-Z0-9_-]+/' --exclude-dir=.git --exclude-dir=__pycache__ --exclude='*.pyc' --exclude='lint.yml' "$REPO_DIR" >/dev/null 2>&1; then
  printf '  [FAIL] hardcoded user path found in repo\n' >&2
  FAIL=$((FAIL + 1))
else
  printf '  [PASS] no hardcoded user paths in repo\n'
  PASS=$((PASS + 1))
fi

echo
echo "Test Summary: $PASS passed, $FAIL failed"
[[ "$FAIL" -eq 0 ]]
