#!/usr/bin/env bash
# update.sh — Unified Milkyway Shell + local Linux distro package updater with mandatory security checks.

set -euo pipefail

export PATH="$HOME/.local/bin:$HOME/.cargo/bin:$PATH"

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CFG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}"

DO_SYSTEM=1
DO_PROJECT=1
CHECK_ONLY=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --check|-c)
      CHECK_ONLY=1
      shift
      ;;
    --project-only)
      DO_SYSTEM=0
      shift
      ;;
    --system-only)
      DO_PROJECT=0
      shift
      ;;
    -h|--help)
      cat <<'EOF'
Usage: milkyway update [--check] [--project-only] [--system-only]

Integrates local Linux system updates + Milkyway Shell updates + security audit:
  1. Checks/updates your Linux distro packages (Arch pacman+AUR, Fedora dnf, Debian/Ubuntu apt, openSUSE zypper, Void xbps, Alpine apk)
  2. Pulls new Milkyway Shell commits when remote updates exist
  3. Runs `milkyway security` automatically after updating
  4. Syncs symlinks/configs and refreshes the Waybar updates module
EOF
      exit 0
      ;;
    *)
      echo "Unknown option: $1" >&2
      exit 1
      ;;
  esac
done

detect_distro_family() {
  local id="" like="" variant="" os_file="" p
  for p in "${MILKYWAY_OS_RELEASE:-}" /etc/os-release /usr/lib/os-release; do
    [[ -n "$p" && -r "$p" ]] && { os_file="$p"; break; }
  done
  if [[ -n "$os_file" ]]; then
    id="$(awk -F= '/^ID=/{gsub(/["'\'']/,"",$2); print tolower($2); exit}' "$os_file")"
    like="$(awk -F= '/^ID_LIKE=/{gsub(/["'\'']/,"",$2); print tolower($2); exit}' "$os_file")"
    variant="$(awk -F= '/^VARIANT_ID=/{gsub(/["'\'']/,"",$2); print tolower($2); exit}' "$os_file")"
  fi
  if [[ -d /etc/omarchy || -d "${XDG_DATA_HOME:-$HOME/.local/share}/omarchy" || -d /usr/share/omarchy ]] || command -v omarchy-version >/dev/null 2>&1; then
    id="omarchy"
  fi
  if [[ "$id" == "fedora" && ( "$variant" == "silverblue" || "$variant" == "kinoite" || "$variant" == "sericea" || "$variant" == "onyx" || "$variant" == "sway-atomic" || "$variant" == "bazzite" ) ]]; then
    echo "fedora-atomic"
    return 0
  fi
  case "$id" in
    arch|archlinux|omarchy|cachyos|endeavouros|manjaro|garuda|artix|archcraft|arcolinux*) echo "arch" ;;
    bazzite|silverblue|kinoite|sericea|aurora|bluefin|fedora-atomic) echo "fedora-atomic" ;;
    fedora|nobara|rhel|centos|rocky|almalinux)
      if command -v rpm-ostree >/dev/null 2>&1 && ! command -v dnf >/dev/null 2>&1; then
        echo "fedora-atomic"
      else
        echo "fedora"
      fi
      ;;
    debian|ubuntu|kubuntu|neon|pop|pop_os|linuxmint|mint|kali|parrot|mx|elementary|zorin|devuan) echo "debian" ;;
    opensuse*|suse*|sles) echo "opensuse" ;;
    void) echo "void" ;;
    alpine) echo "alpine" ;;
    gentoo|funtoo|calculate) echo "gentoo" ;;
    nixos) echo "nixos" ;;
    *)
      if [[ " $like " == *" arch "* ]]; then echo "arch"
      elif [[ " $like " == *" fedora "* || " $like " == *" rhel "* ]]; then echo "fedora"
      elif [[ " $like " == *" debian "* || " $like " == *" ubuntu "* ]]; then echo "debian"
      elif [[ " $like " == *" suse "* ]]; then echo "opensuse"
      elif [[ " $like " == *" gentoo "* ]]; then echo "gentoo"
      elif command -v pacman >/dev/null 2>&1; then echo "arch"
      elif command -v rpm-ostree >/dev/null 2>&1 && ! command -v dnf >/dev/null 2>&1; then echo "fedora-atomic"
      elif command -v dnf >/dev/null 2>&1; then echo "fedora"
      elif command -v apt-get >/dev/null 2>&1; then echo "debian"
      elif command -v zypper >/dev/null 2>&1; then echo "opensuse"
      elif command -v xbps-install >/dev/null 2>&1; then echo "void"
      elif command -v apk >/dev/null 2>&1; then echo "alpine"
      elif command -v emerge >/dev/null 2>&1; then echo "gentoo"
      else echo "unknown"
      fi
      ;;
  esac
}

