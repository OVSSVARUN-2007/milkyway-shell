#!/usr/bin/env bash
# network.sh — NetworkManager (nmcli) Wi-Fi/Ethernet status, real rescan, live 1Hz speed telemetry & connect flow.

set -euo pipefail

SCRIPTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

get_net_json() {
  local with_speed="${1:-0}"
  python3 - "$with_speed" <<'PY'
import json, os, pathlib, shutil, subprocess, sys, time

with_speed = (sys.argv[1] == "1")
cache_dir = pathlib.Path(os.environ.get("XDG_CACHE_HOME", pathlib.Path.home() / ".cache")) / "waybar-shell"
cache_dir.mkdir(parents=True, exist_ok=True)
rate_file = cache_dir / "net-speed.json"

out = {
    "wifi_enabled": False,
    "wifi_connected": False,
    "ssid": "",
    "signal": 0,
    "eth_connected": False,
    "eth_iface": "",
    "active_dev": "",
    "rx": "0 B/s",
    "tx": "0 B/s",
    "vpn_available": False,
    "vpn_active": False,
    "vpn_name": "",
    "networks": [],
    "list_h": 38,
}
if not shutil.which("nmcli"):
    print(json.dumps(out))
    raise SystemExit

def default_route_iface() -> str:
    try:
        lines = pathlib.Path("/proc/net/route").read_text(encoding="utf-8").splitlines()[1:]
        best = None
        for ln in lines:
            cols = ln.split()
            if len(cols) >= 8 and cols[1] == "00000000" and (int(cols[3], 16) & 2):
                metric = int(cols[6])
                if best is None or metric < best[0]:
                    best = (metric, cols[0])
        if best:
            return best[1]
    except Exception:
        pass
    return ""

try:
    radio = subprocess.check_output(["nmcli", "radio", "wifi"], text=True, stderr=subprocess.DEVNULL).strip()
    out["wifi_enabled"] = (radio == "enabled")
except Exception:
    pass

try:
    devs = subprocess.check_output(["nmcli", "-t", "-f", "DEVICE,TYPE,STATE,CONNECTION", "device"], text=True, stderr=subprocess.DEVNULL)
    for line in devs.splitlines():
        parts = line.split(":", 3)
        if len(parts) < 4:
            continue
        dev, typ, state, conn = parts
        if typ == "ethernet" and state == "connected":
            out["eth_connected"] = True
            out["eth_iface"] = conn or dev
            if not out["active_dev"]:
                out["active_dev"] = dev
        elif typ == "wifi" and state == "connected":
            out["wifi_connected"] = True
            out["ssid"] = conn
            if not out["active_dev"]:
                out["active_dev"] = dev
except Exception:
    pass

rt_dev = default_route_iface()
if rt_dev and pathlib.Path(f"/sys/class/net/{rt_dev}/statistics/rx_bytes").exists():
    out["active_dev"] = rt_dev

def fmt_rate(bps: float) -> str:
    if bps >= 1048576:
        mb = bps / 1048576.0
        return f"{mb:.2f} MB/s" if mb < 10 else f"{mb:.1f} MB/s"
    if bps >= 1024:
        kb = bps / 1024.0
        return f"{kb:.1f} KB/s" if kb < 100 else f"{kb:.0f} KB/s"
    return f"{max(0, int(round(bps)))} B/s"

if with_speed and out["active_dev"]:
    stat_dir = pathlib.Path(f"/sys/class/net/{out['active_dev']}/statistics")
    try:
        now = time.monotonic()
        r_now = int((stat_dir / "rx_bytes").read_text().strip())
        t_now = int((stat_dir / "tx_bytes").read_text().strip())

        prev = None
        if rate_file.exists():
            try:
                p = json.loads(rate_file.read_text(encoding="utf-8"))
                if p.get("dev") == out["active_dev"] and 0.25 <= (now - float(p["ts"])) <= 4.0:
                    prev = p
            except Exception:
                pass

        if prev is not None:
            dt = max(0.1, now - float(prev["ts"]))
            rx_bps = max(0.0, (r_now - int(prev["rx"])) / dt)
            tx_bps = max(0.0, (t_now - int(prev["tx"])) / dt)
        else:
            time.sleep(0.5)
            now2 = time.monotonic()
            r2 = int((stat_dir / "rx_bytes").read_text().strip())
            t2 = int((stat_dir / "tx_bytes").read_text().strip())
            dt = max(0.1, now2 - now)
            rx_bps = max(0.0, (r2 - r_now) / dt)
            tx_bps = max(0.0, (t2 - t_now) / dt)
            now, r_now, t_now = now2, r2, t2

        rate_file.write_text(json.dumps({"dev": out["active_dev"], "ts": now, "rx": r_now, "tx": t_now}), encoding="utf-8")
        out["rx"] = fmt_rate(rx_bps)
        out["tx"] = fmt_rate(tx_bps)
    except Exception:
        pass

# Check Tailscale or saved NetworkManager VPN/WireGuard profiles
if shutil.which("tailscale"):
    try:
        ts = json.loads(subprocess.check_output(["tailscale", "status", "--json"], text=True, stderr=subprocess.DEVNULL, timeout=1))
        out["vpn_available"] = True
        out["vpn_name"] = "Tailscale"
        out["vpn_active"] = (ts.get("BackendState") == "Running")
    except Exception:
        pass

if not out["vpn_available"]:
    try:
        all_con = subprocess.check_output(["nmcli", "-t", "-f", "NAME,TYPE", "connection", "show"], text=True, stderr=subprocess.DEVNULL)
        act_con = subprocess.check_output(["nmcli", "-t", "-f", "NAME", "connection", "show", "--active"], text=True, stderr=subprocess.DEVNULL).splitlines()
        for line in all_con.splitlines():
            parts = line.split(":", 1)
            if len(parts) == 2 and parts[1] in ("vpn", "wireguard"):
                out["vpn_available"] = True
                out["vpn_name"] = parts[0]
                out["vpn_active"] = (parts[0] in act_con)
                if out["vpn_active"]:
                    break
    except Exception:
        pass

if out["wifi_enabled"]:
    try:
        saved_raw = subprocess.check_output(["nmcli", "-t", "-f", "NAME,TYPE", "connection", "show"], text=True, stderr=subprocess.DEVNULL)
        saved = {line.split(":")[0] for line in saved_raw.splitlines() if ":802-11-wireless" in line}
    except Exception:
        saved = set()

    try:
        rows = subprocess.check_output(
            ["nmcli", "-t", "-f", "IN-USE,SSID,SIGNAL,SECURITY", "device", "wifi", "list", "--rescan", "no"],
            text=True, stderr=subprocess.DEVNULL
        )
        seen = set()
        for line in rows.splitlines():
            parts = line.split(":")
            if len(parts) < 4:
                continue
            in_use, ssid, sig, sec = parts[0] == "*", parts[1], parts[2], parts[3]
            if not ssid or ssid in seen:
                continue
            seen.add(ssid)
            s_val = int(sig) if sig.isdigit() else 0
            if in_use:
                out["signal"] = s_val
            icon = "󰤨" if s_val >= 75 else "󰤥" if s_val >= 50 else "󰤢" if s_val >= 25 else "󰤟"
            out["networks"].append({
                "ssid": ssid,
                "signal": s_val,
                "icon": icon,
                "secured": bool(sec and sec != "--"),
                "active": in_use,
                "saved": (ssid in saved),
            })
        out["networks"].sort(key=lambda x: (not x["active"], -x["signal"]))
        out["networks"] = out["networks"][:12]
        out["list_h"] = max(36, min(200, len(out["networks"]) * 36)) if out["networks"] else 30
    except Exception:
        pass

print(json.dumps(out))
PY
}

