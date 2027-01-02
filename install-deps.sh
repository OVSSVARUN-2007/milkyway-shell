#!/usr/bin/env bash
# install-deps.sh — Multi-distro dependency & Nerd Font installer for Milkyway Shell
# Supports Arch / Omarchy / CachyOS / EndeavourOS / Manjaro, Fedora / Nobara / RHEL,
# Fedora Atomic (Silverblue/Kinoite/Bazzite), Debian / Ubuntu / Pop!_OS / Mint / Kali,
# openSUSE, Void, Alpine, Gentoo, and NixOS.

set -euo pipefail

DRY_RUN=0
CHECK_ONLY=0
FONTS_ONLY=0
NO_BUILD=0
OVERRIDE_DISTRO=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --dry-run|-n)
      DRY_RUN=1
      shift
      ;;
    --check)
      CHECK_ONLY=1
      shift
      ;;
    --fonts-only)
      FONTS_ONLY=1
      shift
      ;;
    --no-build)
      NO_BUILD=1
      shift
      ;;
    --distro)
      OVERRIDE_DISTRO="${2:-}"
      shift $(( $# > 1 ? 2 : 1 ))
      ;;
    -h|--help)
      cat <<'EOF'
Usage: ./install-deps.sh [--dry-run] [--check] [--fonts-only] [--no-build] [--distro <id>]

Installs Milkyway Shell runtime dependencies, wallpaper daemons, and JetBrainsMono Nerd Font:
  - Arch family:     Arch Linux, Omarchy, CachyOS, EndeavourOS, Manjaro, Garuda, Artix
  - Fedora family:   Fedora, Nobara, RHEL, Rocky, AlmaLinux, CentOS Stream
  - Fedora Atomic:   Silverblue, Kinoite, Sway Atomic, Bazzite, Aurora, Bluefin (rpm-ostree)
  - Debian family:   Debian, Ubuntu, Pop!_OS, Linux Mint, Kali, Zorin, Elementary
  - Other distros:   openSUSE (zypper), Void (xbps), Alpine (apk), Gentoo (emerge), NixOS

Options:
  --dry-run, -n      Print detected distro, package manager, and packages without installing
  --check            Verify required/optional runtime binaries, wallpaper daemon & fonts on PATH
  --fonts-only       Install JetBrainsMono Nerd Font to ~/.local/share/fonts if missing
  --no-build         Skip building eww from source via Cargo when unavailable in distro repos
  --distro <id>      Override detected distribution ID (useful for preview/testing)
EOF
      exit 0
      ;;
    *)
      echo "Unknown option: $1" >&2
      exit 1
      ;;
  esac
done

export PATH="$HOME/.local/bin:$HOME/.cargo/bin:$PATH"

strip_quotes() {
  local v="$1"
  v="${v#\"}"
  v="${v%\"}"
  v="${v#\'}"
  v="${v%\'}"
  printf '%s' "$v"
}

detect_os() {
  OS_ID=""
  OS_ID_LIKE=""
  OS_VARIANT_ID=""
  OS_PRETTY="Linux"

  if [[ -n "$OVERRIDE_DISTRO" ]]; then
    OS_ID="${OVERRIDE_DISTRO,,}"
    OS_PRETTY="$OVERRIDE_DISTRO"
    return 0
  fi

  local os_file="${MILKYWAY_OS_RELEASE:-}"
  if [[ -z "$os_file" ]]; then
    for p in /etc/os-release /usr/lib/os-release; do
      [[ -r "$p" ]] && { os_file="$p"; break; }
    done
  fi

  if [[ -n "$os_file" && -r "$os_file" ]]; then
    local raw_k raw_v val
    while IFS='=' read -r raw_k raw_v || [[ -n "$raw_k" ]]; do
      [[ -z "$raw_k" || "$raw_k" == \#* ]] && continue
      raw_k="${raw_k//[[:space:]]/}"
      val="$(strip_quotes "${raw_v:-}")"
      case "$raw_k" in
        ID) OS_ID="${val,,}" ;;
        ID_LIKE) OS_ID_LIKE="${val,,}" ;;
        VARIANT_ID) OS_VARIANT_ID="${val,,}" ;;
        PRETTY_NAME) OS_PRETTY="$val" ;;
        NAME) [[ "$OS_PRETTY" == "Linux" ]] && OS_PRETTY="$val" ;;
      esac
    done <"$os_file"
  fi

  if [[ -z "${MILKYWAY_OS_RELEASE:-}" ]]; then
    if [[ -d /etc/omarchy || -d "${XDG_DATA_HOME:-$HOME/.local/share}/omarchy" || -d /usr/share/omarchy || -n "${OMARCHY_PATH:-}" ]] || command -v omarchy-version >/dev/null 2>&1; then
      OS_ID="omarchy"
      [[ "$OS_PRETTY" == "Linux" || "$OS_PRETTY" == "Arch Linux" ]] && OS_PRETTY="Omarchy (Arch Linux)"
    fi
  fi
}

