#!/usr/bin/env bash
# notifications.sh — swaync bar stream, notification history store, per-item dismiss, clear-all, and DND toggle.

set -euo pipefail

STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/waybar-shell"
mkdir -p "$STATE_DIR"
HISTORY_FILE="$STATE_DIR/notifications.json"
[[ -f "$HISTORY_FILE" ]] || echo "[]" > "$HISTORY_FILE"

push_eww() {
  command -v eww >/dev/null 2>&1 && pgrep -x eww >/dev/null 2>&1 || return 0
  local dnd="false" items="[]" cnt=0
  if command -v swaync-client >/dev/null 2>&1 && pgrep -x swaync >/dev/null 2>&1; then
    [[ "$(timeout 1 swaync-client -D -sw 2>/dev/null || echo false)" == "true" ]] && dnd="true"
  fi
  if [[ -f "$HISTORY_FILE" ]]; then
    items="$(cat "$HISTORY_FILE")"
    cnt="$(jq 'length' "$HISTORY_FILE" 2>/dev/null || echo 0)"
  fi
  eww update notif_dnd="$dnd" notif_count="$cnt" notif_list_json="$items" >/dev/null 2>&1 || true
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
        sleep 2
        continue
      fi
      swaync-client -swb 2>/dev/null | while IFS= read -r line; do
        python3 - "$line" "$HISTORY_FILE" <<'PY'
import json, sys
from pathlib import Path
try:
    ev = json.loads(sys.argv[1])
except Exception:
    raise SystemExit
cls = ev.get("class", "none")
text = ev.get("text", "0")
cnt = int(text) if str(text).isdigit() else 0
if "dnd" in cls:
    icon = "󰂛"
    out_cls = "dnd"
elif "notification" in cls or cnt > 0:
    icon = "󱅫"
    out_cls = "unread"
else:
    icon = "󰂚"
    out_cls = "none"
if cnt == 0:
    Path(sys.argv[2]).write_text("[]", encoding="utf-8")
print(json.dumps({"text": icon, "class": out_cls, "tooltip": f"Notifications: {cnt}"}), flush=True)
PY
        push_eww
      done
      sleep 2
    done
    ;;
  --refresh)
    push_eww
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
esac
