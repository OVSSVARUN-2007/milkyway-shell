#!/usr/bin/env bash
# settings-ui.sh — Interactive shell config editor & readable Hyprland keybind parser for settings_popup.

set -euo pipefail

SCRIPTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

push_eww() {
  local data
  data="$(python3 - "$SCRIPTS_DIR" <<'PY'
import json, re, subprocess, sys
from pathlib import Path

scripts_dir = Path(sys.argv[1])
cfg = json.loads(subprocess.check_output([str(scripts_dir / "shell-config.py")], text=True))

def clean_lua_action(act: str) -> str:
    act = act.strip()
    m = re.search(r'hl\.dsp\.exec_cmd\(["\']([^"\']+)["\']\)', act)
    if m:
        return f"Launch / Run: {m.group(1)}"
    m = re.search(r'hl\.dsp\.exec_cmd\(menu\)', act)
    if m:
        return "App Launcher (menu)"
    m = re.search(r'hl\.dsp\.window\.(\w+)\(([^)]*)\)', act)
    if m:
        fn, arg = m.group(1), m.group(2).strip()
        if "workspace" in arg:
            return f"Move window -> {arg}"
        return f"Window: {fn} {arg}".strip()
    m = re.search(r'hl\.dsp\.focus\(\{\s*(?:direction\s*=\s*"([^"]+)"|workspace\s*=\s*([^}\s]+))', act)
    if m:
        if m.group(1): return f"Focus {m.group(1)}"
        if m.group(2): return f"Workspace {m.group(2).strip('\"')}"
    m = re.search(r'hl\.dsp\.workspace\.(\w+)\(([^)]*)\)', act)
    if m:
        return f"Special workspace: {m.group(2).strip('\"')}"
    m = re.search(r'hl\.dsp\.layout\(["\']([^"\']+)["\']\)', act)
    if m:
        return f"Layout: {m.group(1)}"
    return act[:40]

keybinds = []
lua_file = Path.home() / ".config" / "hypr" / "hyprland.lua"
if lua_file.is_file():
    for raw in lua_file.read_text(encoding="utf-8", errors="ignore").splitlines():
        line = raw.strip()
        if line.startswith("--") or "hl.bind(" not in line:
            continue
        m = re.match(r'hl\.bind\(\s*(?:mainMod\s*\.\.\s*"\s*\+\s*"\s*\.\.\s*key|"([^"]+)"|mainMod\s*\.\.\s*"\s*\+\s*([^"]+)")\s*,\s*(.+?)(?:,\s*\{.*\})?\s*\)$', line)
        if not m:
            # Handle mainMod .. " + T" pattern
            m2 = re.match(r'hl\.bind\(\s*([^,]+?)\s*,\s*(.+?)(?:,\s*\{[^}]*\})?\s*\)$', line)
            if m2:
                lhs, rhs = m2.group(1), m2.group(2)
                lhs_clean = re.sub(r'mainMod\s*\.\.\s*"\s*\+\s*', "Super+", lhs).strip().strip('"').strip("'")
                lhs_clean = lhs_clean.replace(" + ", "+").replace('"', "").replace("..", "").strip()
                if "key" in lhs_clean:
                    continue
                keybinds.append({"keys": lhs_clean, "action": clean_lua_action(rhs)[:40]})
            continue
        lhs = f"Super+{m.group(2)}" if m.group(2) else (m.group(1) or "")
        keybinds.append({"keys": lhs.replace(" + ", "+"), "action": clean_lua_action(m.group(3))[:40]})
    keybinds.append({"keys": "Super+1..0", "action": "Switch to Workspace 1..10"})
    keybinds.append({"keys": "Super+Shift+1..0", "action": "Move Window to Workspace 1..10"})

if not keybinds:
    def fmt_mods(mask: int):
        parts = []
        if mask & 64: parts.append("Super")
        if mask & 4:  parts.append("Ctrl")
        if mask & 8:  parts.append("Alt")
        if mask & 1:  parts.append("Shift")
        return "+".join(parts)
    try:
        raw_binds = json.loads(subprocess.check_output(["hyprctl", "binds", "-j"], text=True, stderr=subprocess.DEVNULL))
        seen = set()
        for b in raw_binds:
            key = b.get("key") or ""
            if not key:
                continue
            mods = fmt_mods(int(b.get("modmask", 0)))
            combo = f"{mods}+{key}" if mods else key
            action = f"{b.get('dispatcher', '')} {(b.get('arg') or '').strip()}".strip()
            if combo not in seen:
                seen.add(combo)
                keybinds.append({"keys": combo, "action": action[:40]})
    except Exception:
        pass

lock_cfg = {}
lock_cfg_p = Path.home() / ".config" / "lock" / "config"
if lock_cfg_p.is_file():
    for ln in lock_cfg_p.read_text(encoding="utf-8", errors="ignore").splitlines():
        s = ln.strip()
        if not s or s.startswith("#") or "=" not in s:
            continue
        k, v = s.split("=", 1)
        lock_cfg[k.strip()] = v.strip().strip('"').strip("'")

dim_t = int(lock_cfg.get("dim_timeout", 150) or 150)
if dim_t <= 100:
    preset = "short"
elif dim_t >= 260:
    preset = "relaxed"
else:
    preset = "balanced"

print(json.dumps({
    "clock_24h": bool(cfg.get("clock", {}).get("format_24h", False)),
    "weather_unit": cfg.get("weather", {}).get("unit", "celsius"),
    "weather_city": cfg.get("weather", {}).get("city", "") or "Auto",
    "pomo_focus": int(cfg.get("pomodoro", {}).get("focus_min", 25)),
    "pomo_short": int(cfg.get("pomodoro", {}).get("short_break_min", 5)),
    "pomo_long": int(cfg.get("pomodoro", {}).get("long_break_min", 15)),
    "trans_vol": bool(cfg.get("transients", {}).get("volume", True)),
    "trans_bright": bool(cfg.get("transients", {}).get("brightness", True)),
    "trans_chg": bool(cfg.get("transients", {}).get("charger", True)),
    "trans_lowbat": bool(cfg.get("transients", {}).get("low_battery", True)),
    "trans_notif": bool(cfg.get("transients", {}).get("notification", True)),
    "priv_auto_share": bool(cfg.get("privacy", {}).get("auto_meeting_on_share", True)),
    "priv_auto_close": bool(cfg.get("privacy", {}).get("auto_close_popups", True)),
    "priv_shield_previews": bool(cfg.get("privacy", {}).get("shield_previews", True)),
    "priv_redact_apps": bool(cfg.get("privacy", {}).get("redact_sensitive_apps", True)),
    "priv_calendar_meet": bool(cfg.get("privacy", {}).get("auto_on_calendar_meet", False)),
    "priv_redact_list": cfg.get("privacy", {}).get("redact_apps", []),
    "card_radius": str(cfg.get("appearance", {}).get("card_radius", "")),
    "idle_fs": bool(cfg.get("idle", {}).get("inhibit_on_fullscreen", True)),
    "idle_media": bool(cfg.get("idle", {}).get("inhibit_on_media", True)),
    "pomo_auto_dnd": bool(cfg.get("pomodoro", {}).get("auto_dnd", False)),
    "shell_version": subprocess.check_output([str(scripts_dir / "shell-config.py"), "--version"], text=True).strip(),
    "lock_backend": lock_cfg.get("backend", "quickshell"),
    "lock_theme": lock_cfg.get("theme", "waybar"),
    "lock_clock_style": lock_cfg.get("clock_style", "minimal"),
    "lock_blur_level": lock_cfg.get("blur_level", "balanced"),
    "lock_avatar_set": (Path.home() / ".face").is_file(),
    "lock_privacy": lock_cfg.get("notif_privacy", "false") == "true",
    "lock_strict_privacy": lock_cfg.get("strict_privacy", "false") == "true",
    "lock_mute_mic": lock_cfg.get("mute_mic_on_lock", "false") == "true",
    "lock_fprint": lock_cfg.get("fingerprint", "true") == "true",
    "lock_greeting": lock_cfg.get("show_greeting", "true") == "true",
    "lock_bg": "screenshot" if lock_cfg.get("background", "wallpaper") == "screenshot" else "wallpaper",
    "lock_media": lock_cfg.get("show_media", "true") == "true",
    "lock_weather": lock_cfg.get("show_weather", "true") == "true",
    "lock_notifs": lock_cfg.get("show_notifications", "true") == "true",
    "lock_preset": preset,
    "keybinds": keybinds[:45],
}, ensure_ascii=False))
PY
)"
  command -v eww >/dev/null 2>&1 && pgrep -x 'eww(-wayland|-x11)?' >/dev/null 2>&1 || return 0
  eww update \
    cfg_clock_24h="$(jq -r '.clock_24h' <<<"$data")" \
    cfg_weather_unit="$(jq -r '.weather_unit' <<<"$data")" \
    cfg_weather_city="$(jq -r '.weather_city' <<<"$data")" \
    cfg_pomo_focus="$(jq -r '.pomo_focus' <<<"$data")" \
    cfg_pomo_short="$(jq -r '.pomo_short' <<<"$data")" \
    cfg_pomo_long="$(jq -r '.pomo_long' <<<"$data")" \
    cfg_trans_vol="$(jq -r '.trans_vol' <<<"$data")" \
    cfg_trans_bright="$(jq -r '.trans_bright' <<<"$data")" \
    cfg_trans_chg="$(jq -r '.trans_chg' <<<"$data")" \
    cfg_trans_lowbat="$(jq -r '.trans_lowbat' <<<"$data")" \
    cfg_trans_notif="$(jq -r '.trans_notif' <<<"$data")" \
    cfg_priv_auto_share="$(jq -r '.priv_auto_share' <<<"$data")" \
    cfg_priv_auto_close="$(jq -r '.priv_auto_close' <<<"$data")" \
    cfg_priv_shield_previews="$(jq -r '.priv_shield_previews' <<<"$data")" \
    cfg_priv_redact_apps="$(jq -r '.priv_redact_apps' <<<"$data")" \
    cfg_priv_calendar_meet="$(jq -r '.priv_calendar_meet' <<<"$data")" \
    cfg_priv_redact_list_json="$(jq -c '.priv_redact_list' <<<"$data")" \
    cfg_card_radius="$(jq -r '.card_radius' <<<"$data")" \
    cfg_idle_fs="$(jq -r '.idle_fs' <<<"$data")" \
    cfg_idle_media="$(jq -r '.idle_media' <<<"$data")" \
    cfg_pomo_auto_dnd="$(jq -r '.pomo_auto_dnd' <<<"$data")" \
    cfg_shell_version="$(jq -r '.shell_version' <<<"$data")" \
    cfg_lock_backend="$(jq -r '.lock_backend' <<<"$data")" \
    cfg_lock_theme="$(jq -r '.lock_theme' <<<"$data")" \
    cfg_lock_clock_style="$(jq -r '.lock_clock_style' <<<"$data")" \
    cfg_lock_blur_level="$(jq -r '.lock_blur_level' <<<"$data")" \
    cfg_lock_avatar_set="$(jq -r '.lock_avatar_set' <<<"$data")" \
    cfg_lock_privacy="$(jq -r '.lock_privacy' <<<"$data")" \
    cfg_lock_strict_privacy="$(jq -r '.lock_strict_privacy' <<<"$data")" \
    cfg_lock_mute_mic="$(jq -r '.lock_mute_mic' <<<"$data")" \
    cfg_lock_fprint="$(jq -r '.lock_fprint' <<<"$data")" \
    cfg_lock_greeting="$(jq -r '.lock_greeting' <<<"$data")" \
    cfg_lock_bg="$(jq -r '.lock_bg' <<<"$data")" \
    cfg_lock_media="$(jq -r '.lock_media' <<<"$data")" \
    cfg_lock_weather="$(jq -r '.lock_weather' <<<"$data")" \
    cfg_lock_notifs="$(jq -r '.lock_notifs' <<<"$data")" \
    cfg_lock_preset="$(jq -r '.lock_preset' <<<"$data")" \
    cfg_keybinds_json="$(jq -c '.keybinds' <<<"$data")" >/dev/null 2>&1 || true
}

