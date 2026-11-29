#!/usr/bin/env bash
# clipboard.sh — Lightweight Wayland clipboard history recorder using wl-paste --watch.

set -euo pipefail

STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/waybar-shell"
mkdir -p "$STATE_DIR"
CLIP_FILE="$STATE_DIR/clipboard.json"
[[ -f "$CLIP_FILE" ]] || echo "[]" > "$CLIP_FILE"

if [[ "${1:-}" == "--record" ]]; then
  python3 - "$CLIP_FILE" <<'PY'
import json, sys
from pathlib import Path

p = Path(sys.argv[1])
txt = sys.stdin.read().strip()
if not txt or len(txt) > 4096:
    raise SystemExit
try:
    items = json.loads(p.read_text(encoding="utf-8"))
except Exception:
    items = []
items = [x for x in items if x != txt]
items.insert(0, txt)
p.write_text(json.dumps(items[:25], ensure_ascii=False), encoding="utf-8")
PY
  exit 0
fi

command -v wl-paste >/dev/null 2>&1 || exit 0
exec wl-paste --type text --watch "$0" --record
