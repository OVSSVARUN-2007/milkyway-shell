#!/usr/bin/env python3
"""ai-assist.py — Streaming Ollama/Cloud AI assistant with multi-turn chat, clipboard/OCR context & safe command preview."""

import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import urllib.parse
import urllib.request
from pathlib import Path

CFG_FILE = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config")) / "waybar-shell" / "config.json"
CACHE_DIR = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")) / "waybar-shell"
CHAT_FILE = CACHE_DIR / "ai-chat.json"

DESTRUCTIVE_RE = re.compile(
    r"\b(rm\s+-[a-zA-Z]*[rf]|mkfs|dd\s+|wipefs|fdisk|parted|shred|shutdown|reboot|poweroff|chmod\s+(?:-R|777\s+/)|chown\s+-R)\b|>\s*/dev/|>\s*/etc/|:\(\)\s*\{|(?:curl|wget|base64)[^|\n]*\|\s*(?:sudo\s+)?(?:bash|sh|zsh|python\d*)",
    re.IGNORECASE,
)
MEDIUM_RE = re.compile(
    r"\b(sudo|pacman\s+-[SRU]|dnf|apt|systemctl\s+(?:restart|stop|disable|mask)|nmcli|kill|pkill|env\s+rm)\b|\$\(|`",
    re.IGNORECASE,
)


def classify_command(cmd: str) -> dict:
    s = cmd.strip()
    if DESTRUCTIVE_RE.search(s):
        return {"risk": "HIGH", "reason": "Modifies/deletes files, disks, permissions, or system power state", "confirm_word": "CONFIRM"}
    if MEDIUM_RE.search(s):
        return {"risk": "MEDIUM", "reason": "Requires elevated privileges or modifies services/packages/network", "confirm_word": "y"}
    return {"risk": "LOW", "reason": "Read-only or non-destructive local command", "confirm_word": "y"}


def load_ai_cfg() -> dict:
    try:
        return json.loads(CFG_FILE.read_text(encoding="utf-8")).get("ai", {}) or {}
    except Exception:
        return {}


def load_chat() -> list[dict]:
    try:
        data = json.loads(CHAT_FILE.read_text(encoding="utf-8"))
        return data[-12:] if isinstance(data, list) else []
    except Exception:
        return []


def save_chat(msgs: list[dict]) -> None:
    CACHE_DIR.mkdir(parents=True, exist_ok=True)
    tmp = CHAT_FILE.with_suffix(".json.tmp")
    tmp.write_text(json.dumps(msgs[-16:], ensure_ascii=False, indent=2), encoding="utf-8")
    os.chmod(tmp, 0o600)
    os.replace(tmp, CHAT_FILE)