emit_bar() {
  local data eth wifi_en wifi_conn ssid sig icon cls tip
  data="$(get_net_json)"
  eth="$(jq -r '.eth_connected' <<<"$data")"
  wifi_en="$(jq -r '.wifi_enabled' <<<"$data")"
  wifi_conn="$(jq -r '.wifi_connected' <<<"$data")"
  ssid="$(jq -r '.ssid' <<<"$data")"
  sig="$(jq -r '.signal' <<<"$data")"

  if [[ "$eth" == "true" ]]; then
    icon="󰈀"
    cls="connected"
    tip="Ethernet: $(jq -r '.eth_iface' <<<"$data")"
  elif [[ "$wifi_conn" == "true" ]]; then
    if [[ "$sig" -ge 75 ]]; then icon="󰤨"
    elif [[ "$sig" -ge 50 ]]; then icon="󰤥"
    elif [[ "$sig" -ge 25 ]]; then icon="󰤢"
    else icon="󰤟"
    fi
    cls="connected"
    tip="Wi-Fi: $ssid (${sig}%)"
  elif [[ "$wifi_en" == "true" ]]; then
    icon="󰤯"
    cls="disconnected"
    tip="Wi-Fi: Disconnected"
  else
    icon="󰤭"
    cls="disconnected"
    tip="Wi-Fi: Off"
  fi
  jq -cn --arg text "$icon" --arg cls "$cls" --arg tip "$tip" '{text: $text, class: $cls, tooltip: $tip}'
}