apply_lock_sidecar() {
  LOCK_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/lock"
  if [[ -x "$LOCK_DIR/scripts/apply-config.sh" ]]; then
    setsid -f "$LOCK_DIR/scripts/apply-config.sh" >/dev/null 2>&1 || true
  fi
  if [[ "${1:-0}" == "1" ]] && systemctl --user is-active --quiet hypridle.service 2>/dev/null; then
    setsid -f systemctl --user restart hypridle.service >/dev/null 2>&1 || true
  fi
}

case "${1:-}" in
  --refresh)
    push_eww
    ;;
  --tab)
    eww update cfg_tab="${2:-general}" >/dev/null 2>&1 || true
    ;;
  --toggle)
    KEY="${2:-}"
    if [[ -n "$KEY" ]]; then
      "$SCRIPTS_DIR/shell-config.py" --toggle "$KEY" >/dev/null
      push_eww
      pkill -USR1 -f "clock-daemon.py" >/dev/null 2>&1 || true
      if [[ "$KEY" == privacy.* ]]; then
        rm -f "${XDG_CACHE_HOME:-$HOME/.cache}/waybar-shell/privacy-reveal"
        "$SCRIPTS_DIR/privacy.sh" --sync-rules >/dev/null 2>&1 || true
        "$SCRIPTS_DIR/privacy.sh" --refresh >/dev/null 2>&1 || true
      fi
    fi
    ;;
  --step-pomo)
    KIND="${2:-focus}"
    DELTA="${3:-5}"
    KEY="pomodoro.focus_min"
    [[ "$KIND" == "short" ]] && KEY="pomodoro.short_break_min"
    [[ "$KIND" == "long" ]] && KEY="pomodoro.long_break_min"
    CUR="$("$SCRIPTS_DIR/shell-config.py" --get "$KEY" 2>/dev/null || echo 25)"
    NEXT=$(( CUR + DELTA ))
    [[ "$NEXT" -lt 1 ]] && NEXT=1
    [[ "$NEXT" -gt 90 ]] && NEXT=90
    "$SCRIPTS_DIR/shell-config.py" --set-json "$KEY" "$NEXT" >/dev/null
    push_eww
    ;;
  --lock-set)
    K="${2:-}"
    V="${3:-}"
    LOCK_LIB="${XDG_CONFIG_HOME:-$HOME/.config}/lock/scripts/lib.sh"
    if [[ -n "$K" && -n "$V" && -f "$LOCK_LIB" ]]; then
      # shellcheck disable=SC1090
      source "$LOCK_LIB"
      lock_cfg_set "$K" "$V"
      push_eww
      apply_lock_sidecar 0
    fi
    ;;
  --lock-avatar)
    AVATAR_CTL="${XDG_CONFIG_HOME:-$HOME/.config}/lock/scripts/set-avatar.sh"
    [[ -x "$AVATAR_CTL" ]] && setsid -f "$AVATAR_CTL" --pick >/dev/null 2>&1 || true
    ;;
  --lock-avatar-reset)
    AVATAR_CTL="${XDG_CONFIG_HOME:-$HOME/.config}/lock/scripts/set-avatar.sh"
    if [[ -x "$AVATAR_CTL" ]]; then
      "$AVATAR_CTL" --reset >/dev/null 2>&1 || true
      push_eww
    fi
    ;;
  --lock-toggle)
    K="${2:-}"
    LOCK_LIB="${XDG_CONFIG_HOME:-$HOME/.config}/lock/scripts/lib.sh"
    if [[ -n "$K" && -f "$LOCK_LIB" ]]; then
      # shellcheck disable=SC1090
      source "$LOCK_LIB"
      CUR="$(lock_cfg_get "$K" false)"
      if [[ "$CUR" == "true" ]]; then
        lock_cfg_set "$K" false
      else
        lock_cfg_set "$K" true
      fi
      push_eww
      apply_lock_sidecar 0
    fi
    ;;
  --lock-idle)
    PRESET="${2:-balanced}"
    LOCK_LIB="${XDG_CONFIG_HOME:-$HOME/.config}/lock/scripts/lib.sh"
    if [[ -f "$LOCK_LIB" ]]; then
      # shellcheck disable=SC1090
      source "$LOCK_LIB"
      case "$PRESET" in
        short)
          lock_cfg_set dim_timeout 90
          lock_cfg_set lock_timeout 180
          lock_cfg_set dpms_timeout 210
          lock_cfg_set suspend_timeout 600
          ;;
        relaxed)
          lock_cfg_set dim_timeout 300
          lock_cfg_set lock_timeout 600
          lock_cfg_set dpms_timeout 660
          lock_cfg_set suspend_timeout 1800
          ;;
        *)
          lock_cfg_set dim_timeout 150
          lock_cfg_set lock_timeout 300
          lock_cfg_set dpms_timeout 330
          lock_cfg_set suspend_timeout 900
          ;;
      esac
      push_eww
      apply_lock_sidecar 1
    fi
    ;;
  --card-radius)
    RAD="${2:-}"
    "$SCRIPTS_DIR/shell-config.py" --set-json appearance.card_radius "$(python3 -c 'import json,sys; print(json.dumps(sys.argv[1]))' "$RAD")" >/dev/null
    push_eww
    WAYBAR_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/waybar"
    [[ -x "$WAYBAR_DIR/scripts/generate-colors.sh" ]] && "$WAYBAR_DIR/scripts/generate-colors.sh" >/dev/null 2>&1 || true
    eww reload >/dev/null 2>&1 || true
    ;;
  --export-snapshot)
    REPO_INST="$(readlink -f "${XDG_CONFIG_HOME:-$HOME/.config}/waybar/..")"
    if [[ -x "$REPO_INST/install.sh" ]]; then
      OUT_MSG="$("$REPO_INST/install.sh" --export 2>/dev/null || true)"
      command -v notify-send >/dev/null 2>&1 && notify-send -u normal "Milkyway Shell" "${OUT_MSG:-Snapshot exported}" >/dev/null 2>&1 || true
    fi
    ;;
esac