def capture_ocr_text() -> str:
    if not (shutil.which("grim") and shutil.which("tesseract")):
        return ""
    with tempfile.NamedTemporaryFile(suffix=".png", delete=False) as tf:
        img = Path(tf.name)
    try:
        if shutil.which("slurp"):
            geom = subprocess.check_output(["slurp"], text=True, stderr=subprocess.DEVNULL).strip()
            if geom:
                subprocess.check_call(["grim", "-g", geom, str(img)], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            else:
                subprocess.check_call(["grim", str(img)], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        else:
            subprocess.check_call(["grim", str(img)], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        txt = subprocess.check_output(["tesseract", str(img), "stdout"], text=True, stderr=subprocess.DEVNULL).strip()
        return txt[:2400]
    except Exception:
        return ""
    finally:
        img.unlink(missing_ok=True)


def query_stream_ollama(ollama_url: str, model: str, messages: list[dict], stream: bool = True) -> tuple[str, str]:
    url = f"{ollama_url}/api/chat"
    payload = json.dumps({"model": model, "messages": messages, "stream": stream}).encode("utf-8")
    req = urllib.request.Request(url, data=payload, headers={"Content-Type": "application/json"})
    chunks: list[str] = []
    with urllib.request.urlopen(req, timeout=30) as resp:
        if not stream:
            d = json.loads(resp.read().decode("utf-8"))
            txt = (d.get("message") or {}).get("content") or ""
            return model, txt.strip()
        for raw_line in resp:
            ln = raw_line.decode("utf-8", errors="ignore").strip()
            if not ln:
                continue
            try:
                obj = json.loads(ln)
            except Exception:
                continue
            piece = (obj.get("message") or {}).get("content") or ""
            if piece:
                sys.stdout.write(piece)
                sys.stdout.flush()
                chunks.append(piece)
            if obj.get("done"):
                break
    if chunks:
        print()
    return model, "".join(chunks).strip()


def pick_ollama_model(ollama_url: str, configured: str) -> str:
    if configured:
        return configured
    try:
        with urllib.request.urlopen(f"{ollama_url}/api/tags", timeout=3) as r:
            models = [m.get("name", "") for m in (json.loads(r.read().decode("utf-8")).get("models") or [])]
        return next((m for m in models if m), "")
    except Exception:
        return ""


def ask(question: str, use_clip: bool = False, use_ocr: bool = False, stream: bool = True) -> int:
    cfg = load_ai_cfg()
    provider = str(cfg.get("provider", "auto")).lower()
    api_key = str(cfg.get("api_key", "")).strip()
    model = str(cfg.get("model", "")).strip()
    ollama_url = str(cfg.get("ollama_url", "http://127.0.0.1:11434")).rstrip("/")

    ctx_parts = []
    if use_clip and shutil.which("wl-paste"):
        try:
            c_txt = subprocess.check_output(["wl-paste", "--no-newline"], text=True, stderr=subprocess.DEVNULL, timeout=1)[:1600]
            if c_txt.strip():
                ctx_parts.append(f"Clipboard context:\n{c_txt.strip()}")
        except Exception:
            pass
    if use_ocr:
        ocr_txt = capture_ocr_text()
        if ocr_txt:
            ctx_parts.append(f"Screen OCR context:\n{ocr_txt}")

    user_msg = ("\n\n".join(ctx_parts) + "\n\n" + question).strip() if ctx_parts else question
    history = load_chat()
    msgs = [{"role": "system", "content": "You are Milkyway AI for Arch Linux/Hyprland. Be concise, accurate, and wrap suggested shell commands in ```bash blocks."}]
    msgs.extend(history)
    msgs.append({"role": "user", "content": user_msg})

    # Prefer local Ollama when reachable in auto mode or explicit ollama
    if provider in ("auto", "ollama"):
        om = pick_ollama_model(ollama_url, model)
        if om:
            try:
                used_m, ans = query_stream_ollama(ollama_url, om, msgs, stream=stream)
                if ans:
                    save_chat(history + [{"role": "user", "content": question}, {"role": "assistant", "content": ans}])
                    return 0
            except Exception as exc:
                if provider == "ollama":
                    print(f"Ollama error: {exc}", file=sys.stderr)
                    return 1

    # Fallback cloud APIs if keys are configured (send key via header, never in URL)
    gemini_key = os.environ.get("GEMINI_API_KEY", "") or (api_key if provider == "gemini" or api_key.startswith("AIza") else "")
    if provider in ("auto", "gemini") and gemini_key:
        gm = re.sub(r"[^a-zA-Z0-9._-]", "", model or "gemini-2.5-flash") or "gemini-2.5-flash"
        url = f"https://generativelanguage.googleapis.com/v1beta/models/{gm}:generateContent"
        payload = json.dumps({"contents": [{"parts": [{"text": user_msg}]}]}).encode("utf-8")
        try:
            req = urllib.request.Request(
                url,
                data=payload,
                headers={"Content-Type": "application/json", "x-goog-api-key": gemini_key},
            )
            with urllib.request.urlopen(req, timeout=15) as r:
                txt = json.loads(r.read().decode("utf-8"))["candidates"][0]["content"]["parts"][0]["text"].strip()
            print(txt)
            save_chat(history + [{"role": "user", "content": question}, {"role": "assistant", "content": txt}])
            return 0
        except Exception as exc:
            err_s = re.sub(r"key=[^&\s]+", "key=[REDACTED]", str(exc))
            print(f"Gemini error: {err_s}", file=sys.stderr)
            return 1

    print("No local Ollama server running and no cloud API key configured.", file=sys.stderr)
    return 1


def safe_exec_interactive(cmd: str) -> int:
    info = classify_command(cmd)
    print(f"Command : {cmd}")
    print(f"Risk    : {info['risk']} — {info['reason']}")
    if info["risk"] == "HIGH":
        ans = input("Type CONFIRM to execute this high-risk command: ").strip()
        if ans != "CONFIRM":
            print("Aborted cleanly.")
            return 1
    else:
        ans = input("Run this command? [y/N]: ").strip().lower()
        if ans != "y":
            print("Cancelled.")
            return 1
    proc = subprocess.run(["bash", "-c", cmd])
    return proc.returncode


def main() -> None:
    args = sys.argv[1:]
    if not args:
        print("Usage: ai-assist.py [--clip] [--ocr] [--no-stream] [--clear-chat] [--classify <cmd>] [--run <cmd>] <question>")
        raise SystemExit(0)
    if args[0] == "--clear-chat":
        CHAT_FILE.unlink(missing_ok=True)
        print("Cleared Milkyway AI conversation history.")
        return
    if args[0] == "--classify" and len(args) > 1:
        print(json.dumps(classify_command(" ".join(args[1:])), indent=2))
        return
    if args[0] == "--run" and len(args) > 1:
        raise SystemExit(safe_exec_interactive(" ".join(args[1:])))

    use_clip = "--clip" in args
    use_ocr = "--ocr" in args
    stream = "--no-stream" not in args
    q_parts = [a for a in args if a not in ("--clip", "--ocr", "--no-stream")]
    raise SystemExit(ask(" ".join(q_parts), use_clip=use_clip, use_ocr=use_ocr, stream=stream))


if __name__ == "__main__":
    main()
