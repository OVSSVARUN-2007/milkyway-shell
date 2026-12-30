#!/usr/bin/env bash
# updates.sh — Distro-linked package + Milkyway Shell update checker & 1-click `milkyway update` launcher.

set -euo pipefail

export PATH="$HOME/.local/bin:$HOME/.cargo/bin:$PATH"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/../.." && pwd)"
STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/waybar-shell"
mkdir -p "$STATE_DIR"
CACHE_FILE="$STATE_DIR/updates.json"

fetch_updates() {
  python3 - "$CACHE_FILE" "${1:-0}" "$REPO_DIR" <<'PY'
import json, os, shutil, subprocess, sys, time
from pathlib import Path

cache_file = Path(sys.argv[1])
force = sys.argv[2] == "1"
repo_dir = Path(sys.argv[3])

if not force and cache_file.exists():
    try:
        d = json.loads(cache_file.read_text(encoding="utf-8"))
        if (time.time() - d.get("ts", 0)) < 10800 and "distro" in d:
            print(json.dumps(d))
            raise SystemExit
    except Exception:
        pass

def detect_distro():
    os_id, os_like, os_variant = "", "", ""
    os_file = os.environ.get("MILKYWAY_OS_RELEASE", "")
    candidates = [Path(os_file)] if os_file else [Path("/etc/os-release"), Path("/usr/lib/os-release")]
    for p in candidates:
        if p.is_file():
            for line in p.read_text(encoding="utf-8", errors="ignore").splitlines():
                if "=" not in line or line.lstrip().startswith("#"):
                    continue
                k, _, v = line.partition("=")
                v = v.strip().strip('"').strip("'").lower()
                if k.strip() == "ID":
                    os_id = v
                elif k.strip() == "ID_LIKE":
                    os_like = v
                elif k.strip() == "VARIANT_ID":
                    os_variant = v
            break
    if os_id == "fedora" and os_variant in ("silverblue", "kinoite", "sericea", "onyx", "sway-atomic", "bazzite"):
        return os_id, "fedora-atomic"
    if os_id in ("arch", "archlinux", "omarchy", "cachyos", "endeavouros", "manjaro", "garuda", "artix") or "arch" in os_like.split():
        return os_id or "arch", "arch"
    if os_id in ("bazzite", "silverblue", "kinoite", "sericea", "aurora", "bluefin", "fedora-atomic"):
        return os_id, "fedora-atomic"
    if os_id in ("fedora", "nobara", "rhel", "centos", "rocky", "almalinux") or any(x in os_like.split() for x in ("fedora", "rhel")):
        if shutil.which("rpm-ostree") and not shutil.which("dnf"):
            return os_id or "fedora", "fedora-atomic"
        return os_id or "fedora", "fedora"
    if os_id in ("debian", "ubuntu", "pop", "pop_os", "linuxmint", "mint", "kali", "zorin", "elementary", "devuan") or any(x in os_like.split() for x in ("debian", "ubuntu")):
        return os_id or "debian", "debian"
    if os_id.startswith("opensuse") or "suse" in os_like:
        return os_id or "opensuse", "opensuse"
    if os_id == "void":
        return "void", "void"
    if os_id == "alpine":
        return "alpine", "alpine"
    if os_id in ("gentoo", "funtoo", "calculate") or "gentoo" in os_like.split():
        return os_id or "gentoo", "gentoo"
    if os_id == "nixos":
        return "nixos", "nixos"
    return os_id or "linux", "unknown"

distro, family = detect_distro()
manager = family
repo_pkgs, aur_pkgs, shell_pkgs = [], [], []

if family == "arch" or shutil.which("checkupdates") or shutil.which("pacman"):
    mgrs = []
    if shutil.which("checkupdates"):
        mgrs.append("pacman")
        try:
            out = subprocess.check_output(["checkupdates"], text=True, stderr=subprocess.DEVNULL, timeout=15)
            repo_pkgs = [l.strip() for l in out.splitlines() if l.strip()]
        except Exception:
            pass
    if shutil.which("yay"):
        mgrs.append("AUR(yay)")
        try:
            out = subprocess.check_output(["yay", "-Qua"], text=True, stderr=subprocess.DEVNULL, timeout=15)
            aur_pkgs = [l.strip() for l in out.splitlines() if l.strip()]
        except Exception:
            pass
    elif shutil.which("paru"):
        mgrs.append("AUR(paru)")
        try:
            out = subprocess.check_output(["paru", "-Qua"], text=True, stderr=subprocess.DEVNULL, timeout=15)
            aur_pkgs = [l.strip() for l in out.splitlines() if l.strip()]
        except Exception:
            pass
    manager = "+".join(mgrs) if mgrs else "pacman"
elif family == "fedora-atomic" or (shutil.which("rpm-ostree") and not shutil.which("dnf")):
    manager = "rpm-ostree"
    try:
        out = subprocess.check_output(["rpm-ostree", "upgrade", "--check"], text=True, stderr=subprocess.DEVNULL, timeout=15)
        repo_pkgs = [l.strip() for l in out.splitlines() if l.strip() and (":" in l or "->" in l)]
    except Exception:
        pass
elif family == "fedora" or shutil.which("dnf"):
    manager = "dnf"
    try:
        p = subprocess.run(["dnf", "check-update", "-q", "-C"], capture_output=True, text=True, timeout=15)
        if p.returncode == 100:
            repo_pkgs = [
                l.strip() for l in p.stdout.splitlines()
                if l.strip() and not l.startswith("Obsoleting") and not l.startswith("Security:")
            ]
    except Exception:
        pass
elif family == "debian" or (shutil.which("apt-get") and shutil.which("apt")):
    manager = "apt"
    try:
        out = subprocess.check_output(["apt", "list", "--upgradable"], text=True, stderr=subprocess.DEVNULL, timeout=15)
        repo_pkgs = [
            l.strip() for l in out.splitlines()
            if l.strip() and not l.startswith("Listing") and "/" in l
        ]
    except Exception:
        pass
elif family == "opensuse" or shutil.which("zypper"):
    manager = "zypper"
    try:
        out = subprocess.check_output(["zypper", "--non-interactive", "lu"], text=True, stderr=subprocess.DEVNULL, timeout=15)
        repo_pkgs = [l.strip() for l in out.splitlines() if l.strip().startswith("v |")]
    except Exception:
        pass
elif family == "void" or shutil.which("xbps-install"):
    manager = "xbps"
    try:
        out = subprocess.check_output(["xbps-install", "-Sun"], text=True, stderr=subprocess.DEVNULL, timeout=15)
        repo_pkgs = [l.strip() for l in out.splitlines() if l.strip()]
    except Exception:
        pass
elif family == "alpine" or shutil.which("apk"):
    manager = "apk"
    try:
        out = subprocess.check_output(["apk", "version", "-l", "<"], text=True, stderr=subprocess.DEVNULL, timeout=15)
        repo_pkgs = [l.strip() for l in out.splitlines() if l.strip() and not l.startswith("Installed:")]
    except Exception:
        pass
elif family == "gentoo" or shutil.which("emerge"):
    manager = "emerge"
    try:
        out = subprocess.check_output(["emerge", "-puq", "@world"], text=True, stderr=subprocess.DEVNULL, timeout=15)
        repo_pkgs = [l.strip() for l in out.splitlines() if l.strip().startswith("[ebuild")]
    except Exception:
        pass

# Check Milkyway Shell upstream git updates cleanly (fetch only on explicit refresh)
if (repo_dir / ".git").exists() and shutil.which("git"):
    try:
        has_up = subprocess.run(
            ["git", "-C", str(repo_dir), "rev-parse", "--abbrev-ref", "@{u}"],
            capture_output=True, text=True, timeout=4
        )
        if has_up.returncode == 0:
            if force:
                subprocess.run(["git", "-C", str(repo_dir), "fetch", "--quiet"], stderr=subprocess.DEVNULL, timeout=10)
            log_out = subprocess.check_output(
                ["git", "-C", str(repo_dir), "log", "--oneline", "HEAD..@{u}"],
                text=True, stderr=subprocess.DEVNULL, timeout=4
            )
            shell_pkgs = [f"[milkyway] {l.strip()}" for l in log_out.splitlines() if l.strip()]
    except Exception:
        pass

total = len(repo_pkgs) + len(aur_pkgs) + len(shell_pkgs)
preview = (shell_pkgs[:3] + repo_pkgs + aur_pkgs)[:8]
res = {
    "ts": time.time(),
    "distro": distro,
    "family": family,
    "manager": manager,
    "count": total,
    "repo": len(repo_pkgs),
    "aur": len(aur_pkgs),
    "shell": len(shell_pkgs),
    "preview": preview,
}
cache_file.write_text(json.dumps(res), encoding="utf-8")
print(json.dumps(res))
PY
}

