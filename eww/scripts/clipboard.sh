#!/usr/bin/env bash
# clipboard.sh — Wayland clipboard daemon with pinned snippets, sensitive secret/OTP auto-expiry, multiline count & screenshots.

set -euo pipefail

SCRIPTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/waybar-shell"
mkdir -p "$STATE_DIR"
CLIP_FILE="$STATE_DIR/clipboard.json"
PINS_FILE="$STATE_DIR/clipboard-pins.json"
TTL_FILE="$STATE_DIR/clipboard-ttl.json"
QUERY_FILE="$STATE_DIR/clipboard-query"
SHELL_CFG="$SCRIPTS_DIR/shell-config.py"

[[ -f "$CLIP_FILE" ]] || { echo "[]" > "$CLIP_FILE"; chmod 600 "$CLIP_FILE" 2>/dev/null || true; }
[[ -f "$PINS_FILE" ]] || { echo "[]" > "$PINS_FILE"; chmod 600 "$PINS_FILE" 2>/dev/null || true; }
[[ -f "$TTL_FILE" ]] || { echo "{}" > "$TTL_FILE"; chmod 600 "$TTL_FILE" 2>/dev/null || true; }

prune_expired_and_export() {
  local query=""
  [[ -f "$QUERY_FILE" ]] && query="$(<"$QUERY_FILE")"
  python3 - "$CLIP_FILE" "$PINS_FILE" "$TTL_FILE" "$SHELL_CFG" "$query" <<'PY'
import hashlib, json, os, subprocess, sys, time
from pathlib import Path

clip_p, pins_p, ttl_p, cfg_p = Path(sys.argv[1]), Path(sys.argv[2]), Path(sys.argv[3]), Path(sys.argv[4])
q = sys.argv[5].strip().lower()

ttl_sec = 60
auto_exp = True
if cfg_p.exists():
    try:
        c = json.loads(subprocess.check_output([sys.executable, str(cfg_p)], text=True, stderr=subprocess.DEVNULL)).get("clipboard", {})
        ttl_sec = max(10, int(c.get("sensitive_ttl_sec", 60)))
        auto_exp = bool(c.get("auto_expire_sensitive", True))
    except Exception:
        pass

def atomic_json(path: Path, data):
    tmp = path.with_suffix(".json.tmp")
    tmp.write_text(json.dumps(data, ensure_ascii=False), encoding="utf-8")
    os.chmod(tmp, 0o600)
    os.replace(tmp, path)

try:
    items = json.loads(clip_p.read_text(encoding="utf-8"))
    if not isinstance(items, list):
        items = []
except Exception:
    items = []
try:
    pins = json.loads(pins_p.read_text(encoding="utf-8"))
    if not isinstance(pins, list):
        pins = []
except Exception:
    pins = []
try:
    ttl_map = json.loads(ttl_p.read_text(encoding="utf-8"))
    if not isinstance(ttl_map, dict):
        ttl_map = {}
except Exception:
    ttl_map = {}

now_t = time.time()
expired_ids = set()
if auto_exp:
    new_ttl = {}
    for cid, meta in ttl_map.items():
        if isinstance(meta, dict) and (now_t - float(meta.get("ts", 0))) > ttl_sec:
            expired_ids.add(cid)
        else:
            new_ttl[cid] = meta
    if expired_ids:
        items = [x for x in items if isinstance(x, str) and hashlib.sha1(x.encode("utf-8")).hexdigest()[:12] not in expired_ids]
        atomic_json(clip_p, items)
        atomic_json(ttl_p, new_ttl)
    ttl_map = new_ttl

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
    is_sens = cid in ttl_map
    line_cnt = len(txt.splitlines())
    if is_sens:
        preview = "•••••• (sensitive · auto-expires)"
    else:
        one_line = " ".join(txt.splitlines()).strip()
        preview = (one_line[:44] + "…") if len(one_line) > 45 else one_line
        if line_cnt > 1:
            preview = f"[{line_cnt}L] {preview[:39]}"
    entries.append({
        "id": cid,
        "preview": preview,
        "pinned": txt in pin_set,
        "sensitive": is_sens,
        "lines": line_cnt,
    })

shots_dir = Path.home() / "Pictures" / "Screenshots"
shots = []
if shots_dir.exists():
    for sp in sorted(shots_dir.glob("*.png"), key=lambda x: x.stat().st_mtime, reverse=True)[:4]:
        shots.append({"name": sp.name, "path": str(sp)})

print(json.dumps({"entries": entries[:20], "shots": shots}, ensure_ascii=False))
PY
}