resolve_family() {
  local id="$1" like="$2" variant="${OS_VARIANT_ID:-}"
  if [[ "$id" == "fedora" && ( "$variant" == "silverblue" || "$variant" == "kinoite" || "$variant" == "sericea" || "$variant" == "onyx" || "$variant" == "sway-atomic" || "$variant" == "bazzite" ) ]]; then
    echo "fedora-atomic"
    return 0
  fi
  case "$id" in
    arch|archlinux|omarchy|cachyos|endeavouros|manjaro|manjaro-arm|garuda|artix|archcraft|arcolinux*)
      echo "arch"
      return 0
      ;;
    bazzite|silverblue|kinoite|sericea|aurora|bluefin|fedora-atomic)
      echo "fedora-atomic"
      return 0
      ;;
    fedora|nobara|rhel|redhat|centos|rocky|almalinux)
      if [[ -z "$OVERRIDE_DISTRO" && -z "${MILKYWAY_OS_RELEASE:-}" ]] && command -v rpm-ostree >/dev/null 2>&1 && ! command -v dnf >/dev/null 2>&1; then
        echo "fedora-atomic"
      else
        echo "fedora"
      fi
      return 0
      ;;
    debian|ubuntu|kubuntu|neon|kdeneon|kde-neon|pop|pop_os|linuxmint|mint|kali|parrot|mx|elementary|zorin|devuan|tails|raspbian)
      echo "debian"
      return 0
      ;;
    opensuse*|suse*|sles)
      echo "opensuse"
      return 0
      ;;
    void)
      echo "void"
      return 0
      ;;
    alpine)
      echo "alpine"
      return 0
      ;;
    gentoo|funtoo|calculate)
      echo "gentoo"
      return 0
      ;;
    nixos)
      echo "nixos"
      return 0
      ;;
  esac

  local tok
  for tok in $like; do
    case "$tok" in
      arch|archlinux) echo "arch"; return 0 ;;
      fedora|rhel)    echo "fedora"; return 0 ;;
      debian|ubuntu)  echo "debian"; return 0 ;;
      suse|opensuse*) echo "opensuse"; return 0 ;;
      gentoo)         echo "gentoo"; return 0 ;;
    esac
  done

  if [[ -z "$OVERRIDE_DISTRO" && -z "${MILKYWAY_OS_RELEASE:-}" ]]; then
    command -v pacman >/dev/null 2>&1 && { echo "arch"; return 0; }
    command -v rpm-ostree >/dev/null 2>&1 && ! command -v dnf >/dev/null 2>&1 && { echo "fedora-atomic"; return 0; }
    command -v dnf >/dev/null 2>&1 && { echo "fedora"; return 0; }
    command -v apt-get >/dev/null 2>&1 && { echo "debian"; return 0; }
    command -v zypper >/dev/null 2>&1 && { echo "opensuse"; return 0; }
    command -v xbps-install >/dev/null 2>&1 && { echo "void"; return 0; }
    command -v apk >/dev/null 2>&1 && { echo "alpine"; return 0; }
    command -v emerge >/dev/null 2>&1 && { echo "gentoo"; return 0; }
    [[ -e /etc/NIXOS ]] && { echo "nixos"; return 0; }
  fi

  echo "unknown"
}

has_nerd_font() {
  command -v fc-list >/dev/null 2>&1 || return 1
  local fams
  fams="$(fc-list : family 2>/dev/null || true)"
  [[ "${fams,,}" == *"jetbrainsmono nerd font"* ]]
}

ensure_nerd_font() {
  if has_nerd_font; then
    return 0
  fi
  if [[ "$DRY_RUN" -eq 1 ]]; then
    echo "[dry-run] Would install JetBrainsMono Nerd Font into ${XDG_DATA_HOME:-$HOME/.local/share}/fonts/JetBrainsMonoNerdFont"
    return 0
  fi
  if ! command -v curl >/dev/null 2>&1 || ! command -v tar >/dev/null 2>&1; then
    echo "Warning: curl/tar required to download JetBrainsMono Nerd Font." >&2
    return 1
  fi

  local font_dir="${XDG_DATA_HOME:-$HOME/.local/share}/fonts/JetBrainsMonoNerdFont"
  local tmp_dir url="https://github.com/ryanoasis/nerd-fonts/releases/latest/download/JetBrainsMono.tar.xz"
  tmp_dir="$(mktemp -d)"
  echo "Installing JetBrainsMono Nerd Font into $font_dir..."
  if curl -fsSL --retry 2 --connect-timeout 15 "$url" -o "$tmp_dir/JetBrainsMono.tar.xz"; then
    mkdir -p "$font_dir"
    if tar -xf "$tmp_dir/JetBrainsMono.tar.xz" -C "$font_dir"; then
      command -v fc-cache >/dev/null 2>&1 && fc-cache -f "$font_dir" >/dev/null 2>&1 || true
      echo "Installed JetBrainsMono Nerd Font cleanly."
    else
      echo "Warning: failed to extract JetBrainsMono.tar.xz" >&2
    fi
  else
    echo "Warning: could not download JetBrainsMono Nerd Font from GitHub releases." >&2
  fi
  rm -rf "$tmp_dir"
}