FAMILY="$(detect_distro_family)"
echo "=== Milkyway Shell Updater (distro family: ${FAMILY}) ==="

# 1. Mandatory pre-check security audit
"$REPO_DIR/scripts/security-check.sh" --quiet

if [[ "$CHECK_ONLY" -eq 1 ]]; then
  "$CFG_DIR/eww/scripts/updates.sh" --refresh 2>/dev/null || "$REPO_DIR/eww/scripts/updates.sh" --json
  exit 0
fi

# 2. Update Milkyway Shell repository if git upstream exists and working tree is clean
if [[ "$DO_PROJECT" -eq 1 && -d "$REPO_DIR/.git" ]] && command -v git >/dev/null 2>&1; then
  if git -C "$REPO_DIR" rev-parse --abbrev-ref '@{u}' >/dev/null 2>&1; then
    echo "Checking Milkyway Shell upstream updates..."
    git -C "$REPO_DIR" fetch --quiet 2>/dev/null || true
    # Restore any legacy tracked generated theme files so git pull is never blocked by theme generation
    for gf in waybar/colors.css waybar/island-state.css eww/colors.scss rofi/themes/colors.rasi; do
      git -C "$REPO_DIR" ls-files --error-unmatch "$gf" >/dev/null 2>&1 && git -C "$REPO_DIR" checkout -- "$gf" >/dev/null 2>&1 || true
    done
    BEHIND="$(git -C "$REPO_DIR" rev-list --count 'HEAD..@{u}' 2>/dev/null || echo 0)"
    if [[ "$BEHIND" -gt 0 ]]; then
      if [[ -z "$(git -C "$REPO_DIR" status --porcelain 2>/dev/null)" ]]; then
        echo "Pulling $BEHIND Milkyway Shell commit(s)..."
        git -C "$REPO_DIR" pull --ff-only
      else
        echo "Warning: local uncommitted changes in $REPO_DIR; skipping git pull (commit or stash first)." >&2
      fi
    else
      echo "Milkyway Shell is already up to date."
    fi
  else
    echo "Milkyway Shell git upstream not configured; skipping git pull."
  fi
fi

# 3. Update local Linux distro repositories & packages (including AUR on Arch when yay/paru installed)
if [[ "$DO_SYSTEM" -eq 1 ]]; then
  case "$FAMILY" in
    arch)
      if command -v yay >/dev/null 2>&1; then
        echo "Updating Arch official repos + AUR packages via yay..."
        yay -Syu
      elif command -v paru >/dev/null 2>&1; then
        echo "Updating Arch official repos + AUR packages via paru..."
        paru -Syu
      else
        echo "Updating Arch official packages via pacman..."
        sudo pacman -Syu
      fi
      ;;
    fedora)
      echo "Updating Fedora/COPR packages via dnf..."
      sudo dnf upgrade --refresh
      ;;
    fedora-atomic)
      echo "Updating Fedora Atomic image via rpm-ostree..."
      sudo rpm-ostree upgrade
      ;;
    debian)
      echo "Updating Debian/Ubuntu packages via apt..."
      sudo apt-get update && sudo apt-get upgrade
      ;;
    opensuse)
      echo "Updating openSUSE packages via zypper..."
      if grep -qi tumbleweed /etc/os-release 2>/dev/null; then
        sudo zypper refresh && sudo zypper dup
      else
        sudo zypper refresh && sudo zypper update
      fi
      ;;
    void)
      echo "Updating Void Linux packages via xbps-install..."
      sudo xbps-install -Su
      ;;
    alpine)
      echo "Updating Alpine Linux packages via apk..."
      sudo apk update && sudo apk upgrade
      ;;
    gentoo)
      echo "Updating Gentoo Portage tree & @world..."
      if command -v emaint >/dev/null 2>&1; then
        sudo emaint sync -a
      else
        sudo emerge --sync
      fi
      sudo emerge -uDU @world
      ;;
    nixos)
      echo "NixOS uses declarative upgrades (e.g. nixos-rebuild switch --upgrade)."
      ;;
    *)
      echo "Unknown package manager; skipping distro package upgrade." >&2
      ;;
  esac
  command -v flatpak >/dev/null 2>&1 && flatpak update -y || true
fi

# 4. Mandatory security check after update before reloading/re-linking
echo "Running post-update security check..."
"$REPO_DIR/scripts/security-check.sh"

# 5. Re-sync symlinks cleanly (skip deps prompt) and refresh Waybar update badge
if [[ "$DO_PROJECT" -eq 1 ]]; then
  "$REPO_DIR/install.sh" --no-deps >/dev/null 2>&1 || true
fi
[[ -x "$CFG_DIR/eww/scripts/updates.sh" ]] && "$CFG_DIR/eww/scripts/updates.sh" --refresh >/dev/null 2>&1 || true

echo "Update & security verification complete."