push_eww() {
  local data="$1"
  command -v eww >/dev/null 2>&1 && pgrep -x 'eww(-wayland|-x11)?' >/dev/null 2>&1 || return 0
  eww update updates_count="$(jq -r '.count' <<<"$data")" >/dev/null 2>&1 || true
}

case "${1:-}" in
  --bar)
    DATA="$(fetch_updates 0)"
    CNT="$(jq -r '.count' <<<"$DATA")"
    push_eww "$DATA"
    if [[ "$CNT" -gt 0 ]]; then
      TIP="$(jq -r '(
        "Updates (" + .distro + " · " + .manager + "): "
        + (.repo|tostring) + " repo"
        + (if .aur > 0 then ", " + (.aur|tostring) + " AUR" else "" end)
        + (if (.shell // 0) > 0 then ", " + (.shell|tostring) + " Milkyway" else "" end)
        + "\n" + (.preview | join("\n"))
        + "\nLeft: Update System &amp; Milkyway Shell · Right: Refresh"
      )' <<<"$DATA" 2>/dev/null | sed 's/& /\&amp; /g' || echo "Updates: $CNT")"
      jq -cn --arg text "󰏗 $CNT" --arg tip "$TIP" '{text: $text, class: "pending", tooltip: $tip}' 2>/dev/null || true
    else
      echo '{"text":"","class":"hidden"}'
    fi
    ;;
  --json)
    fetch_updates 0
    ;;
  --refresh)
    DATA="$(fetch_updates 1)"
    push_eww "$DATA"
    pgrep -x waybar >/dev/null 2>&1 && pkill -RTMIN+11 -x waybar >/dev/null 2>&1 || true
    ;;
  --run)
    rm -f "$CACHE_FILE"
    setsid -f bash -c '
      export PATH="$HOME/.local/bin:$HOME/.cargo/bin:$PATH"
      ~/.config/eww/scripts/popup-toggle.sh --close-all >/dev/null 2>&1 || true
      UPD_CMD="milkyway update"
      command -v milkyway >/dev/null 2>&1 || UPD_CMD="'"$REPO_DIR"'/scripts/update.sh"
      for term in kitty alacritty foot wezterm ghostty gnome-terminal xfce4-terminal; do
        if command -v "$term" >/dev/null 2>&1; then
          case "$term" in
            kitty|foot|wezterm|ghostty) exec "$term" sh -c "$UPD_CMD; printf \"\nDone. Press Enter to close...\"; read -r _" ;;
            alacritty|gnome-terminal|xfce4-terminal) exec "$term" -e sh -c "$UPD_CMD; printf \"\nDone. Press Enter to close...\"; read -r _" ;;
          esac
        fi
      done
    ' >/dev/null 2>&1
    ;;
esac