is_eww_wayland() {
  command -v eww >/dev/null 2>&1 || return 1
  local eww_bin ldd_out
  eww_bin="$(readlink -f "$(command -v eww)" 2>/dev/null || command -v eww)"
  [[ "$(basename "$eww_bin")" == *x11* ]] && return 1
  if command -v ldd >/dev/null 2>&1; then
    ldd_out="$(ldd "$eww_bin" 2>/dev/null || true)"
    [[ "${ldd_out,,}" == *"gtk-layer-shell"* ]] && return 0
    return 1
  fi
  return 0
}

build_eww_wayland() {
  is_eww_wayland && return 0
  [[ "$NO_BUILD" -eq 0 && "$DRY_RUN" -eq 0 ]] || return 0
  command -v cargo >/dev/null 2>&1 && command -v git >/dev/null 2>&1 || {
    echo "Warning: cargo/git not available to build Wayland eww fallback from source." >&2
    return 1
  }

  local build_dir
  build_dir="$(mktemp -d)"
  echo "Building Wayland eww into ~/.local/bin/eww..."
  if git clone --depth 1 https://github.com/elkowar/eww.git "$build_dir/eww"; then
    if (cd "$build_dir/eww" && cargo build --release --no-default-features --features wayland); then
      mkdir -p "$HOME/.local/bin"
      install -m 755 "$build_dir/eww/target/release/eww" "$HOME/.local/bin/eww"
      echo "Built and installed Wayland ~/.local/bin/eww cleanly."
    else
      echo "Warning: eww Cargo build failed (verify GTK3 + gtk-layer-shell dev libraries)." >&2
    fi
  fi
  rm -rf "$build_dir"
}

