#!/usr/bin/env python3
"""snapshot.py — Versioned snapshot & atomic rollback manager for Milkyway Shell v7."""

import datetime
import hashlib
import io
import json
import os
import shutil
import subprocess
import sys
import tarfile
import tempfile
from pathlib import Path

REPO_DIR = Path(__file__).resolve().parents[1]
CFG_DIR = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config"))
CACHE_DIR = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")) / "waybar-shell"
DATA_DIR = Path(os.environ.get("XDG_DATA_HOME", Path.home() / ".local" / "share")) / "waybar-shell"
SNAP_DIR = DATA_DIR / "snapshots"

STATE_KEYS = (
    "theme",
    "palette",
    "popup-style",
    "wallpaper-mode",
    "wallpaper-path",
    "tasks.json",
    "local-events.json",
    "notif-muted-apps.json",
)
DATA_KEYS = ("notes.json", "bookmarks.json")


def _sha256_bytes(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def _safe_label(raw: str) -> str:
    return "".join(ch if ch.isalnum() or ch in ("-", "_") else "-" for ch in raw.strip()).strip("-")[:32]


def create_snapshot(label: str = "") -> Path:
    SNAP_DIR.mkdir(parents=True, exist_ok=True)
    os.chmod(SNAP_DIR, 0o700)
    ts = datetime.datetime.now().strftime("%Y%m%d-%H%M%S")
    tag = _safe_label(label)
    fname = f"snap-{ts}-{tag}.tar.gz" if tag else f"snap-{ts}.tar.gz"
    dest = SNAP_DIR / fname
    tmp = SNAP_DIR / f".{fname}.tmp"

    files_meta = {}
    ver = "7.0.0"
    vfile = REPO_DIR / "VERSION"
    if vfile.exists():
        ver = vfile.read_text(encoding="utf-8").strip()

    def add_bytes(tf: tarfile.TarFile, arcname: str, data: bytes) -> None:
        ti = tarfile.TarInfo(name=arcname)
        ti.size = len(data)
        ti.mode = 0o600
        ti.mtime = int(datetime.datetime.now().timestamp())
        tf.addfile(ti, io.BytesIO(data))
        files_meta[arcname] = _sha256_bytes(data)

    with tarfile.open(tmp, "w:gz") as tf:
        cfg_file = CFG_DIR / "waybar-shell" / "config.json"
        if cfg_file.exists():
            add_bytes(tf, "config/waybar-shell/config.json", cfg_file.read_bytes())
        lock_file = CFG_DIR / "lock" / "config"
        if lock_file.exists():
            add_bytes(tf, "config/lock/config", lock_file.read_bytes())
        for fk in STATE_KEYS:
            p = CACHE_DIR / fk
            if p.exists():
                add_bytes(tf, f"cache/waybar-shell/{fk}", p.read_bytes())
        for dk in DATA_KEYS:
            p = DATA_DIR / dk
            if p.exists():
                add_bytes(tf, f"data/waybar-shell/{dk}", p.read_bytes())
        manifest = json.dumps(
            {
                "created_at": datetime.datetime.now().isoformat(),
                "version": ver,
                "label": tag or "manual",
                "files": files_meta,
            },
            indent=2,
        ).encode("utf-8")
        add_bytes(tf, "MANIFEST.json", manifest)

    os.chmod(tmp, 0o600)
    os.replace(tmp, dest)
    return dest


def list_snapshots() -> list[dict]:
    if not SNAP_DIR.exists():
        return []
    out = []
    for p in sorted(SNAP_DIR.glob("snap-*.tar.gz"), key=lambda x: x.stat().st_mtime, reverse=True):
        meta = {"name": p.name, "path": str(p), "size": p.stat().st_size, "created_at": "", "version": "", "label": ""}
        try:
            with tarfile.open(p, "r:gz") as tf:
                m = tf.extractfile("MANIFEST.json")
                if m:
                    parsed = json.loads(m.read().decode("utf-8"))
                    meta["created_at"] = parsed.get("created_at", "")
                    meta["version"] = parsed.get("version", "")
                    meta["label"] = parsed.get("label", "")
        except Exception:
            pass
        out.append(meta)
    return out


def resolve_snapshot(target: str) -> Path | None:
    if not target or target == "latest":
        snaps = list_snapshots()
        return Path(snaps[0]["path"]) if snaps else None
    p = Path(target)
    if p.exists():
        return p
    cand = SNAP_DIR / target
    if cand.exists():
        return cand
    if not target.endswith(".tar.gz"):
        cand2 = SNAP_DIR / f"{target}.tar.gz"
        if cand2.exists():
            return cand2
    return None


def restore_snapshot(target: str) -> tuple[bool, str]:
    snap = resolve_snapshot(target)
    if not snap:
        return False, f"Snapshot not found: {target}"

    # Safety backup before overwriting active state
    safety = create_snapshot("pre-restore")

    with tempfile.TemporaryDirectory() as td:
        td_p = Path(td).resolve()
        with tarfile.open(snap, "r:gz") as tf:
            safe_members = []
            for member in tf.getmembers():
                if not member.isfile():
                    continue
                if member.name.startswith("/") or ".." in Path(member.name).parts:
                    return False, f"Unsafe path in snapshot: {member.name}"
                dest_res = (td_p / member.name).resolve()
                if not dest_res.is_relative_to(td_p):
                    return False, f"Path escape in snapshot: {member.name}"
                safe_members.append(member)
            try:
                tf.extractall(td_p, members=safe_members, filter="data")
            except TypeError:
                tf.extractall(td_p, members=safe_members)

        man_p = td_p / "MANIFEST.json"
        if man_p.exists():
            manifest = json.loads(man_p.read_text(encoding="utf-8"))
            for rel, expected_sha in (manifest.get("files") or {}).items():
                if rel == "MANIFEST.json":
                    continue
                fp = td_p / rel
                if not fp.exists() or _sha256_bytes(fp.read_bytes()) != expected_sha:
                    return False, f"Checksum mismatch in {rel}"

        restored_cfg = td_p / "config" / "waybar-shell" / "config.json"
        if restored_cfg.exists():
            dst = CFG_DIR / "waybar-shell" / "config.json"
            dst.parent.mkdir(parents=True, exist_ok=True)
            tmp = dst.with_suffix(".json.tmp")
            tmp.write_bytes(restored_cfg.read_bytes())
            os.chmod(tmp, 0o600)
            os.replace(tmp, dst)

        restored_lock = td_p / "config" / "lock" / "config"
        if restored_lock.exists():
            dst = CFG_DIR / "lock" / "config"
            dst.parent.mkdir(parents=True, exist_ok=True)
            tmp = dst.with_suffix(".tmp")
            tmp.write_bytes(restored_lock.read_bytes())
            os.chmod(tmp, 0o644)
            os.replace(tmp, dst)

        for src_dir, dst_dir in (
            (td_p / "cache" / "waybar-shell", CACHE_DIR),
            (td_p / "data" / "waybar-shell", DATA_DIR),
        ):
            if src_dir.exists():
                dst_dir.mkdir(parents=True, exist_ok=True)
                for item in src_dir.iterdir():
                    shutil.copy2(item, dst_dir / item.name)

    gen = CFG_DIR / "waybar" / "scripts" / "generate-colors.sh"
    if gen.exists():
        subprocess.run([str(gen)], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    return True, f"Restored {snap.name} (safety snapshot: {safety.name})"


def main():
    cmd = sys.argv[1] if len(sys.argv) > 1 else "list"
    if cmd == "create":
        lbl = sys.argv[2] if len(sys.argv) > 2 else ""
        out = create_snapshot(lbl)
        print(f"Snapshot created: {out}")
    elif cmd == "list":
        as_json = "--json" in sys.argv[2:]
        snaps = list_snapshots()
        if as_json:
            print(json.dumps(snaps, indent=2))
        elif not snaps:
            print("No snapshots found.")
        else:
            for s in snaps:
                kb = max(1, s["size"] // 1024)
                print(f"{s['name']:42s}  v{s['version'] or '?':6s}  {kb:4d} KB  {s['label']}")
    elif cmd == "restore":
        target = sys.argv[2] if len(sys.argv) > 2 else "latest"
        ok, msg = restore_snapshot(target)
        print(msg, file=sys.stdout if ok else sys.stderr)
        raise SystemExit(0 if ok else 1)
    else:
        print("Usage: snapshot.py [create [label] | list [--json] | restore [name|latest]]", file=sys.stderr)
        raise SystemExit(1)


if __name__ == "__main__":
    main()