push_eww() {
  local data
  data="$(prune_expired_and_export)"
  command -v eww >/dev/null 2>&1 && pgrep -x 'eww(-wayland|-x11)?' >/dev/null 2>&1 || return 0
  eww update \
    clip_items_json="$(jq -c '.entries' <<<"$data")" \
    clip_shots_json="$(jq -c '.shots' <<<"$data")" >/dev/null 2>&1 || true
}

case "${1:-}" in
  --record)
    python3 - "$CLIP_FILE" "$TTL_FILE" "$SHELL_CFG" <<'PY'
import hashlib, json, os, re, subprocess, sys, time
from pathlib import Path

p, ttl_p, cfg_p = Path(sys.argv[1]), Path(sys.argv[2]), Path(sys.argv[3])
txt = sys.stdin.read().strip()
if not txt or len(txt) > 8192:
    raise SystemExit
# Never persist raw private key blocks on disk
if re.search(r"-----BEGIN [A-Z0-9 ]*PRIVATE KEY-----", txt):
    raise SystemExit

max_items = 40
if cfg_p.exists():
    try:
        c = json.loads(subprocess.check_output([sys.executable, str(cfg_p)], text=True, stderr=subprocess.DEVNULL)).get("clipboard", {})
        max_items = max(10, min(100, int(c.get("max_items", 40))))
    except Exception:
        pass

is_sensitive = bool(
    re.match(r"^(?:sk-[A-Za-z0-9_-]{16,}|AIza[0-9A-Za-z_-]{20,}|ghp_[0-9A-Za-z]{20,}|[0-9]{6})$", txt)
    or re.search(r"(?:bearer\s+[A-Za-z0-9._-]{20,}|password\s*[:=])", txt, re.IGNORECASE)
)

try:
    items = json.loads(p.read_text(encoding="utf-8"))
    if not isinstance(items, list):
        items = []
except Exception:
    items = []
items = [x for x in items if x != txt]
items.insert(0, txt)

tmp = p.with_suffix(".json.tmp")
tmp.write_text(json.dumps(items[:max_items], ensure_ascii=False), encoding="utf-8")
os.chmod(tmp, 0o600)
os.replace(tmp, p)

if is_sensitive:
    cid = hashlib.sha1(txt.encode("utf-8")).hexdigest()[:12]
    try:
        ttl_map = json.loads(ttl_p.read_text(encoding="utf-8")) if ttl_p.exists() else {}
    except Exception:
        ttl_map = {}
    ttl_map[cid] = {"ts": time.time(), "sensitive": True}
    tmp_t = ttl_p.with_suffix(".json.tmp")
    tmp_t.write_text(json.dumps(ttl_map, ensure_ascii=False), encoding="utf-8")
    os.chmod(tmp_t, 0o600)
    os.replace(tmp_t, ttl_p)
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
import hashlib, json, os, sys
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
    tmp = pins_p.with_suffix(".json.tmp")
    tmp.write_text(json.dumps(pins[:12], ensure_ascii=False), encoding="utf-8")
    os.chmod(tmp, 0o600)
    os.replace(tmp, pins_p)
PY
    push_eww
    ;;
  --delete)
    CID="${2:-}"
    python3 - "$CLIP_FILE" "$PINS_FILE" "$CID" <<'PY'
import hashlib, json, os, sys
from pathlib import Path
for fp in (Path(sys.argv[1]), Path(sys.argv[2])):
    if fp.exists():
        items = json.loads(fp.read_text(encoding="utf-8"))
        items = [x for x in items if not (isinstance(x, str) and hashlib.sha1(x.encode("utf-8")).hexdigest()[:12] == sys.argv[3])]
        tmp = fp.with_suffix(".json.tmp")
        tmp.write_text(json.dumps(items, ensure_ascii=False), encoding="utf-8")
        os.chmod(tmp, 0o600)
        os.replace(tmp, fp)
PY
    push_eww
    ;;
  --clear)
    echo "[]" > "$CLIP_FILE"
    echo "{}" > "$TTL_FILE"
    push_eww
    ;;
  *)
    command -v wl-paste >/dev/null 2>&1 || exit 0
    exec wl-paste --type text --watch "$0" --record
    ;;
esac
