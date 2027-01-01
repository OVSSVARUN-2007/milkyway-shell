#!/usr/bin/env bash
# security-check.sh — Automated security, integrity, secrets, and auth audit for Milkyway Shell.
# Triggered automatically on git pull (post-merge), during `milkyway update`, or via `milkyway security`.

set -uo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CFG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}"
CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}"

STRICT=0
QUIET=0
for arg in "$@"; do
  case "$arg" in
    --strict) STRICT=1 ;;
    --quiet|-q) QUIET=1 ;;
    -h|--help)
      cat <<'EOF'
Usage: security-check.sh [--strict] [--quiet]

Audits Milkyway Shell for:
  1. World-writable scripts, configs, symlinks, or cache/state files
  2. Accidental secrets, private keys, hardcoded user paths, or unsafe curl|sh pipes
  3. Shell / Python / JSON / JSONC syntax & parse integrity
  4. PAM & lockscreen credential hygiene
EOF
      exit 0
      ;;
  esac
done

PASS=0
WARN=0
FAIL=0

log_ok()   { PASS=$((PASS + 1)); [[ "$QUIET" -eq 0 ]] && printf '  [PASS] %s\n' "$*"; }
log_warn() { WARN=$((WARN + 1)); printf '  [WARN] %s\n' "$*" >&2; }
log_fail() { FAIL=$((FAIL + 1)); printf '  [FAIL] %s\n' "$*" >&2; }

[[ "$QUIET" -eq 0 ]] && echo "=== Milkyway Shell Security Audit ==="

# 1. File permission checks (no world-writable repo scripts/configs or state dirs)
world_w="$(find "$REPO_DIR" \( -path "$REPO_DIR/.git" -o -path "$REPO_DIR/core/target" \) -prune -o -type f -perm -0002 -print 2>/dev/null || true)"
if [[ -z "$world_w" ]]; then
  log_ok "No world-writable files in repository"
else
  log_fail "World-writable repo files found: $(tr '\n' ' ' <<<"$world_w")"
fi

bad_cache=""
for d in "$CACHE_DIR/waybar-shell" "$CACHE_DIR/lock" "$CFG_DIR/waybar-shell"; do
  [[ -e "$d" ]] || continue
  found="$(find "$d" -maxdepth 2 -perm -0002 -print 2>/dev/null || true)"
  [[ -n "$found" ]] && bad_cache+="$found"$'\n'
done
if [[ -z "$bad_cache" ]]; then
  log_ok "Runtime config & cache permissions secure (not world-writable)"
else
  log_warn "World-writable runtime config/cache paths detected (chmod o-w recommended)"
fi

# Verify installed component symlinks stay inside REPO_DIR when present
symlink_bad=0
for name in waybar eww lock launcher rofi settings wlogout swaync; do
  dst="$CFG_DIR/$name"
  if [[ -L "$dst" ]]; then
    target="$(readlink -f "$dst" || true)"
    expected="$(readlink -f "$REPO_DIR/$name" || true)"
    if [[ "$target" != "$expected" ]]; then
      log_warn "Symlink $dst resolves outside current repo ($target)"
      symlink_bad=1
    fi
  fi
done
[[ "$symlink_bad" -eq 0 ]] && log_ok "Installed component symlinks resolve cleanly"

# 2. Hardcoded user paths, secrets, and unsafe remote execution patterns
if grep -rnE '/home/[a-zA-Z0-9_-]+/|/Users/[a-zA-Z0-9_-]+/' \
  --exclude-dir=.git --exclude-dir=__pycache__ --exclude-dir=target --exclude='*.pyc' --exclude='lint.yml' --exclude='security-check.sh' "$REPO_DIR" >/dev/null 2>&1; then
  log_fail "Hardcoded user home path found in repository"
else
  log_ok "Zero hardcoded user paths in repository"
fi

# Detect private keys or common high-confidence API tokens inside tracked/repo files
secret_hits="$(grep -rnE --exclude-dir=.git --exclude-dir=__pycache__ --exclude-dir=target --exclude='*.pyc' --exclude='security-check.sh' \
  '(-----BEGIN ([A-Z0-9 ]+ )?PRIVATE KEY-----|ghp_[A-Za-z0-9]{36}|github_pat_[A-Za-z0-9_]{22,}|AIza[0-9A-Za-z_-]{35}|sk-[A-Za-z0-9]{20,})' \
  "$REPO_DIR" 2>/dev/null || true)"
if [[ -z "$secret_hits" ]]; then
  log_ok "No hardcoded API tokens or private keys detected"
else
  log_fail "Potential credential/key leak found in repository"
fi