push_eww() {
  local with_speed="${1:-1}"
  command -v eww >/dev/null 2>&1 && pgrep -x 'eww(-wayland|-x11)?' >/dev/null 2>&1 || return 0
  local data
  data="$(get_net_json "$with_speed")"
  eww update \
    wifi_enabled="$(jq -r '.wifi_enabled' <<<"$data")" \
    wifi_connected="$(jq -r '.wifi_connected' <<<"$data")" \
    wifi_ssid="$(jq -r '.ssid' <<<"$data")" \
    wifi_signal="$(jq -r '.signal' <<<"$data")" \
    eth_connected="$(jq -r '.eth_connected' <<<"$data")" \
    eth_iface="$(jq -r '.eth_iface' <<<"$data")" \
    net_rx="$(jq -r '.rx' <<<"$data")" \
    net_tx="$(jq -r '.tx' <<<"$data")" \
    vpn_available="$(jq -r '.vpn_available' <<<"$data")" \
    vpn_active="$(jq -r '.vpn_active' <<<"$data")" \
    vpn_name="$(jq -r '.vpn_name' <<<"$data")" \
    wifi_list_h="$(jq -r '.list_h' <<<"$data")" \
    wifi_networks_json="$(jq -c '.networks' <<<"$data")" >/dev/null 2>&1 || true
  printf '%s\n' "$data"
}

