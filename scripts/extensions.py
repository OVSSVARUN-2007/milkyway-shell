#!/usr/bin/env python3
"""Scoped Extension Discovery & Sandboxed Runner for Milkyway Shell v8."""

from __future__ import annotations

import json
import os
import subprocess
import sys
from pathlib import Path

REPO_DIR = Path(__file__).resolve().parents[1]
USER_EXT_DIR = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config")) / "waybar-shell" / "extensions"
ALLOWED_PERMS = {
    "state.read:clock",
    "state.read:media",
    "state.read:telemetry",
    "state.read:weather",
    "notify",
    "launcher.items",
}


def discover_extensions() -> list[dict]:
    found: list[dict] = []
    roots = [
        ("official", REPO_DIR / "extensions" / "official"),
        ("community", REPO_DIR / "extensions" / "community"),
        ("user", USER_EXT_DIR),
    ]
    for tier, root in roots:
        if not root.is_dir():
            continue
        for child in sorted(root.iterdir()):
            mf = child / "manifest.json"
            if not mf.is_file():
                continue
            try:
                data = json.loads(mf.read_text(encoding="utf-8"))
                perms = [str(p) for p in data.get("permissions", [])]
                unknown = [p for p in perms if p not in ALLOWED_PERMS]
                ext_root_res = child.resolve()
                ep_raw = child / str(data.get("entrypoint", "run.py"))
                try:
                    ep_res = ep_raw.resolve()
                    confined = ep_res.is_relative_to(ext_root_res) and not ep_raw.is_symlink()
                except Exception:
                    confined = False
                found.append({
                    "id": str(data.get("id") or child.name),
                    "name": str(data.get("name") or child.name),
                    "version": str(data.get("version") or "0.0.0"),
                    "tier": tier,
                    "description": str(data.get("description") or ""),
                    "permissions": perms,
                    "valid": bool(data.get("id")) and len(unknown) == 0 and confined,
                    "unknown_permissions": unknown,
                    "confined": confined,
                    "path": str(ext_root_res),
                    "entrypoint": str(ep_raw),
                })
            except Exception as exc:
                found.append({
                    "id": child.name,
                    "name": child.name,
                    "version": "?",
                    "tier": tier,
                    "description": f"Invalid manifest: {exc}",
                    "permissions": [],
                    "valid": False,
                    "path": str(child),
                })
    return found


def run_sandboxed(ext_id: str, action: str = "--status") -> dict:
    exts = {e["id"]: e for e in discover_extensions()}
    ext = exts.get(ext_id)
    if not ext:
        return {"ok": False, "error": f"Extension '{ext_id}' not found"}
    if not ext.get("valid"):
        return {"ok": False, "error": "Invalid manifest, disallowed permissions, or path escapes sandbox"}
    ext_root = Path(ext["path"]).resolve()
    ep = Path(ext["entrypoint"])
    ep_res = ep.resolve()
    if not ep_res.is_relative_to(ext_root) or ep.is_symlink():
        return {"ok": False, "error": "Entrypoint escapes extension sandbox"}
    if not ep_res.is_file():
        return {"ok": False, "error": f"Missing entrypoint {ep.name}"}
    clean_env = {
        "PATH": "/usr/bin:/bin",
        "HOME": str(Path.home()),
        "MILKYWAY_EXT_ID": ext["id"],
        "MILKYWAY_EXT_PERMS": ",".join(ext["permissions"]),
    }
    res = subprocess.run(
        [sys.executable, "-B", str(ep), action],
        env=clean_env,
        capture_output=True,
        text=True,
        timeout=3,
    )
    return {"ok": res.returncode == 0, "stdout": res.stdout.strip(), "stderr": res.stderr.strip()}


if __name__ == "__main__":
    args = sys.argv[1:]
    if args and args[0] == "--list":
        print(json.dumps(discover_extensions(), indent=2, ensure_ascii=False))
    elif len(args) >= 2 and args[0] == "--run":
        print(json.dumps(run_sandboxed(args[1], args[2] if len(args) > 2 else "--status"), indent=2))
    else:
        print(json.dumps({"extensions": discover_extensions()}, indent=2, ensure_ascii=False))
