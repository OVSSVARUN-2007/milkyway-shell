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

print(json.dumps({
    "clock_24h": bool(cfg.get("clock", {}).get("format_24h", False)),
    "weather_unit": cfg.get("weather", {}).get("unit", "celsius"),
    "pomo_focus": int(cfg.get("pomodoro", {}).get("focus_min", 25)),
    "pomo_short": int(cfg.get("pomodoro", {}).get("short_break_min", 5)),
    "trans_vol": bool(cfg.get("transients", {}).get("volume", True)),
    "trans_bright": bool(cfg.get("transients", {}).get("brightness", True)),
    "trans_chg": bool(cfg.get("transients", {}).get("charger", True)),
    "trans_notif": bool(cfg.get("transients", {}).get("notification", True)),
    "keybinds": keybinds[:45],
}, ensure_ascii=False))
PY
)"
  command -v eww >/dev/null 2>&1 && pgrep -x eww >/dev/null 2>&1 || return 0
  eww update \
    cfg_clock_24h="$(jq -r '.clock_24h' <<<"$data")" \
    cfg_weather_unit="$(jq -r '.weather_unit' <<<"$data")" \
    cfg_pomo_focus="$(jq -r '.pomo_focus' <<<"$data")" \
    cfg_pomo_short="$(jq -r '.pomo_short' <<<"$data")" \
    cfg_trans_vol="$(jq -r '.trans_vol' <<<"$data")" \
    cfg_trans_bright="$(jq -r '.trans_bright' <<<"$data")" \
    cfg_trans_chg="$(jq -r '.trans_chg' <<<"$data")" \
    cfg_trans_notif="$(jq -r '.trans_notif' <<<"$data")" \
    cfg_keybinds_json="$(jq -c '.keybinds' <<<"$data")" >/dev/null 2>&1 || true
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
    fi
    ;;
  --step-pomo)
    KIND="${2:-focus}"
    DELTA="${3:-5}"
    KEY="pomodoro.focus_min"
    [[ "$KIND" == "short" ]] && KEY="pomodoro.short_break_min"
    CUR="$("$SCRIPTS_DIR/shell-config.py" --get "$KEY" 2>/dev/null || echo 25)"
    NEXT=$(( CUR + DELTA ))
    [[ "$NEXT" -lt 1 ]] && NEXT=1
    [[ "$NEXT" -gt 90 ]] && NEXT=90
    "$SCRIPTS_DIR/shell-config.py" --set-json "$KEY" "$NEXT" >/dev/null
    push_eww
    ;;
esac