watch_speed_loop() {
  local priv_dir="${XDG_RUNTIME_DIR:-$STATE_DIR}/waybar-shell"
  mkdir -p "$priv_dir" && chmod 700 "$priv_dir" 2>/dev/null || true
  local lockfile="$priv_dir/netwatch.lock"
  exec 9>"$lockfile"
  flock -n 9 || exit 0
  python3 - <<'PY'
import json, pathlib, subprocess, time

def get_dev():
    try:
        lines = pathlib.Path("/proc/net/route").read_text(encoding="utf-8").splitlines()[1:]
        best = None
        for ln in lines:
            cols = ln.split()
            if len(cols) >= 8 and cols[1] == "00000000" and (int(cols[3], 16) & 2):
                m = int(cols[6])
                if best is None or m < best[0]:
                    best = (m, cols[0])
        if best:
            return best[1]
    except Exception:
        pass
    return ""

def fmt_rate(bps: float) -> str:
    if bps >= 1048576:
        mb = bps / 1048576.0
        return f"{mb:.2f} MB/s" if mb < 10 else f"{mb:.1f} MB/s"
    if bps >= 1024:
        kb = bps / 1024.0
        return f"{kb:.1f} KB/s" if kb < 100 else f"{kb:.0f} KB/s"
    return f"{max(0, int(round(bps)))} B/s"

prev_dev = ""
prev_t = 0.0
prev_rx = 0
prev_tx = 0

while True:
    try:
        wins = subprocess.check_output(["eww", "active-windows"], text=True, stderr=subprocess.DEVNULL)
        if "wifi_popup" not in wins:
            break
    except Exception:
        break

    dev = get_dev()
    if dev:
        stat = pathlib.Path(f"/sys/class/net/{dev}/statistics")
        try:
            now = time.monotonic()
            rx = int((stat / "rx_bytes").read_text().strip())
            tx = int((stat / "tx_bytes").read_text().strip())
            if dev == prev_dev and prev_t > 0 and (now - prev_t) >= 0.25:
                dt = now - prev_t
                rx_str = fmt_rate(max(0.0, (rx - prev_rx) / dt))
                tx_str = fmt_rate(max(0.0, (tx - prev_tx) / dt))
                subprocess.run(["eww", "update", f"net_rx={rx_str}", f"net_tx={tx_str}"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            prev_dev, prev_t, prev_rx, prev_tx = dev, now, rx, tx
        except Exception:
            pass
    time.sleep(1.0)
PY
}

do_rescan() {
  local with_notify="${1:-0}"
  if command -v nmcli >/dev/null 2>&1; then
    timeout 3.5 nmcli device wifi rescan >/dev/null 2>&1 || true
  fi
  local data="" cnt=0
  data="$(push_eww 1 || true)"
  if [[ "$with_notify" == "1" ]] && command -v notify-send >/dev/null 2>&1; then
    if [[ -n "$data" ]]; then
      cnt="$(jq -r '.networks | length' <<<"$data" 2>/dev/null || echo 0)"
      ssid="$(jq -r '.ssid // ""' <<<"$data" 2>/dev/null || true)"
      if [[ -n "$ssid" ]]; then
        notify-send -u normal "Wi-Fi Refreshed" "Connected to $ssid · $cnt nearby networks found" >/dev/null 2>&1 || true
      else
        notify-send -u normal "Wi-Fi Refreshed" "$cnt nearby networks found" >/dev/null 2>&1 || true
      fi
    else
      notify-send -u normal "Wi-Fi Refreshed" "Network scan complete" >/dev/null 2>&1 || true
    fi
  fi
}

case "${1:-}" in
  --bar)
    if ! command -v nmcli >/dev/null 2>&1; then
      echo '{"text":"󰤭","class":"disconnected","tooltip":"NetworkManager unavailable"}'
      sleep infinity
    fi
    emit_bar
    nmcli monitor 2>/dev/null | while IFS= read -r _; do
      emit_bar
      push_eww >/dev/null || true
    done
    ;;
  --fast-refresh)
    push_eww 1 >/dev/null
    ;;
  --refresh)
    do_rescan 0 >/dev/null
    ;;
  --rescan-notify)
    do_rescan 1 >/dev/null
    ;;
  --watch-speed)
    watch_speed_loop
    ;;
  --toggle-vpn)
    if command -v tailscale >/dev/null 2>&1 && tailscale status --json >/dev/null 2>&1; then
      if [[ "$(tailscale status --json 2>/dev/null | jq -r '.BackendState // ""')" == "Running" ]]; then
        tailscale down >/dev/null 2>&1 || true
      else
        tailscale up >/dev/null 2>&1 || true
      fi
    elif command -v nmcli >/dev/null 2>&1; then
      VPN_NAME="$(nmcli -t -f NAME,TYPE connection show | awk -F: '$2=="vpn"||$2=="wireguard"{print $1; exit}')"
      if [[ -n "$VPN_NAME" ]]; then
        if nmcli -t -f NAME connection show --active | grep -Fxq "$VPN_NAME"; then
          nmcli connection down id "$VPN_NAME" >/dev/null 2>&1 || true
        else
          nmcli connection up id "$VPN_NAME" >/dev/null 2>&1 || true
        fi
      fi
    fi
    push_eww 1 >/dev/null
    ;;
  --toggle-wifi)
    if [[ "$(nmcli radio wifi 2>/dev/null || echo disabled)" == "enabled" ]]; then
      nmcli radio wifi off >/dev/null 2>&1 || true
    else
      nmcli radio wifi on >/dev/null 2>&1 || true
    fi
    sleep 0.5
    push_eww 1 >/dev/null
    ;;
  --select)
    SSID="${2:-}"
    SECURED="${3:-false}"
    SAVED="${4:-false}"
    ACTIVE="${5:-false}"
    if [[ "$ACTIVE" == "true" ]]; then
      nmcli connection down id "$SSID" >/dev/null 2>&1 || true
      push_eww 1 >/dev/null
    elif [[ "$SAVED" == "true" || "$SECURED" == "false" ]]; then
      eww update wifi_prompt_ssid="" wifi_password="" >/dev/null 2>&1 || true
      nmcli device wifi connect "$SSID" >/dev/null 2>&1 || true
      push_eww 1 >/dev/null
    else
      eww update wifi_prompt_ssid="$SSID" wifi_password="" >/dev/null 2>&1 || true
    fi
    ;;
  --connect-password)
    SSID="${2:-}"
    PASS="${3:-}"
    if [[ -n "$SSID" && -n "$PASS" ]]; then
      nmcli device wifi connect "$SSID" password "$PASS" >/dev/null 2>&1 || notify-send -u normal "Wi-Fi" "Failed to connect to $SSID"
      eww update wifi_prompt_ssid="" wifi_password="" >/dev/null 2>&1 || true
      push_eww 1 >/dev/null
    fi
    ;;
  --cancel-prompt)
    eww update wifi_prompt_ssid="" wifi_password="" >/dev/null 2>&1 || true
    ;;
  --saved-list)
    nmcli -t -f NAME,TYPE,AUTOCONNECT connection show 2>/dev/null | awk -F: '$2=="802-11-wireless"{printf "{\"name\":\"%s\",\"autoconnect\":%s}\n",$1,($3=="yes"?"true":"false")}' | jq -sc '.' 2>/dev/null || echo '[]'
    ;;
  --forget)
    CONN="${2:-}"
    [[ -n "$CONN" ]] && nmcli connection delete id "$CONN" >/dev/null 2>&1 || true
    push_eww 1 >/dev/null
    ;;
  --autoconnect)
    CONN="${2:-}"
    VAL="${3:-yes}"
    [[ "$VAL" == "yes" || "$VAL" == "true" ]] && VAL="yes" || VAL="no"
    [[ -n "$CONN" ]] && nmcli connection modify id "$CONN" connection.autoconnect "$VAL" >/dev/null 2>&1 || true
    ;;
  --hotspot)
    ACT="${2:-off}"
    if [[ "$ACT" == "on" ]]; then
      nmcli device wifi hotspot >/dev/null 2>&1 || true
    else
      HOT_ID="$(nmcli -t -f NAME,TYPE connection show --active 2>/dev/null | awk -F: '$2=="802-11-wireless" && tolower($1) ~ /hotspot/{print $1; exit}')"
      [[ -n "$HOT_ID" ]] && nmcli connection down id "$HOT_ID" >/dev/null 2>&1 || true
    fi
    push_eww 1 >/dev/null
    ;;
  --qr)
    SSID="${2:-}"
    [[ -n "$SSID" ]] || exit 1
    if command -v qrencode >/dev/null 2>&1; then
      PRIV_DIR="${XDG_RUNTIME_DIR:-$STATE_DIR}/waybar-shell"
      mkdir -p "$PRIV_DIR" && chmod 700 "$PRIV_DIR" 2>/dev/null || true
      QR_OUT="$PRIV_DIR/wifi-qr.svg"
      PASS="$(nmcli -s -g 802-11-wireless-security.psk connection show id "$SSID" 2>/dev/null || true)"
      QR_PAYLOAD="$(python3 - "$SSID" "$PASS" <<'PY'
import sys
def esc(s: str) -> str:
    for ch in ("\\", ";", ",", ":", '"'):
        s = s.replace(ch, "\\" + ch)
    return s
ssid, pwd = sys.argv[1], sys.argv[2]
if pwd:
    print(f"WIFI:T:WPA;S:{esc(ssid)};P:{esc(pwd)};;")
else:
    print(f"WIFI:T:nopass;S:{esc(ssid)};;")
PY
)"
      (umask 077 && rm -f "$QR_OUT" && qrencode -t SVG -o "$QR_OUT" "$QR_PAYLOAD" 2>/dev/null || true)
      jq -cn --arg svg "$QR_OUT" '{ok: true, svg: $svg}'
    else
      echo '{"ok":false,"error":"qrencode not installed"}'
    fi
    ;;
  --settings)
    setsid -f bash -c '
      "$HOME/.config/eww/scripts/popup-toggle.sh" --close-all >/dev/null 2>&1 || true
      if command -v nm-connection-editor >/dev/null 2>&1; then
        nm-connection-editor >/dev/null 2>&1
      elif command -v kitty >/dev/null 2>&1; then
        kitty -e nmtui >/dev/null 2>&1
      fi
    ' >/dev/null 2>&1
    ;;
esac
