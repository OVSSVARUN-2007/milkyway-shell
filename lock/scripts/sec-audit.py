#!/usr/bin/env python3
"""Local lockscreen intrusion monitor, nonce-verified unlock commit, and post-unlock security summary.

Strictly stores only sanitized metadata (timestamp, event, auth method, reason code).
Never logs passwords, hashes, biometric templates, or security-key secrets.
Directory permissions: 0700. File permissions: 0600.
"""

from __future__ import annotations

import datetime
import json
import os
from pathlib import Path
import secrets
import shutil
import subprocess
import sys
import time

LOCK_DIR = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config")) / "lock"
LOCK_CFG = LOCK_DIR / "config"
STATE_HOME = Path(os.environ.get("XDG_STATE_HOME", Path.home() / ".local" / "state")) / "milkyway-lock"
RUNTIME_DIR = Path(os.environ.get("XDG_RUNTIME_DIR", f"/tmp/milkyway-lock-{os.getuid()}")) / "milkyway-lock"

AUDIT_FILE = STATE_HOME / "auth-audit.jsonl"
STATUS_FILE = STATE_HOME / "auth-state.json"
EXPECTED_NONCE = RUNTIME_DIR / "expected.nonce"
VERIFIED_NONCE = RUNTIME_DIR / "verified.nonce"
STRICT_RUNTIME = RUNTIME_DIR / "strict-privacy"

ALLOWED_EVENTS = {
    "auth_fail", "auth_success", "lock_engage", "crash_recovery",
    "strict_privacy_on", "strict_privacy_off", "device_unavailable",
    "suspend_aborted",
}
ALLOWED_METHODS = {"password", "fingerprint", "fido2", "supervisor", "user", "system"}


def _ensure_secure_dir(p: Path) -> None:
    p.mkdir(parents=True, exist_ok=True)
    try:
        os.chmod(p, 0o700)
    except OSError:
        pass


def _write_secure(p: Path, content: str) -> None:
    _ensure_secure_dir(p.parent)
    tmp = p.with_name(f".{p.name}.{os.getpid()}.tmp")
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    try:
        os.write(fd, content.encode("utf-8"))
    finally:
        os.close(fd)
    os.chmod(tmp, 0o600)
    os.replace(tmp, p)


def _cfg_get(key: str, default: str = "") -> str:
    try:
        for ln in LOCK_CFG.read_text(encoding="utf-8").splitlines():
            s = ln.strip()
            if not s or s.startswith("#") or "=" not in s:
                continue
            k, v = s.split("=", 1)
            if k.strip() == key:
                return v.strip().strip("\"'")
    except OSError:
        pass
    return default


def _retention_days() -> int:
    try:
        return max(1, min(365, int(_cfg_get("audit_retention_days", "30"))))
    except ValueError:
        return 30


def _sanitize_token(raw: str, max_len: int = 36) -> str:
    clean = "".join(ch for ch in (raw or "").lower() if ch.isalnum() or ch in "_-")
    return clean[:max_len] or "unspecified"


def _load_state() -> dict:
    try:
        if STATUS_FILE.exists():
            d = json.loads(STATUS_FILE.read_text(encoding="utf-8"))
            if isinstance(d, dict):
                return d
    except Exception:
        pass
    return {
        "fails_since_unlock": 0,
        "last_fail_ts": 0,
        "last_fail_method": "",
        "last_unlock_ts": 0,
        "last_unlock_method": "",
        "last_summary": {},
    }


def _save_state(st: dict) -> None:
    _write_secure(STATUS_FILE, json.dumps(st, indent=2, ensure_ascii=False) + "\n")


def _append_audit(event: str, method: str, reason: str = "") -> dict:
    ev = event if event in ALLOWED_EVENTS else "auth_fail"
    m = _sanitize_token(method, 20)
    if m not in ALLOWED_METHODS:
        m = "system"
    r = _sanitize_token(reason, 48)
    now = int(time.time())
    iso = datetime.datetime.fromtimestamp(now).astimezone().isoformat(timespec="seconds")
    rec = {"ts": now, "iso": iso, "event": ev, "method": m, "reason": r}

    _ensure_secure_dir(STATE_HOME)
    cutoff = now - (_retention_days() * 86400)
    lines: list[str] = []
    if AUDIT_FILE.exists():
        try:
            for ln in AUDIT_FILE.read_text(encoding="utf-8").splitlines():
                if not ln.strip():
                    continue
                try:
                    obj = json.loads(ln)
                    if int(obj.get("ts", 0)) >= cutoff:
                        lines.append(json.dumps(obj, ensure_ascii=False))
                except Exception:
                    continue
        except OSError:
            pass
    lines.append(json.dumps(rec, ensure_ascii=False))
    lines = lines[-500:]
    _write_secure(AUDIT_FILE, "\n".join(lines) + "\n")
    return rec


