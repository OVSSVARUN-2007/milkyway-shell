#!/usr/bin/env bash
# notifications.sh — swaync bar stream, iOS-style App Stacks grouping, per-item/per-app dismiss, and DND.

set -euo pipefail

STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/waybar-shell"
mkdir -p "$STATE_DIR"
HISTORY_FILE="$STATE_DIR/notifications.json"
[[ -f "$HISTORY_FILE" ]] || echo "[]" > "$HISTORY_FILE"

push_eww() {
  command -v eww >/dev/null 2>&1 && pgrep -x eww >/dev/null 2>&1 || return 0
  local dnd="false"
  if command -v swaync-client >/dev/null 2>&1 && pgrep -x swaync >/dev/null 2>&1; then
    [[ "$(timeout 1 swaync-client -D -sw 2>/dev/null || echo false)" == "true" ]] && dnd="true"
  fi
  python3 - "$HISTORY_FILE" "$dnd" <<'PY'
import json, subprocess, sys
from pathlib import Path

p = Path(sys.argv[1])
dnd = sys.argv[2]
try:
    items = json.loads(p.read_text(encoding="utf-8"))
except Exception:
    items = []

# Group into iOS-style App Stacks preserving most recent order
stacks = []
by_app = {}
for it in items:
    app = it.get("app") or "System"
    if app not in by_app:
        st = {
            "app": app,
            "count": 1,
            "id": it.get("id", ""),
            "summary": it.get("summary", ""),
            "body": it.get("body", ""),
            "time": it.get("time", ""),
        }
        by_app[app] = st
        stacks.append(st)
    else:
        by_app[app]["count"] += 1

subprocess.Popen([
    "eww", "update",
    f"notif_dnd={dnd}",
    f"notif_count={len(items)}",
    f"notif_list_json={json.dumps(items)}",
    f"notif_stacks_json={json.dumps(stacks)}",
], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
PY
}

case "${1:-}" in
  --bar)
    if ! command -v swaync-client >/dev/null 2>&1; then
      echo '{"text":"󰂚","class":"none","tooltip":"Notifications"}'
      sleep infinity
    fi
    while true; do
      if ! pgrep -x swaync >/dev/null 2>&1; then
        echo '{"text":"󰂚","class":"none","tooltip":"Notifications"}'
        sleep 3
        continue
      fi
      swaync-client -swb 2>/dev/null | awk -v hist="$HISTORY_FILE" '
        {
          cls = "none"; text = "0";
          if (match($0, /"class"[[:space:]]*:[[:space:]]*"[^"]*"/)) {
            s = substr($0, RSTART, RLENGTH);
            sub(/.*"class"[[:space:]]*:[[:space:]]*"/, "", s);
            sub(/"$/, "", s);
            cls = s;
          }
          if (match($0, /"text"[[:space:]]*:[[:space:]]*"[^"]*"/)) {
            s = substr($0, RSTART, RLENGTH);
            sub(/.*"text"[[:space:]]*:[[:space:]]*"/, "", s);
            sub(/"$/, "", s);
            text = s;
          }
          cnt = (text ~ /^[0-9]+$/) ? int(text) : 0;
          if (index(cls, "dnd") > 0) {
            icon = "󰂛"; out_cls = "dnd";
          } else if (index(cls, "notification") > 0 || cnt > 0) {
            icon = "󱅫"; out_cls = "unread";
          } else {
            icon = "󰂚"; out_cls = "none";
          }
          if (cnt == 0) {
            printf "[]" > hist;
            close(hist);
          }
          printf "{\"text\":\"%s\",\"class\":\"%s\",\"tooltip\":\"Notifications: %d\"}\n", icon, out_cls, cnt;
          fflush();
        }
      '
      sleep 2
    done
    ;;
  --refresh)
    push_eww
    ;;
  --view)
    VIEW="${2:-stacks}"
    [[ "$VIEW" == "all" ]] || VIEW="stacks"
    eww update notif_view="$VIEW" >/dev/null 2>&1 || true
    ;;
  --focus-app)
    APP="${2:-}"
    python3 - "$APP" <<'PY'
import json, subprocess, sys
app = sys.argv[1].strip().lower()
if not app:
    raise SystemExit
try:
    clients = json.loads(subprocess.check_output(["hyprctl", "clients", "-j"], text=True, stderr=subprocess.DEVNULL))
except Exception:
    clients = []
match = None
for c in clients:
    cls = str(c.get("class", "")).lower()
    icls = str(c.get("initialClass", "")).lower()
    ttl = str(c.get("title", "")).lower()
    if app in cls or app in icls or app in ttl or cls in app:
        match = c.get("address")
        break
if match:
    subprocess.run(["hyprctl", "dispatch", "focuswindow", f"address:{match}"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
PY
    "$HOME/.config/eww/scripts/popup-toggle.sh" --close-all >/dev/null 2>&1 || true
    ;;
  --toggle-dnd)
    swaync-client -d -sw >/dev/null 2>&1 || true
    sleep 0.1
    push_eww
    ;;
  --clear-all)
    echo "[]" > "$HISTORY_FILE"
    swaync-client -C -sw >/dev/null 2>&1 || true
    push_eww
    ;;
  --dismiss)
    ID="${2:-}"
    python3 - "$HISTORY_FILE" "$ID" <<'PY'
import json, sys
from pathlib import Path
p = Path(sys.argv[1])
tid = sys.argv[2]
try:
    items = json.loads(p.read_text(encoding="utf-8"))
except Exception:
    items = []
items = [x for x in items if str(x.get("id", "")) != tid]
p.write_text(json.dumps(items), encoding="utf-8")
PY
    push_eww
    ;;
  --dismiss-app)
    APP="${2:-}"
    python3 - "$HISTORY_FILE" "$APP" <<'PY'
import json, sys
from pathlib import Path
p = Path(sys.argv[1])
target = sys.argv[2]
try:
    items = json.loads(p.read_text(encoding="utf-8"))
except Exception:
    items = []
items = [x for x in items if (x.get("app") or "System") != target]
p.write_text(json.dumps(items), encoding="utf-8")
PY
    push_eww
    ;;
esac
