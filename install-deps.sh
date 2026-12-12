#!/usr/bin/env bash
# install-deps.sh — Multi-distro dependency installer for Milkyway Shell
# Supports Arch / Omarchy / CachyOS / EndeavourOS / Manjaro, Fedora / Nobara / RHEL,
# Debian / Ubuntu / Pop!_OS / Mint / Kali, openSUSE, Void, Alpine, and NixOS.

set -euo pipefail

DRY_RUN=0
CHECK_ONLY=0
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
    --distro)
      OVERRIDE_DISTRO="${2:-}"
      shift $(( $# > 1 ? 2 : 1 ))
      ;;
    -h|--help)
      cat <<'EOF'
Usage: ./install-deps.sh [--dry-run] [--check] [--distro <id>]

Installs Milkyway Shell runtime dependencies across Linux distributions:
  - Arch family:     Arch Linux, Omarchy, CachyOS, EndeavourOS, Manjaro, Garuda, Artix
  - Fedora family:   Fedora, Nobara, RHEL, Rocky, AlmaLinux, CentOS Stream
  - Debian family:   Debian, Ubuntu, Pop!_OS, Linux Mint, Kali, Zorin, Elementary
  - Other distros:   openSUSE (zypper), Void (xbps), Alpine (apk), NixOS (declarative)

Options:
  --dry-run, -n      Print detected distro, package manager, and packages without installing
  --check            Verify required/optional runtime binaries on PATH and exit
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
  local id="$1" like="$2"
  case "$id" in
    arch|archlinux|omarchy|cachyos|endeavouros|manjaro|manjaro-arm|garuda|artix|archcraft|arcolinux*)
      echo "arch"
      return 0
      ;;
    fedora|nobara|rhel|redhat|centos|rocky|almalinux)
      echo "fedora"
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
    esac
  done

  if [[ -z "$OVERRIDE_DISTRO" && -z "${MILKYWAY_OS_RELEASE:-}" ]]; then
    command -v pacman >/dev/null 2>&1 && { echo "arch"; return 0; }
    command -v dnf >/dev/null 2>&1 && { echo "fedora"; return 0; }
    command -v apt-get >/dev/null 2>&1 && { echo "debian"; return 0; }
    command -v zypper >/dev/null 2>&1 && { echo "opensuse"; return 0; }
    command -v xbps-install >/dev/null 2>&1 && { echo "void"; return 0; }
    command -v apk >/dev/null 2>&1 && { echo "alpine"; return 0; }
    [[ -e /etc/NIXOS ]] && { echo "nixos"; return 0; }
  fi

  echo "unknown"
}