def _auth_methods_summary() -> list[str]:
    script = LOCK_DIR / "scripts" / "auth-caps"
    if script.exists():
        try:
            out = subprocess.check_output([str(script)], text=True, stderr=subprocess.DEVNULL, timeout=2)
            d = json.loads(out)
            methods = ["Password"]
            if d.get("fprintActive"):
                methods.append("Fingerprint (fprintd)")
            elif d.get("fprintEnrolled"):
                methods.append("Fingerprint (enrolled, PAM inactive)")
            if d.get("u2fActive"):
                methods.append("Security Key (FIDO2/U2F)")
            elif d.get("u2fModule"):
                methods.append("Security Key (ready)")
            return methods
        except Exception:
            pass
    return ["Password"]


def _strict_active() -> bool:
    return STRICT_RUNTIME.exists() or (_cfg_get("strict_privacy", "false").lower() == "true")


def record_fail(method: str, reason: str) -> dict:
    rec = _append_audit("auth_fail", method, reason)
    st = _load_state()
    st["fails_since_unlock"] = int(st.get("fails_since_unlock", 0)) + 1
    st["last_fail_ts"] = rec["ts"]
    st["last_fail_method"] = rec["method"]
    _save_state(st)
    return lockscreen_summary(st)


def lockscreen_summary(st: dict | None = None) -> dict:
    st = st or _load_state()
    cnt = int(st.get("fails_since_unlock", 0))
    if cnt <= 0:
        msg = ""
    elif cnt == 1:
        msg = "1 unsuccessful unlock attempt"
    else:
        msg = f"{cnt} unsuccessful unlock attempts"
    return {"failsSinceUnlock": cnt, "warningText": msg}


def init_nonce() -> str:
    _ensure_secure_dir(RUNTIME_DIR)
    VERIFIED_NONCE.unlink(missing_ok=True)
    tok = secrets.token_hex(32)
    _write_secure(EXPECTED_NONCE, tok + "\n")
    return tok


def commit_unlock(method: str, provided_nonce: str, disable_strict: bool = False) -> dict:
    expected = ""
    try:
        if EXPECTED_NONCE.exists():
            expected = EXPECTED_NONCE.read_text(encoding="utf-8").strip()
    except OSError:
        expected = ""

    if not expected or not provided_nonce or not secrets.compare_digest(expected, provided_nonce.strip()):
        _append_audit("auth_fail", "supervisor", "invalid_unlock_nonce")
        return {"ok": False, "error": "invalid_nonce"}

    _write_secure(VERIFIED_NONCE, expected + "\n")
    if STRICT_RUNTIME.exists():
        try:
            STRICT_RUNTIME.unlink()
        except OSError:
            pass
    if disable_strict:
        _disable_persistent_strict_privacy()
    summary = on_unlock(method)
    return {"ok": True, "summary": summary}


def _disable_persistent_strict_privacy() -> None:
    if not LOCK_CFG.exists():
        return
    try:
        lines = LOCK_CFG.read_text(encoding="utf-8").splitlines()
        out = []
        changed = False
        for ln in lines:
            if ln.strip().startswith("strict_privacy"):
                out.append("strict_privacy = false")
                changed = True
            else:
                out.append(ln)
        if changed:
            LOCK_CFG.write_text("\n".join(out) + "\n", encoding="utf-8")
            _append_audit("strict_privacy_off", "user", "authenticated")
    except OSError:
        pass