check_runtime_bins() {
  local missing_core=() missing_opt=() bin wp_found=0
  for bin in waybar eww hyprlock hypridle rofi jq python3 socat curl pamixer playerctl inotifywait; do
    command -v "$bin" >/dev/null 2>&1 || missing_core+=("$bin")
  done
  for bin in swaync wlogout cava brightnessctl grim slurp wf-recorder hyprsunset matugen khal wl-copy cliphist nmcli bluetoothctl powerprofilesctl bc qalc pactl; do
    command -v "$bin" >/dev/null 2>&1 || missing_opt+=("$bin")
  done
  if ! command -v quickshell >/dev/null 2>&1 && ! command -v qs >/dev/null 2>&1; then
    missing_opt+=("quickshell")
  fi
  if ! command -v fd >/dev/null 2>&1 && ! command -v fdfind >/dev/null 2>&1; then
    missing_opt+=("fd/fdfind")
  fi
  if ! command -v magick >/dev/null 2>&1 && ! command -v convert >/dev/null 2>&1; then
    missing_opt+=("imagemagick(magick/convert)")
  fi
  for bin in awww swww hyprpaper swaybg; do
    command -v "$bin" >/dev/null 2>&1 && { wp_found=1; break; }
  done

  echo "=== Runtime Dependency Check (${OS_PRETTY} / family: ${FAMILY}) ==="
  if [[ ${#missing_core[@]} -eq 0 ]]; then
    echo "  Core binaries: all present"
  else
    echo "  Missing core binaries: ${missing_core[*]}"
  fi
  if [[ "$wp_found" -eq 1 ]]; then
    echo "  Wallpaper backend: present"
  else
    echo "  Missing wallpaper backend: install swww, hyprpaper, awww, or swaybg"
  fi
  if has_nerd_font; then
    echo "  Fonts: JetBrainsMono Nerd Font detected"
  else
    echo "  Missing font: JetBrainsMono Nerd Font (run ./install-deps.sh --fonts-only)"
  fi
  if [[ ${#missing_opt[@]} -eq 0 ]]; then
    echo "  Optional binaries: all present"
  else
    echo "  Missing optional binaries: ${missing_opt[*]}"
  fi
}

# Install the first available package from a list of alternatives via the given PM.
install_first_pkg() {
  local check_cmd="$1" pm="$2"; shift 2
  if [[ -n "$check_cmd" ]] && command -v "$check_cmd" >/dev/null 2>&1; then
    return 0
  fi
  local pkg
  for pkg in "$@"; do
    case "$pm" in
      dnf)    sudo dnf install -y "$pkg" >/dev/null 2>&1 && return 0 ;;
      apt)    apt-cache show "$pkg" >/dev/null 2>&1 && sudo DEBIAN_FRONTEND=noninteractive apt-get install -y "$pkg" >/dev/null 2>&1 && return 0 ;;
      zypper) zypper --non-interactive info "$pkg" >/dev/null 2>&1 && sudo zypper --non-interactive install "$pkg" >/dev/null 2>&1 && return 0 ;;
      xbps)   xbps-query -R "$pkg" >/dev/null 2>&1 && sudo xbps-install -Sy "$pkg" >/dev/null 2>&1 && return 0 ;;
      apk)    sudo apk add "$pkg" >/dev/null 2>&1 && return 0 ;;
    esac
  done
  return 1
}

# Install cliphist into ~/.local/bin via Go if unavailable from distro repositories.
install_cliphist_fallback() {
  command -v cliphist >/dev/null 2>&1 && return 0
  [[ "$NO_BUILD" -eq 0 && "$DRY_RUN" -eq 0 ]] || return 0
  command -v go >/dev/null 2>&1 || return 0
  echo "Installing cliphist into ~/.local/bin via go install..."
  mkdir -p "$HOME/.local/bin"
  GOBIN="$HOME/.local/bin" go install go.senan.xyz/cliphist@latest >/dev/null 2>&1 || true
}

install_arch() {
  local pacman_pkgs=(
    waybar hyprlock hypridle swaync rofi cava playerctl brightnessctl
    grim slurp wf-recorder hyprsunset swww networkmanager bluez bluez-utils
    power-profiles-daemon matugen python-pillow python-dbus python-gobject imagemagick jq socat curl bc
    pamixer libpulse pipewire-pulse wireplumber inotify-tools wl-clipboard
    cliphist fd fzf libqalculate hyprpolkitagent noto-fonts-emoji inter-font
    ttf-jetbrains-mono-nerd khal
  )
  local aur_pkgs=(eww wlogout quickshell)

  if [[ "$DRY_RUN" -eq 1 ]]; then
    echo "[dry-run] family=arch distro=$OS_ID manager=pacman"
    echo "[dry-run] sudo pacman -S --needed ${pacman_pkgs[*]}"
    echo "[dry-run] AUR (yay/paru): ${aur_pkgs[*]}"
    ensure_nerd_font
    return 0
  fi

  echo "Installing official repository packages via pacman..."
  sudo pacman -S --needed "${pacman_pkgs[@]}"

  local missing_aur=() cmd
  for cmd in "${aur_pkgs[@]}"; do
    command -v "$cmd" >/dev/null 2>&1 || missing_aur+=("$cmd")
  done
  if [[ ${#missing_aur[@]} -gt 0 ]]; then
    if command -v yay >/dev/null 2>&1; then
      echo "Installing AUR packages via yay (${missing_aur[*]})..."
      yay -S --needed "${missing_aur[@]}"
    elif command -v paru >/dev/null 2>&1; then
      echo "Installing AUR packages via paru (${missing_aur[*]})..."
      paru -S --needed "${missing_aur[@]}"
    else
      echo "No AUR helper (yay/paru) found. Install manually: ${missing_aur[*]}" >&2
    fi
  fi

  ensure_nerd_font || true
}

install_fedora() {
  # Split non-conflicting base packages from mutually-exclusive alternatives (rofi vs rofi-wayland,
  # tuned-ppd vs power-profiles-daemon, eww vs eww-git) so dnf5 never aborts the whole transaction.
  local base_pkgs=(
    waybar playerctl brightnessctl grim slurp wf-recorder cava swaybg
    NetworkManager bluez python3-pillow python3-dbus python3-gobject ImageMagick jq socat curl bc pamixer
    pulseaudio-utils pipewire-pulseaudio wireplumber inotify-tools wl-clipboard
    fd-find fzf libqalculate khal google-noto-emoji-fonts rsms-inter-fonts tar xz
  )
  local copr_pkgs=(
    hyprlock hypridle hyprsunset swww hyprpaper wlogout cliphist matugen
    hyprpolkitagent polkit-gnome
  )

  if [[ "$DRY_RUN" -eq 1 ]]; then
    echo "[dry-run] family=fedora distro=$OS_ID manager=dnf"
    echo "[dry-run] sudo dnf copr enable -y solopasha/hyprland"
    echo "[dry-run] sudo dnf install -y --skip-unavailable ${base_pkgs[*]}"
    echo "[dry-run] per-package alternatives: tuned-ppd|power-profiles-daemon, rofi-wayland|rofi, SwayNotificationCenter|swaync"
    echo "[dry-run] COPR pkgs: ${copr_pkgs[*]}"
    echo "[dry-run] eww: eww|eww-git|eww-wayland-git (or cargo fallback -> ~/.local/bin/eww)"
    echo "[dry-run] quickshell: try dnf install quickshell (or errornointernet/quickshell if compatible with installed Qt6)"
    ensure_nerd_font
    return 0
  fi

  if ! command -v eww >/dev/null 2>&1 || ! command -v hyprlock >/dev/null 2>&1 || ! command -v swww >/dev/null 2>&1 || ! command -v hyprsunset >/dev/null 2>&1; then
    local _dnf_repos
    _dnf_repos="$(dnf repolist 2>/dev/null || true)"
    if dnf copr --help >/dev/null 2>&1 && ! grep -qi "solopasha" <<<"$_dnf_repos"; then
      echo "Enabling Fedora Hyprland ecosystem COPR (solopasha/hyprland)..."
      sudo dnf copr enable -y solopasha/hyprland || true
    fi
  fi

  echo "Installing base Fedora packages via dnf..."
  sudo dnf install -y --skip-unavailable "${base_pkgs[@]}" \
    || sudo dnf install -y --skip-broken "${base_pkgs[@]}" \
    || true

  install_first_pkg powerprofilesctl dnf tuned-ppd power-profiles-daemon || true
  install_first_pkg rofi dnf rofi-wayland rofi || true
  install_first_pkg swaync dnf SwayNotificationCenter swaync || true

  # Install Hyprland COPR tools cleanly (skipping individual missing/conflicting items without aborting others)
  echo "Installing Hyprland/COPR tools via dnf..."
  local cp
  for cp in "${copr_pkgs[@]}"; do
    sudo dnf install -y "$cp" >/dev/null 2>&1 || true
  done

  if ! is_eww_wayland; then
    # Replace X11-only eww-x11 if Fedora COPR/repo offers eww-wayland or eww-wayland-git
    local epkg
    for epkg in eww-wayland eww-wayland-git eww-git; do
      if sudo dnf install -y --allowerasing "$epkg" >/dev/null 2>&1 && is_eww_wayland; then
        break
      fi
    done
  fi

  # Try quickshell without forcing incompatible Qt6 replacement over Hyprland
  if ! command -v quickshell >/dev/null 2>&1 && ! command -v qs >/dev/null 2>&1; then
    if ! sudo dnf install -y --skip-unavailable quickshell 2>/dev/null; then
      if dnf copr --help >/dev/null 2>&1 && sudo dnf copr enable -y errornointernet/quickshell >/dev/null 2>&1; then
        if ! sudo dnf install -y quickshell; then
          echo "Note: errornointernet/quickshell conflicts with current Qt6 packages; disabling COPR. Rofi launcher fallback remains active."
          sudo dnf copr disable -y errornointernet/quickshell >/dev/null 2>&1 || true
        fi
      fi
    fi
  fi

  # Build Wayland eww into ~/.local/bin/eww via Cargo if missing or X11-only
  if ! is_eww_wayland && [[ "$NO_BUILD" -eq 0 ]]; then
    sudo dnf install -y --skip-unavailable \
      cargo rust git pkgconf-pkg-config gtk3-devel gtk-layer-shell-devel \
      libdbusmenu-gtk3-devel pango-devel gdk-pixbuf2-devel glib2-devel atk-devel cairo-devel 2>/dev/null || true
    build_eww_wayland || true
  fi

  ensure_nerd_font || true
  echo
  check_runtime_bins
}

install_fedora_atomic() {
  local ostree_pkgs=(
    waybar playerctl brightnessctl grim slurp wf-recorder swaybg
    rofi-wayland SwayNotificationCenter hyprlock hypridle hyprpaper
    ImageMagick python3-pillow python3-dbus python3-gobject jq socat curl bc pamixer wl-clipboard
    fd-find fzf khal tuned-ppd polkit-gnome
  )

  if [[ "$DRY_RUN" -eq 1 ]]; then
    echo "[dry-run] family=fedora-atomic distro=$OS_ID manager=rpm-ostree"
    echo "[dry-run] sudo rpm-ostree install --idempotent --allow-inactive ${ostree_pkgs[*]}"
    echo "[dry-run] eww/wallpaper/extra tools: check Cargo/toolbox fallback -> ~/.local/bin/eww"
    ensure_nerd_font
    return 0
  fi

  echo "Installing base packages onto immutable Fedora Atomic image via rpm-ostree..."
  sudo rpm-ostree install --idempotent --allow-inactive "${ostree_pkgs[@]}" || true
  echo "Note: rpm-ostree overlays apply on next reboot (or use --apply-live where supported)."

  if ! is_eww_wayland && [[ "$NO_BUILD" -eq 0 ]]; then
    build_eww_wayland || true
  fi

  ensure_nerd_font || true
  echo
  check_runtime_bins
}

install_debian() {
  local apt_pkgs=(
    playerctl brightnessctl grim slurp wf-recorder cava wlogout
    hyprlock hypridle hyprsunset network-manager bluez python3-pillow python3-dbus python3-gi
    imagemagick jq socat curl bc pamixer pulseaudio-utils pipewire-pulse
    wireplumber inotify-tools wl-clipboard fd-find fzf qalc khal
    policykit-1-gnome fonts-noto-color-emoji fonts-inter xz-utils waybar
  )

  if [[ "$DRY_RUN" -eq 1 ]]; then
    echo "[dry-run] family=debian distro=$OS_ID manager=apt-get"
    echo "[dry-run] sudo apt-get update && sudo apt-get install -y (repo-filtered): ${apt_pkgs[*]}"
    echo "[dry-run] per-package alternatives: tuned-ppd|power-profiles-daemon, rofi-wayland|rofi, sway-notification-center|swaync, swaybg|hyprpaper"
    echo "[dry-run] eww fallback: cargo build --release --no-default-features --features wayland -> ~/.local/bin/eww"
    ensure_nerd_font
    return 0
  fi

  echo "Updating apt package index..."
  sudo apt-get update

  local avail=() p
  for p in "${apt_pkgs[@]}"; do
    if apt-cache show "$p" >/dev/null 2>&1; then
      avail+=("$p")
    fi
  done

  if [[ ${#avail[@]} -gt 0 ]]; then
    echo "Installing available Debian/Ubuntu packages via apt-get..."
    sudo DEBIAN_FRONTEND=noninteractive apt-get install -y "${avail[@]}"
  fi

  install_first_pkg powerprofilesctl apt tuned-ppd power-profiles-daemon || true
  install_first_pkg rofi apt rofi-wayland rofi || true
  install_first_pkg swaync apt sway-notification-center swaync || true
  install_first_pkg swaybg apt swaybg hyprpaper || true
  install_first_pkg cliphist apt cliphist || install_cliphist_fallback

  if command -v fdfind >/dev/null 2>&1 && ! command -v fd >/dev/null 2>&1; then
    mkdir -p "$HOME/.local/bin"
    ln -sfn "$(command -v fdfind)" "$HOME/.local/bin/fd"
    echo "Linked fdfind -> $HOME/.local/bin/fd"
  fi

  if ! is_eww_wayland && [[ "$NO_BUILD" -eq 0 ]]; then
    local deb_build=(cargo rustc git pkg-config libgtk-3-dev libgtk-layer-shell-dev libdbusmenu-gtk3-dev libpango1.0-dev libgdk-pixbuf-2.0-dev libgdk-pixbuf2.0-dev)
    local deb_avail=()
    for p in "${deb_build[@]}"; do
      if [[ "$p" == "libgdk-pixbuf2.0-dev" ]] && printf '%s\n' "${deb_avail[@]}" | grep -Fxq "libgdk-pixbuf-2.0-dev"; then
        continue
      fi
      apt-cache show "$p" >/dev/null 2>&1 && deb_avail+=("$p")
    done
    [[ ${#deb_avail[@]} -gt 0 ]] && sudo DEBIAN_FRONTEND=noninteractive apt-get install -y "${deb_avail[@]}" || true
    build_eww_wayland || true
  fi

  ensure_nerd_font || true
  echo
  check_runtime_bins
}

install_opensuse() {
  local zypper_pkgs=(
    waybar hyprlock hypridle hyprsunset hyprpaper swww swaybg
    cava playerctl brightnessctl grim slurp wf-recorder wlogout eww quickshell
    NetworkManager bluez python3-Pillow python3-dbus-python python3-gobject ImageMagick jq socat curl
    bc pamixer pulseaudio-utils pipewire-pulseaudio wireplumber inotify-tools
    wl-clipboard cliphist fd fzf khal noto-coloremoji-fonts inter-fonts tar xz
  )

  if [[ "$DRY_RUN" -eq 1 ]]; then
    echo "[dry-run] family=opensuse distro=$OS_ID manager=zypper"
    echo "[dry-run] sudo zypper --non-interactive install ${zypper_pkgs[*]}"
    echo "[dry-run] per-package alternatives: rofi-wayland|rofi, SwayNotificationCenter|swaync, tuned-ppd|power-profiles-daemon, hyprpolkitagent|polkit-gnome"
    ensure_nerd_font
    return 0
  fi

  local avail=() p
  for p in "${zypper_pkgs[@]}"; do
    if zypper --non-interactive info "$p" >/dev/null 2>&1; then
      avail+=("$p")
    fi
  done

  if [[ ${#avail[@]} -gt 0 ]]; then
    echo "Installing openSUSE packages via zypper..."
    sudo zypper --non-interactive install "${avail[@]}"
  fi

  install_first_pkg rofi zypper rofi-wayland rofi || true
  install_first_pkg swaync zypper SwayNotificationCenter swaync || true
  install_first_pkg powerprofilesctl zypper tuned-ppd power-profiles-daemon || true
  install_first_pkg qalc zypper libqalculate-devel qalculate || true
  install_first_pkg "" zypper hyprpolkitagent polkit-gnome || true
  install_cliphist_fallback

  if ! is_eww_wayland && [[ "$NO_BUILD" -eq 0 ]]; then
    sudo zypper --non-interactive install \
      cargo rust git pkg-config gtk3-devel gtk-layer-shell-devel \
      libdbusmenu-gtk3-devel pango-devel gdk-pixbuf-devel 2>/dev/null || true
    build_eww_wayland || true
  fi

  ensure_nerd_font || true
  echo
  check_runtime_bins
}

install_void() {
  local xbps_pkgs=(
    Waybar hyprlock hypridle hyprpaper swww swaybg cava playerctl
    brightnessctl grim slurp wf-recorder NetworkManager bluez
    python3-Pillow python3-dbus python3-gobject ImageMagick jq socat curl bc pamixer pulseaudio-utils
    wireplumber inotify-tools wl-clipboard cliphist fd fzf libqalculate
    polkit-gnome khal noto-fonts-emoji font-inter xz
  )

  if [[ "$DRY_RUN" -eq 1 ]]; then
    echo "[dry-run] family=void distro=$OS_ID manager=xbps-install"
    echo "[dry-run] sudo xbps-install -Sy ${xbps_pkgs[*]}"
    echo "[dry-run] per-package alternatives: rofi-wayland|rofi, SwayNotificationCenter|swaync, tuned-ppd|power-profiles-daemon"
    ensure_nerd_font
    return 0
  fi

  local avail=() p
  for p in "${xbps_pkgs[@]}"; do
    if xbps-query -R "$p" >/dev/null 2>&1; then
      avail+=("$p")
    fi
  done

  if [[ ${#avail[@]} -gt 0 ]]; then
    echo "Installing Void Linux packages via xbps-install..."
    sudo xbps-install -Sy "${avail[@]}"
  fi

  install_first_pkg rofi xbps rofi-wayland rofi || true
  install_first_pkg swaync xbps SwayNotificationCenter swaync || true
  install_first_pkg powerprofilesctl xbps tuned-ppd power-profiles-daemon || true
  install_cliphist_fallback

  if ! is_eww_wayland && [[ "$NO_BUILD" -eq 0 ]]; then
    local v_build=(cargo rust git pkg-config gtk+3-devel gtk-layer-shell-devel libdbusmenu-gtk3-devel pango-devel gdk-pixbuf-devel)
    local v_avail=()
    for p in "${v_build[@]}"; do
      xbps-query -R "$p" >/dev/null 2>&1 && v_avail+=("$p")
    done
    [[ ${#v_avail[@]} -gt 0 ]] && sudo xbps-install -Sy "${v_avail[@]}" || true
    build_eww_wayland || true
  fi

  ensure_nerd_font || true
  echo
  check_runtime_bins
}

install_alpine() {
  local apk_pkgs=(
    waybar hyprlock hypridle hyprpaper swaybg playerctl brightnessctl grim
    slurp wf-recorder networkmanager bluez py3-pillow py3-dbus py3-gobject3 imagemagick jq socat curl
    bc pamixer pulseaudio-utils wireplumber inotify-tools wl-clipboard fd fzf
    libqalculate khal polkit-gnome font-noto-emoji font-inter tar xz
  )

  if [[ "$DRY_RUN" -eq 1 ]]; then
    echo "[dry-run] family=alpine distro=$OS_ID manager=apk"
    echo "[dry-run] sudo apk add ${apk_pkgs[*]}"
    echo "[dry-run] per-package alternatives: rofi-wayland|rofi, swaync|SwayNotificationCenter, power-profiles-daemon|tuned-ppd, cliphist"
    ensure_nerd_font
    return 0
  fi

  echo "Installing Alpine packages via apk..."
  local p avail=()
  for p in "${apk_pkgs[@]}"; do
    if [[ -n "$(apk search --exact "$p" 2>/dev/null || true)" ]]; then
      avail+=("$p")
    fi
  done
  [[ ${#avail[@]} -gt 0 ]] && sudo apk add "${avail[@]}" || true

  install_first_pkg rofi apk rofi-wayland rofi || true
  install_first_pkg swaync apk swaync SwayNotificationCenter || true
  install_first_pkg powerprofilesctl apk power-profiles-daemon tuned-ppd || true
  install_first_pkg cliphist apk cliphist || install_cliphist_fallback

  if ! is_eww_wayland && [[ "$NO_BUILD" -eq 0 ]]; then
    sudo apk add cargo rust git pkgconf gtk+3.0-dev gtk-layer-shell-dev \
      libdbusmenu-gtk3-dev pango-dev gdk-pixbuf-dev 2>/dev/null || true
    build_eww_wayland || true
  fi

  ensure_nerd_font || true
  echo
  check_runtime_bins
}

install_gentoo() {
  local emerge_pkgs=(
    gui-apps/waybar gui-apps/hyprlock gui-apps/hypridle gui-apps/hyprpaper
    gui-apps/swww gui-apps/swaybg gui-apps/swaync gui-apps/rofi-wayland
    gui-apps/wlogout gui-apps/wl-clipboard gui-apps/grim gui-apps/slurp
    gui-apps/wf-recorder gui-apps/eww media-sound/playerctl
    app-misc/brightnessctl app-misc/jq net-misc/curl sys-devel/bc
    media-sound/pamixer media-video/pipewire media-video/wireplumber
    dev-util/inotify-tools sys-apps/fd app-shells/fzf sci-calculators/libqalculate
    media-gfx/imagemagick dev-python/pillow dev-python/dbus-python dev-python/pygobject net-misc/networkmanager
    net-wireless/bluez sys-power/power-profiles-daemon gnome-extra/polkit-gnome
    media-fonts/noto-emoji media-fonts/inter app-arch/xz-utils
  )

  if [[ "$DRY_RUN" -eq 1 ]]; then
    echo "[dry-run] family=gentoo distro=$OS_ID manager=emerge"
    echo "[dry-run] sudo emerge --noreplace ${emerge_pkgs[*]}"
    ensure_nerd_font
    return 0
  fi

  echo "Installing Gentoo packages via emerge..."
  sudo emerge --ask=n --noreplace "${emerge_pkgs[@]}" || true
  if ! is_eww_wayland && [[ "$NO_BUILD" -eq 0 ]]; then
    build_eww_wayland || true
  fi

  ensure_nerd_font || true
  echo
  check_runtime_bins
}

install_nixos() {
  cat <<'EOF'
NixOS uses declarative package management. Add these packages to your
/etc/nixos/configuration.nix (or Home Manager environment.systemPackages / home.packages):

  waybar eww quickshell hyprlock hypridle hyprsunset hyprpaper swww
  swaynotificationcenter wlogout rofi cava playerctl brightnessctl grim
  slurp wf-recorder matugen imagemagick python3Packages.pillow python3Packages.dbus-python python3Packages.pygobject3 jq socat
  curl bc pamixer pulseaudio wireplumber inotify-tools wl-clipboard
  cliphist fd fzf libqalculate khal hyprpolkitagent networkmanager bluez
  power-profiles-daemon noto-fonts-color-emoji inter nerd-fonts.jetbrains-mono

EOF
  if [[ "$DRY_RUN" -eq 1 ]]; then
    echo "[dry-run] family=nixos distro=$OS_ID manager=nix-declarative"
    return 0
  fi
  check_runtime_bins
}

detect_os
FAMILY="$(resolve_family "$OS_ID" "$OS_ID_LIKE")"

if [[ "$FONTS_ONLY" -eq 1 ]]; then
  ensure_nerd_font
  exit 0
fi

echo "Detected OS: ${OS_PRETTY} (id=${OS_ID:-unknown}, family=${FAMILY})"

if [[ "$CHECK_ONLY" -eq 1 ]]; then
  check_runtime_bins
  exit 0
fi

case "$FAMILY" in
  arch)          install_arch ;;
  fedora)        install_fedora ;;
  fedora-atomic) install_fedora_atomic ;;
  debian)        install_debian ;;
  opensuse)      install_opensuse ;;
  void)          install_void ;;
  alpine)        install_alpine ;;
  gentoo)        install_gentoo ;;
  nixos)         install_nixos ;;
  *)
    echo "Unsupported or unrecognized Linux distribution (${OS_ID:-unknown})." >&2
    ensure_nerd_font || true
    check_runtime_bins
    exit 1
    ;;
esac