check_runtime_bins() {
  local missing_core=() missing_opt=() bin
  for bin in waybar hyprlock hypridle rofi jq python3 socat curl pamixer playerctl inotifywait; do
    command -v "$bin" >/dev/null 2>&1 || missing_core+=("$bin")
  done
  for bin in eww quickshell wlogout swaync cava brightnessctl grim slurp wf-recorder hyprsunset matugen khal wl-copy cliphist nmcli bluetoothctl powerprofilesctl bc qalc convert pactl; do
    command -v "$bin" >/dev/null 2>&1 || missing_opt+=("$bin")
  done
  if ! command -v fd >/dev/null 2>&1 && ! command -v fdfind >/dev/null 2>&1; then
    missing_opt+=("fd")
  fi

  echo "=== Runtime Binary Check (${OS_PRETTY} / family: ${FAMILY}) ==="
  if [[ ${#missing_core[@]} -eq 0 ]]; then
    echo "  Core dependencies: all present"
  else
    echo "  Missing core binaries: ${missing_core[*]}"
  fi
  if [[ ${#missing_opt[@]} -eq 0 ]]; then
    echo "  Optional dependencies: all present"
  else
    echo "  Missing optional/shell binaries: ${missing_opt[*]}"
  fi
  if command -v fc-list >/dev/null 2>&1 && ! fc-list : family 2>/dev/null | grep -qi "JetBrainsMono Nerd"; then
    echo "  Note: JetBrainsMono Nerd Font not detected in fontconfig (recommended for bar/distro icons)."
  fi
}

install_arch() {
  local pacman_pkgs=(
    waybar hyprlock hypridle swaync rofi cava playerctl brightnessctl
    grim slurp wf-recorder hyprsunset networkmanager bluez bluez-utils
    power-profiles-daemon matugen python-pillow imagemagick jq socat curl bc
    pamixer libpulse pipewire-pulse wireplumber inotify-tools wl-clipboard
    cliphist fd fzf libqalculate noto-fonts-emoji inter-font
    ttf-jetbrains-mono-nerd khal
  )
  local aur_pkgs=(eww wlogout quickshell)

  if [[ "$DRY_RUN" -eq 1 ]]; then
    echo "[dry-run] family=arch distro=$OS_ID manager=pacman"
    echo "[dry-run] sudo pacman -S --needed ${pacman_pkgs[*]}"
    echo "[dry-run] AUR (yay/paru): ${aur_pkgs[*]}"
    return 0
  fi

  echo "Installing official repository packages via pacman..."
  sudo pacman -S --needed "${pacman_pkgs[@]}"

  local missing_aur=() cmd
  for cmd in "${aur_pkgs[@]}"; do
    command -v "$cmd" >/dev/null 2>&1 || missing_aur+=("$cmd")
  done
  if [[ ${#missing_aur[@]} -eq 0 ]]; then
    echo "All AUR shell components (${aur_pkgs[*]}) are already installed."
    return 0
  fi

  if command -v yay >/dev/null 2>&1; then
    echo "Installing AUR packages via yay (${missing_aur[*]})..."
    yay -S --needed "${missing_aur[@]}"
  elif command -v paru >/dev/null 2>&1; then
    echo "Installing AUR packages via paru (${missing_aur[*]})..."
    paru -S --needed "${missing_aur[@]}"
  else
    echo "No AUR helper (yay/paru) found. Install manually: ${missing_aur[*]}" >&2
    exit 1
  fi
}

install_fedora() {
  local dnf_pkgs=(
    waybar rofi-wayland rofi swaynotificationcenter swaync playerctl brightnessctl
    grim slurp wf-recorder cava hyprlock hypridle hyprsunset wlogout eww quickshell
    matugen NetworkManager bluez power-profiles-daemon python3-pillow ImageMagick
    jq socat curl bc pamixer pulseaudio-utils pipewire-pulseaudio wireplumber
    inotify-tools wl-clipboard cliphist fd-find fzf libqalculate khal
    google-noto-emoji-fonts rsms-inter-fonts jetbrains-mono-fonts
  )

  if [[ "$DRY_RUN" -eq 1 ]]; then
    echo "[dry-run] family=fedora distro=$OS_ID manager=dnf"
    echo "[dry-run] sudo dnf install -y --skip-unavailable ${dnf_pkgs[*]}"
    return 0
  fi

  if ! dnf repolist 2>/dev/null | grep -qiE "solopasha|hyprland"; then
    echo "Note: Some Hyprland/Eww/Quickshell packages on Fedora come from COPR (e.g. solopasha/hyprland)."
  fi

  local avail=() p
  for p in "${dnf_pkgs[@]}"; do
    if dnf -q info "$p" >/dev/null 2>&1; then
      avail+=("$p")
    fi
  done

  if [[ ${#avail[@]} -gt 0 ]]; then
    echo "Installing Fedora/RHEL packages via dnf..."
    sudo dnf install -y "${avail[@]}"
  else
    echo "Installing Fedora/RHEL packages via dnf (--skip-unavailable)..."
    sudo dnf install -y --skip-unavailable "${dnf_pkgs[@]}" || true
  fi

  echo
  check_runtime_bins
  echo "Tip: If eww, quickshell, hyprlock, hypridle, or cliphist are missing, enable COPR solopasha/hyprland or install via cargo/upstream."
}

install_debian() {
  local apt_pkgs=(
    waybar rofi sway-notification-center playerctl brightnessctl
    grim slurp wf-recorder cava wlogout hyprlock hypridle hyprsunset
    network-manager bluez power-profiles-daemon python3-pil imagemagick
    jq socat curl bc pamixer pulseaudio-utils pipewire-pulse wireplumber
    inotify-tools wl-clipboard fd-find fzf qalc khal
    fonts-noto-color-emoji fonts-inter
  )

  if [[ "$DRY_RUN" -eq 1 ]]; then
    echo "[dry-run] family=debian distro=$OS_ID manager=apt-get"
    echo "[dry-run] sudo apt-get update && sudo apt-get install -y (repo-filtered): ${apt_pkgs[*]}"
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
    echo "Installing Debian/Ubuntu packages via apt-get (${avail[*]})..."
    sudo apt-get install -y "${avail[@]}"
  fi

  # Debian/Ubuntu ships fd as fdfind; expose fd in ~/.local/bin if missing
  if command -v fdfind >/dev/null 2>&1 && ! command -v fd >/dev/null 2>&1; then
    mkdir -p "$HOME/.local/bin"
    ln -sfn "$(command -v fdfind)" "$HOME/.local/bin/fd"
    echo "Linked fdfind -> $HOME/.local/bin/fd"
  fi

  echo
  check_runtime_bins
  echo "Tip: On Debian/Ubuntu, install eww / quickshell / matugen / cliphist / JetBrainsMono Nerd Font from upstream releases or Cargo if not packaged in your apt release."
}

install_opensuse() {
  local zypper_pkgs=(
    waybar hyprlock hypridle hyprsunset SwayNotificationCenter rofi cava
    playerctl brightnessctl grim slurp wf-recorder wlogout eww quickshell
    NetworkManager bluez power-profiles-daemon python3-Pillow ImageMagick
    jq socat curl bc pamixer pulseaudio-utils pipewire-pulseaudio wireplumber
    inotify-tools wl-clipboard cliphist fd fzf libqalculate-devel khal
    noto-coloremoji-fonts inter-fonts jetbrains-mono-fonts
  )

  if [[ "$DRY_RUN" -eq 1 ]]; then
    echo "[dry-run] family=opensuse distro=$OS_ID manager=zypper"
    echo "[dry-run] sudo zypper --non-interactive install ${zypper_pkgs[*]}"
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
  echo
  check_runtime_bins
}

install_void() {
  local xbps_pkgs=(
    Waybar hyprlock hypridle rofi cava playerctl brightnessctl
    grim slurp wf-recorder NetworkManager bluez power-profiles-daemon
    python3-Pillow ImageMagick jq socat curl bc pamixer pulseaudio-utils
    wireplumber inotify-tools wl-clipboard cliphist fd fzf libqalculate
    khal noto-fonts-emoji font-inter
  )

  if [[ "$DRY_RUN" -eq 1 ]]; then
    echo "[dry-run] family=void distro=$OS_ID manager=xbps-install"
    echo "[dry-run] sudo xbps-install -Sy ${xbps_pkgs[*]}"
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
  echo
  check_runtime_bins
}

install_alpine() {
  local apk_pkgs=(
    waybar hyprlock hypridle rofi playerctl brightnessctl grim slurp
    wf-recorder networkmanager bluez power-profiles-daemon py3-pillow
    imagemagick jq socat curl bc pamixer pulseaudio-utils wireplumber
    inotify-tools wl-clipboard cliphist fd fzf libqalculate khal
    font-noto-emoji font-inter
  )

  if [[ "$DRY_RUN" -eq 1 ]]; then
    echo "[dry-run] family=alpine distro=$OS_ID manager=apk"
    echo "[dry-run] sudo apk add ${apk_pkgs[*]}"
    return 0
  fi

  echo "Installing Alpine packages via apk..."
  sudo apk add "${apk_pkgs[@]}" || true
  echo
  check_runtime_bins
}

install_nixos() {
  cat <<'EOF'
NixOS uses declarative package management. Add these packages to your
/etc/nixos/configuration.nix (or Home Manager environment.systemPackages / home.packages):

  waybar eww quickshell hyprlock hypridle hyprsunset swaynotificationcenter
  wlogout rofi cava playerctl brightnessctl grim slurp wf-recorder
  matugen imagemagick python3Packages.pillow jq socat curl bc pamixer
  pulseaudio wireplumber inotify-tools wl-clipboard cliphist fd fzf
  libqalculate khal networkmanager bluez power-profiles-daemon
  noto-fonts-color-emoji inter nerd-fonts.jetbrains-mono

EOF
  if [[ "$DRY_RUN" -eq 1 ]]; then
    echo "[dry-run] family=nixos distro=$OS_ID manager=nix-declarative"
    return 0
  fi
  check_runtime_bins
}

detect_os
FAMILY="$(resolve_family "$OS_ID" "$OS_ID_LIKE")"

echo "Detected OS: ${OS_PRETTY} (id=${OS_ID:-unknown}, family=${FAMILY})"

if [[ "$CHECK_ONLY" -eq 1 ]]; then
  check_runtime_bins
  exit 0
fi

case "$FAMILY" in
  arch)     install_arch ;;
  fedora)   install_fedora ;;
  debian)   install_debian ;;
  opensuse) install_opensuse ;;
  void)     install_void ;;
  alpine)   install_alpine ;;
  nixos)    install_nixos ;;
  *)
    echo "Unsupported or unrecognized Linux distribution (${OS_ID:-unknown})." >&2
    check_runtime_bins
    exit 1
    ;;
esac
