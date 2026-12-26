#!/usr/bin/env bash
# distro-logo.sh — Scans Linux distro & version (/etc/os-release + Omarchy markers) and emits Waybar JSON logo/tooltip.

set -euo pipefail

find_os_release() {
  if [[ -n "${MILKYWAY_OS_RELEASE:-}" ]]; then
    [[ -r "${MILKYWAY_OS_RELEASE}" ]] && printf '%s\n' "${MILKYWAY_OS_RELEASE}"
    return 0
  fi
  local p
  for p in /etc/os-release /usr/lib/os-release; do
    if [[ -r "$p" ]]; then
      printf '%s\n' "$p"
      return 0
    fi
  done
  return 0
}

strip_quotes() {
  local v="$1"
  v="${v#\"}"
  v="${v%\"}"
  v="${v#\'}"
  v="${v%\'}"
  printf '%s' "$v"
}

OS_ID=""
OS_ID_LIKE=""
OS_NAME=""
OS_PRETTY=""
OS_VERSION=""
OS_VERSION_ID=""
OS_CODENAME=""
OS_BUILD_ID=""
OS_VARIANT=""

OS_REL_FILE="$(find_os_release)"
if [[ -n "$OS_REL_FILE" ]]; then
  while IFS='=' read -r raw_k raw_v || [[ -n "$raw_k" ]]; do
    [[ -z "$raw_k" || "$raw_k" == \#* ]] && continue
    raw_k="${raw_k//[[:space:]]/}"
    val="$(strip_quotes "${raw_v:-}")"
    case "$raw_k" in
      ID) OS_ID="${val,,}" ;;
      ID_LIKE) OS_ID_LIKE="${val,,}" ;;
      NAME) OS_NAME="$val" ;;
      PRETTY_NAME) OS_PRETTY="$val" ;;
      VERSION) OS_VERSION="$val" ;;
      VERSION_ID) OS_VERSION_ID="$val" ;;
      VERSION_CODENAME) OS_CODENAME="$val" ;;
      BUILD_ID) OS_BUILD_ID="$val" ;;
      VARIANT) OS_VARIANT="$val" ;;
    esac
  done <"$OS_REL_FILE"
fi

# Fallback to /etc/lsb-release only on live host if os-release yielded nothing
if [[ -z "${MILKYWAY_OS_RELEASE:-}" && -z "$OS_ID" && -r /etc/lsb-release ]]; then
  while IFS='=' read -r raw_k raw_v || [[ -n "$raw_k" ]]; do
    [[ -z "$raw_k" || "$raw_k" == \#* ]] && continue
    val="$(strip_quotes "${raw_v:-}")"
    case "$raw_k" in
      DISTRIB_ID) OS_ID="${val,,}"; [[ -n "$OS_NAME" ]] || OS_NAME="$val" ;;
      DISTRIB_RELEASE) [[ -n "$OS_VERSION_ID" ]] || OS_VERSION_ID="$val" ;;
      DISTRIB_CODENAME) [[ -n "$OS_CODENAME" ]] || OS_CODENAME="$val" ;;
      DISTRIB_DESCRIPTION) [[ -n "$OS_PRETTY" ]] || OS_PRETTY="$val" ;;
    esac
  done </etc/lsb-release
fi

# Detect Omarchy (explicit in os-release, or live-host Omarchy markers on Arch-based setup)
OMARCHY_VER=""
if [[ "$OS_ID" == "omarchy" || "${OS_NAME,,}" == *omarchy* || "${OS_PRETTY,,}" == *omarchy* ]]; then
  OS_ID="omarchy"
  OMARCHY_VER="${OS_VERSION_ID:-${OS_VERSION:-}}"
elif [[ -z "${MILKYWAY_OS_RELEASE:-}" ]]; then
  for p in /etc/omarchy/version "${XDG_DATA_HOME:-$HOME/.local/share}/omarchy/version" /usr/share/omarchy/version "${OMARCHY_PATH:-}/version"; do
    if [[ -n "$p" && -r "$p" ]]; then
      OS_ID="omarchy"
      OMARCHY_VER="$(head -n1 "$p" 2>/dev/null | tr -d '[:space:]')"
      break
    fi
  done
  if [[ "$OS_ID" != "omarchy" ]]; then
    if [[ -d /etc/omarchy || -d "${XDG_DATA_HOME:-$HOME/.local/share}/omarchy" || -d /usr/share/omarchy || -n "${OMARCHY_PATH:-}" ]] || command -v omarchy-version >/dev/null 2>&1; then
      OS_ID="omarchy"
      if command -v omarchy-version >/dev/null 2>&1; then
        OMARCHY_VER="$(omarchy-version 2>/dev/null | head -n1 | tr -d '[:space:]' || true)"
      fi
    fi
  fi