# Detect unsafe curl|sh or wget|sh pipelines in scripts
pipe_hits="$(grep -rnE --include='*.sh' --exclude='security-check.sh' \
  '(curl|wget)[^|]*\|[[:space:]]*(sudo[[:space:]]+)?(bash|sh|zsh)\b' \
  "$REPO_DIR" 2>/dev/null || true)"
if [[ -z "$pipe_hits" ]]; then
  log_ok "No unsafe remote curl|sh execution patterns"
else
  log_fail "Unsafe remote pipe-to-shell detected: $pipe_hits"
fi

# 3. Script & config syntax validation
sh_bad=0
while IFS= read -r -d '' sf; do
  if ! bash -n "$sf"; then
    log_fail "Bash syntax error in $sf"
    sh_bad=$((sh_bad + 1))
  fi
done < <(find "$REPO_DIR" -maxdepth 4 -type f ! -path '*/.git/*' ! -path '*/__pycache__/*' ! -path '*/core/target/*' ! -name '*.py' ! -name '*.pyc' \( -name '*.sh' -o -path "$REPO_DIR/scripts/milkyway" -o -path "$REPO_DIR/lock/scripts/*" -o -path "$REPO_DIR/scripts/hooks/*" \) -print0)
[[ "$sh_bad" -eq 0 ]] && log_ok "All shell scripts pass bash -n syntax check"

if command -v python3 >/dev/null 2>&1; then
  if python3 -B - "$REPO_DIR" <<'PY'
import json, pathlib, py_compile, re, sys, tempfile
root = pathlib.Path(sys.argv[1])
for p in sorted(root.rglob("*.py")):
    if ".git" in p.parts:
        continue
    with tempfile.NamedTemporaryFile(suffix=".pyc") as tmp:
        py_compile.compile(str(p), cfile=tmp.name, doraise=True)
for jp in sorted(root.rglob("*.json*")):
    if ".git" in jp.parts:
        continue
    raw = jp.read_text(encoding="utf-8")
    if jp.suffix == ".jsonc":
        raw = re.sub(r"//.*", "", raw)
        raw = re.sub(r"/\*.*?\*/", "", raw, flags=re.S)
    json.loads(raw)
PY
  then
    log_ok "All Python scripts compile & JSON/JSONC configs parse"
  else
    log_fail "Python compilation or JSON/JSONC parse error"
  fi
fi

# 4. PAM & lockscreen authentication sanity
if [[ -r /etc/pam.d/hyprlock || -r /etc/pam.d/system-auth || -r /etc/pam.d/common-auth ]]; then
  log_ok "PAM authentication configuration present"
else
  log_warn "Standard PAM stack files not readable (verify lockscreen PAM setup)"
fi

if [[ -f "$REPO_DIR/lock/lock.sh" ]] && ! grep -qE -- '--password|echo.*\$\{?PASS' "$REPO_DIR/lock/lock.sh" "$REPO_DIR/lock/scripts/"* 2>/dev/null; then
  log_ok "Lockscreen scripts keep credentials isolated from CLI/logs"
else
  log_warn "Check lockscreen scripts for plain credential exposure"
fi

# 5. Jan 2027 Hardening checks (no unguarded eval, no API keys in URLs, restricted config perms, sandboxed extensions)
if ! grep -rnE --include='*.py' '\beval\(' "$REPO_DIR/scripts" "$REPO_DIR/launcher" "$REPO_DIR/settings" 2>/dev/null | grep -q .; then
  log_ok "Zero unguarded Python eval() calls in scripts/launcher/settings"
else
  log_fail "Unguarded eval() call detected"
fi

if ! grep -rnE '\?key=' "$REPO_DIR/scripts" "$REPO_DIR/launcher" "$REPO_DIR/rofi" 2>/dev/null | grep -qv 'security-check.sh'; then
  log_ok "API credentials transmitted via headers (no ?key= query params)"
else
  log_fail "API key query parameter (?key=) detected"
fi

if grep -q 'is_relative_to' "$REPO_DIR/scripts/extensions.py" 2>/dev/null; then
  log_ok "Extension runner enforces entrypoint path confinement"
else
  log_fail "Extension runner missing entrypoint path confinement"
fi

if [[ -f "$CFG_DIR/waybar-shell/config.json" ]]; then
  cfg_mode="$(stat -c '%a' "$CFG_DIR/waybar-shell/config.json" 2>/dev/null || echo 600)"
  if [[ "$cfg_mode" == "600" ]]; then
    log_ok "waybar-shell/config.json uses strict 0600 permissions"
  else
    log_warn "waybar-shell/config.json mode is $cfg_mode (chmod 600 recommended)"
  fi
fi

echo "Security Summary: $PASS passed, $WARN warnings, $FAIL failed"
if [[ "$FAIL" -gt 0 ]] || { [[ "$STRICT" -eq 1 && "$WARN" -gt 0 ]]; }; then
  exit 1
fi
exit 0
