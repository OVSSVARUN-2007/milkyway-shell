#!/usr/bin/env bash
# clipboard.sh — Wayland clipboard daemon + pinned/searchable native glass popup data & actions.

set -euo pipefail

STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/waybar-shell"
mkdir -p "$STATE_DIR"
CLIP_FILE="$STATE_DIR/clipboard.json"
PINS_FILE="$STATE_DIR/clipboard-pins.json"
QUERY_FILE="$STATE_DIR/clipboard-query"
[[ -f "$CLIP_FILE" ]] || echo "[]" > "$CLIP_FILE"
[[ -f "$PINS_FILE" ]] || echo "[]" > "$PINS_FILE"

push_eww() {
  local query=""
  [[ -f "$QUERY_FILE" ]] && query="$(<"$QUERY_FILE")"
  local data
  data="$(python3 - "$CLIP_FILE" "$PINS_FILE" "$query" <<'PY'
import hashlib, json, sys
from pathlib import Path

clip_p, pins_p, q = Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3].strip().lower()
try:
    items = json.loads(clip_p.read_text(encoding="utf-8"))
except Exception:
    items = []
try:
    pins = json.loads(pins_p.read_text(encoding="utf-8"))
except Exception:
    pins = []

pin_set = set(pins)
entries = []
seen = set()
for txt in pins + items:
    if not isinstance(txt, str) or not txt.strip() or txt in seen:
        continue
    seen.add(txt)
    if q and q not in txt.lower():
        continue
    cid = hashlib.sha1(txt.encode("utf-8")).hexdigest()[:12]
    one_line = " ".join(txt.splitlines()).strip()
    preview = (one_line[:44] + "…") if len(one_line) > 45 else one_line
    entries.append({
        "id": cid,
        "preview": preview,
        "pinned": txt in pin_set,
    })

shots_dir = Path.home() / "Pictures" / "Screenshots"
shots = []
if shots_dir.exists():
    for sp in sorted(shots_dir.glob("*.png"), key=lambda x: x.stat().st_mtime, reverse=True)[:4]:
        shots.append({"name": sp.name, "path": str(sp)})

print(json.dumps({"entries": entries[:20], "shots": shots}, ensure_ascii=False))
PY
)"
  command -v eww >/dev/null 2>&1 && pgrep -x 'eww(-wayland|-x11)?' >/dev/null 2>&1 || return 0
  eww update \
    clip_items_json="$(jq -c '.entries' <<<"$data")" \
    clip_shots_json="$(jq -c '.shots' <<<"$data")" >/dev/null 2>&1 || true
}

case "${1:-}" in
  --record)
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
p.write_text(json.dumps(items[:30], ensure_ascii=False), encoding="utf-8")
PY
    ;;
  --refresh)
    push_eww
    ;;
  --search)
    printf '%s' "${2:-}" > "$QUERY_FILE"
    eww update clip_query="${2:-}" >/dev/null 2>&1 || true
    push_eww
    ;;
  --copy)
    CID="${2:-}"
    python3 - "$CLIP_FILE" "$PINS_FILE" "$CID" <<'PY'
import hashlib, json, subprocess, sys
from pathlib import Path
clip_p, pins_p, cid = Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3]
pool = []
for f in (pins_p, clip_p):
    try:
        pool.extend(json.loads(f.read_text(encoding="utf-8")))
    except Exception:
        pass
for txt in pool:
    if isinstance(txt, str) and hashlib.sha1(txt.encode("utf-8")).hexdigest()[:12] == cid:
        subprocess.run(["wl-copy"], input=txt, text=True)
        subprocess.run(["notify-send", "-u", "low", "Clipboard", "Copied to clipboard"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        break
PY
    ;;
  --copy-img)
    IMG="${2:-}"
    if [[ -f "$IMG" ]] && command -v wl-copy >/dev/null 2>&1; then
      wl-copy < "$IMG" 2>/dev/null || true
      notify-send -u low "Screenshot Copied" "$(basename "$IMG")" >/dev/null 2>&1 || true
    fi
    ;;
  --pin)
    CID="${2:-}"
    python3 - "$CLIP_FILE" "$PINS_FILE" "$CID" <<'PY'
import hashlib, json, sys
from pathlib import Path
clip_p, pins_p, cid = Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3]
items = json.loads(clip_p.read_text(encoding="utf-8")) if clip_p.exists() else []
pins = json.loads(pins_p.read_text(encoding="utf-8")) if pins_p.exists() else []
target = next((t for t in pins + items if isinstance(t, str) and hashlib.sha1(t.encode("utf-8")).hexdigest()[:12] == cid), None)
if target is not None:
    if target in pins:
        pins = [x for x in pins if x != target]
    else:
        pins.insert(0, target)
    pins_p.write_text(json.dumps(pins[:12], ensure_ascii=False), encoding="utf-8")
PY
    push_eww
    ;;
  --delete)
    CID="${2:-}"
    python3 - "$CLIP_FILE" "$PINS_FILE" "$CID" <<'PY'
import hashlib, json, sys
from pathlib import Path
for fp in (Path(sys.argv[1]), Path(sys.argv[2])):
    if fp.exists():
        items = json.loads(fp.read_text(encoding="utf-8"))
        items = [x for x in items if not (isinstance(x, str) and hashlib.sha1(x.encode("utf-8")).hexdigest()[:12] == sys.argv[3])]
        fp.write_text(json.dumps(items, ensure_ascii=False), encoding="utf-8")
PY
    push_eww
    ;;
  --clear)
    echo "[]" > "$CLIP_FILE"
    push_eww
    ;;
  *)
    command -v wl-paste >/dev/null 2>&1 || exit 0
    exec wl-paste --type text --watch "$0" --record
    ;;
esac