fi

resolve_icon_and_class() {
  local id="$1" like="$2"
  case "$id" in
    arch|archlinux)         printf '%s|%s\n' $'\uf303' "distro-arch" ;;
    omarchy)                printf '%s|%s\n' "Ω" "distro-omarchy" ;;
    cachyos)                printf '%s|%s\n' $'\uf385' "distro-cachyos" ;;
    endeavouros)            printf '%s|%s\n' $'\uf322' "distro-endeavouros" ;;
    manjaro|manjaro-arm)    printf '%s|%s\n' $'\uf312' "distro-manjaro" ;;
    garuda)                 printf '%s|%s\n' $'\uf337' "distro-garuda" ;;
    artix)                  printf '%s|%s\n' $'\uf31f' "distro-artix" ;;
    archcraft)              printf '%s|%s\n' $'\uf345' "distro-archcraft" ;;
    arcolinux*)             printf '%s|%s\n' $'\uf346' "distro-arcolinux" ;;
    fedora*|bazzite|silverblue|kinoite|sericea|aurora|bluefin) printf '%s|%s\n' $'\uf30a' "distro-fedora" ;;
    nobara)                 printf '%s|%s\n' $'\uf380' "distro-nobara" ;;
    rhel|redhat)            printf '%s|%s\n' $'\uf316' "distro-redhat" ;;
    centos*)                printf '%s|%s\n' $'\uf304' "distro-centos" ;;
    rocky*)                 printf '%s|%s\n' $'\uf32b' "distro-rocky" ;;
    almalinux)              printf '%s|%s\n' $'\uf31d' "distro-almalinux" ;;
    debian)                 printf '%s|%s\n' $'\uf306' "distro-debian" ;;
    ubuntu)                 printf '%s|%s\n' $'\uf31b' "distro-ubuntu" ;;
    kubuntu)                printf '%s|%s\n' $'\uf333' "distro-kubuntu" ;;
    neon|kdeneon|kde-neon)  printf '%s|%s\n' $'\uf331' "distro-neon" ;;
    pop|pop_os)             printf '%s|%s\n' $'\uf32a' "distro-pop" ;;
    linuxmint|mint)         printf '%s|%s\n' $'\uf30e' "distro-mint" ;;
    elementary)             printf '%s|%s\n' $'\uf309' "distro-elementary" ;;
    zorin)                  printf '%s|%s\n' $'\uf32f' "distro-zorin" ;;
    kali)                   printf '%s|%s\n' $'\uf327' "distro-kali" ;;
    parrot)                 printf '%s|%s\n' $'\uf329' "distro-parrot" ;;
    mx)                     printf '%s|%s\n' $'\uf33f' "distro-mx" ;;
    devuan)                 printf '%s|%s\n' $'\uf307' "distro-devuan" ;;
    tails)                  printf '%s|%s\n' $'\uf343' "distro-tails" ;;
    nixos)                  printf '%s|%s\n' $'\uf313' "distro-nixos" ;;
    opensuse-tumbleweed)    printf '%s|%s\n' $'\uf37d' "distro-opensuse" ;;
    opensuse-leap)          printf '%s|%s\n' $'\uf37e' "distro-opensuse" ;;
    opensuse*|suse*|sles)   printf '%s|%s\n' $'\uf314' "distro-opensuse" ;;
    gentoo)                 printf '%s|%s\n' $'\uf30d' "distro-gentoo" ;;
    alpine)                 printf '%s|%s\n' $'\uf300' "distro-alpine" ;;
    void)                   printf '%s|%s\n' $'\uf32e' "distro-void" ;;
    solus)                  printf '%s|%s\n' $'\uf32d' "distro-solus" ;;
    slackware)              printf '%s|%s\n' $'\uf318' "distro-slackware" ;;
    mageia)                 printf '%s|%s\n' $'\uf310' "distro-mageia" ;;
    deepin)                 printf '%s|%s\n' $'\uf321' "distro-deepin" ;;
    guix*)                  printf '%s|%s\n' $'\uf325' "distro-guix" ;;
    postmarketos)           printf '%s|%s\n' $'\uf374' "distro-postmarketos" ;;
    raspbian)               printf '%s|%s\n' $'\uf315' "distro-raspbian" ;;
    freebsd)                printf '%s|%s\n' $'\uf30c' "distro-freebsd" ;;
    openbsd)                printf '%s|%s\n' $'\uf328' "distro-openbsd" ;;
    *)
      local token
      for token in $like; do
        case "$token" in
          arch|archlinux)     printf '%s|%s\n' $'\uf303' "distro-arch"; return 0 ;;
          fedora)             printf '%s|%s\n' $'\uf30a' "distro-fedora"; return 0 ;;
          debian)             printf '%s|%s\n' $'\uf306' "distro-debian"; return 0 ;;
          ubuntu)             printf '%s|%s\n' $'\uf31b' "distro-ubuntu"; return 0 ;;
          opensuse*|suse*)    printf '%s|%s\n' $'\uf314' "distro-opensuse"; return 0 ;;
          rhel)               printf '%s|%s\n' $'\uf316' "distro-redhat"; return 0 ;;
          gentoo)             printf '%s|%s\n' $'\uf30d' "distro-gentoo"; return 0 ;;
        esac
      done
      printf '%s|%s\n' $'\uf31a' "distro-linux"
      ;;
  esac
}