def on_unlock(method: str) -> dict:
    st = _load_state()
    prev_fails = int(st.get("fails_since_unlock", 0))
    last_fail_ts = int(st.get("last_fail_ts", 0))
    last_fail_method = str(st.get("last_fail_method", ""))
    rec = _append_audit("auth_success", method, "pam_verified")

    last_fail_str = ""
    if last_fail_ts > 0:
        last_fail_str = datetime.datetime.fromtimestamp(last_fail_ts).astimezone().strftime("%Y-%m-%d %H:%M:%S")

    methods = _auth_methods_summary()
    summary = {
        "unlockedAt": rec["iso"],
        "unlockedBy": rec["method"],
        "failsSincePrevUnlock": prev_fails,
        "lastFailIso": last_fail_str,
        "lastFailMethod": last_fail_method,
        "activeMethods": methods,
        "strictPrivacy": _strict_active(),
        "graceWarningSec": int(_cfg_get("grace_warning_seconds", "12") or 12),
        "lockTimeoutSec": int(_cfg_get("lock_timeout", "300") or 300),
    }

    st["fails_since_unlock"] = 0
    st["last_unlock_ts"] = rec["ts"]
    st["last_unlock_method"] = rec["method"]
    st["last_summary"] = summary
    _save_state(st)

    show_toast = (_cfg_get("post_unlock_summary", "true").lower() == "true") or prev_fails > 0
    if show_toast and shutil.which("notify-send"):
        urg = "critical" if prev_fails > 0 else "low"
        if prev_fails > 0:
            title = f"Security Alert — {prev_fails} unsuccessful unlock attempt{'s' if prev_fails != 1 else ''}"
            body = f"Last failed attempt: {last_fail_str or 'recent'} ({last_fail_method or 'auth'})\nUnlocked via {rec['method']}"
        else:
            title = "Session Unlocked"
            body = f"Method: {rec['method']} · Auth stack: {', '.join(methods)}"
        subprocess.Popen(
            ["notify-send", "-u", urg, "-a", "Milkyway Lock", title, body],
            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True,
        )
    return summary


def dashboard_data() -> dict:
    st = _load_state()
    cutoff_24h = int(time.time()) - 86400
    recent: list[dict] = []
    fails_24h = 0
    crashes_24h = 0
    if AUDIT_FILE.exists():
        try:
            for ln in AUDIT_FILE.read_text(encoding="utf-8").splitlines()[-60:]:
                if not ln.strip():
                    continue
                try:
                    obj = json.loads(ln)
                    recent.append(obj)
                    if int(obj.get("ts", 0)) >= cutoff_24h:
                        if obj.get("event") == "auth_fail":
                            fails_24h += 1
                        elif obj.get("event") == "crash_recovery":
                            crashes_24h += 1
                except Exception:
                    continue
        except OSError:
            pass
    return {
        "failsSinceUnlock": int(st.get("fails_since_unlock", 0)),
        "fails24h": fails_24h,
        "crashes24h": crashes_24h,
        "lastSummary": st.get("last_summary") or {},
        "activeMethods": _auth_methods_summary(),
        "strictPrivacy": _strict_active(),
        "recentEvents": list(reversed(recent[-12:])),
        "retentionDays": _retention_days(),
    }


def purge_old() -> dict:
    cutoff = int(time.time()) - (_retention_days() * 86400)
    kept = []
    removed = 0
    if AUDIT_FILE.exists():
        for ln in AUDIT_FILE.read_text(encoding="utf-8").splitlines():
            if not ln.strip():
                continue
            try:
                obj = json.loads(ln)
                if int(obj.get("ts", 0)) >= cutoff:
                    kept.append(json.dumps(obj, ensure_ascii=False))
                else:
                    removed += 1
            except Exception:
                removed += 1
        _write_secure(AUDIT_FILE, ("\n".join(kept[-500:]) + "\n") if kept else "")
    return {"ok": True, "kept": len(kept), "removed": removed}


def main() -> int:
    args = sys.argv[1:]
    cmd = args[0] if args else "--dashboard"

    if cmd == "--record-fail":
        method = args[1] if len(args) > 1 else "password"
        reason = args[2] if len(args) > 2 else "failed"
        print(json.dumps(record_fail(method, reason)))
        return 0
    if cmd == "--record-event":
        ev = args[1] if len(args) > 1 else "lock_engage"
        method = args[2] if len(args) > 2 else "system"
        reason = args[3] if len(args) > 3 else ""
        print(json.dumps(_append_audit(ev, method, reason)))
        return 0
    if cmd == "--lockscreen-summary":
        print(json.dumps(lockscreen_summary()))
        return 0
    if cmd == "--init-nonce":
        print(init_nonce())
        return 0
    if cmd == "--commit-unlock":
        method = args[1] if len(args) > 1 else "password"
        nonce = args[2] if len(args) > 2 else os.environ.get("LOCK_AUTH_NONCE", "")
        disable_strict = "--disable-strict" in args
        res = commit_unlock(method, nonce, disable_strict)
        print(json.dumps(res))
        return 0 if res.get("ok") else 1
    if cmd == "--on-unlock":
        method = args[1] if len(args) > 1 else "password"
        print(json.dumps(on_unlock(method)))
        return 0
    if cmd == "--purge":
        print(json.dumps(purge_old()))
        return 0
    if cmd == "--clear":
        _ensure_secure_dir(STATE_HOME)
        _write_secure(AUDIT_FILE, "")
        st = _load_state()
        st["fails_since_unlock"] = 0
        _save_state(st)
        print(json.dumps({"ok": True}))
        return 0

    print(json.dumps(dashboard_data(), indent=2, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