IFS='|' read -r ICON CSS_CLASS <<<"$(resolve_icon_and_class "$OS_ID" "$OS_ID_LIKE")"

build_os_label() {
  local title ver_tag=""
  if [[ "$OS_ID" == "omarchy" ]]; then
    if [[ -n "$OMARCHY_VER" ]]; then
      printf 'Omarchy %s\n' "$OMARCHY_VER"
    else
      printf 'Omarchy Linux\n'
    fi
    return 0
  fi

  title="${OS_PRETTY:-${OS_NAME:-${OS_ID:-Linux}}}"
  if [[ -n "$OS_VERSION_ID" && "$title" != *"$OS_VERSION_ID"* ]]; then
    ver_tag="$OS_VERSION_ID"
  elif [[ -n "$OS_VERSION" && "$title" != *"$OS_VERSION"* ]]; then
    ver_tag="$OS_VERSION"
  elif [[ -n "$OS_BUILD_ID" && "$title" != *"$OS_BUILD_ID"* ]]; then
    ver_tag="$OS_BUILD_ID"
  elif [[ -n "$OS_CODENAME" && "$title" != *"$OS_CODENAME"* ]]; then
    ver_tag="$OS_CODENAME"
  fi

  if [[ -n "$ver_tag" ]]; then
    if [[ -n "$OS_VARIANT" && "$title" != *"$OS_VARIANT"* ]]; then
      printf '%s (%s · %s)\n' "$title" "$ver_tag" "$OS_VARIANT"
    else
      printf '%s (%s)\n' "$title" "$ver_tag"
    fi
  else
    printf '%s\n' "$title"
  fi
}

REPO_ROOT="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/../.." && pwd)"
CACHE_STATE="${XDG_CACHE_HOME:-$HOME/.cache}/waybar-shell"
MW_VER="$([[ -f "$REPO_ROOT/VERSION" ]] && tr -d '[:space:]' <"$REPO_ROOT/VERSION" 2>/dev/null || echo "7.2.0")"
BAR_LAY="$([[ -f "$CACHE_STATE/theme" ]] && tr -d '[:space:]' <"$CACHE_STATE/theme" 2>/dev/null || echo "minimal-flat")"
UI_STY="$([[ -f "$CACHE_STATE/popup-style" ]] && tr -d '[:space:]' <"$CACHE_STATE/popup-style" 2>/dev/null || echo "minimal")"
UPTIME_STR="$(uptime -p 2>/dev/null | sed 's/^up //' || true)"

OS_LABEL="$(build_os_label)"
KERNEL="$(uname -r 2>/dev/null || echo unknown)"
TOOLTIP="${OS_LABEL} · Milkyway v${MW_VER}
Kernel: ${KERNEL}${UPTIME_STR:+ · Up ${UPTIME_STR}}
Style: ${BAR_LAY} / ${UI_STY}
Left: Launcher · Right: Open Windows · Middle: Quick Actions"

case "${1:---bar}" in
  --icon)
    printf '%s\n' "$ICON"
    ;;
  --info)
    printf 'id=%s icon=%s class=%s label=%s kernel=%s\n' "${OS_ID:-unknown}" "$ICON" "$CSS_CLASS" "$OS_LABEL" "$KERNEL"
    ;;
  --bar|*)
    if command -v jq >/dev/null 2>&1; then
      jq -nc --arg text "$ICON" --arg tooltip "$TOOLTIP" --arg class "$CSS_CLASS" \
        '{text: $text, tooltip: $tooltip, class: $class}'
    else
      python3 -c 'import json,sys; print(json.dumps({"text":sys.argv[1],"tooltip":sys.argv[2],"class":sys.argv[3]}, ensure_ascii=False))' \
        "$ICON" "$TOOLTIP" "$CSS_CLASS"
    fi
    ;;
esac
