#!/usr/bin/env bash
# generate-colors.sh — Generates shared colors.css (Waybar) and colors.scss (eww)
# with decoupled Bar Style + Color Palette presets, Liquid Glass tokens, and --wallpaper adaptive mode.

set -euo pipefail

WAYBAR_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/waybar"
EWW_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/eww"
STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/waybar-shell"
mkdir -p "$STATE_DIR" "$WAYBAR_DIR" "$EWW_DIR"

THEME=""
PALETTE=""
WALLPAPER_MODE=0
WALLPAPER_PATH=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --theme)
      THEME="${2:-floating-islands}"
      shift 2
      ;;
    --palette)
      PALETTE="${2:-style-default}"
      shift 2
      ;;
    --wallpaper)
      WALLPAPER_MODE=1
      if [[ $# -gt 1 && "${2:-}" != --* ]]; then
        WALLPAPER_PATH="$2"
        shift 2
      else
        shift
      fi
      ;;
    *)
      shift
      ;;
  esac
done

if [[ -z "$THEME" ]]; then
  [[ -f "$STATE_DIR/theme" ]] && THEME="$(<"$STATE_DIR/theme")" || THEME="floating-islands"
fi

if [[ -z "$PALETTE" ]]; then
  [[ -f "$STATE_DIR/palette" ]] && PALETTE="$(<"$STATE_DIR/palette")" || PALETTE="style-default"
fi

# Backward-compatible aliases
case "$THEME" in
  floating-purple) THEME="floating-islands" ;;
  flat-blue) THEME="minimal-flat" ;;
esac

detect_wallpaper() {
  local script_repo default_wp
  script_repo="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/../.." && pwd)"
  default_wp="$script_repo/assets/wallpapers/milkyway-default.jpg"

  if [[ -n "$WALLPAPER_PATH" && -f "$WALLPAPER_PATH" ]]; then
    echo "$WALLPAPER_PATH"
    return 0
  fi
  if command -v awww >/dev/null 2>&1; then
    local aw
    aw="$(awww query 2>/dev/null | sed -nE 's/.*currently displaying: image: (.*)$/\1/p' | head -n1 || true)"
    if [[ -n "$aw" && -f "$aw" ]]; then
      echo "$aw"
      return 0
    fi
  fi
  if command -v swww >/dev/null 2>&1; then
    local sw
    sw="$(swww query 2>/dev/null | sed -nE 's/.*currently displaying: image: (.*)$/\1/p' | head -n1 || true)"
    if [[ -n "$sw" && -f "$sw" ]]; then
      echo "$sw"
      return 0
    fi
  fi
  if [[ -f "$STATE_DIR/wallpaper-path" ]]; then
    local cached
    cached="$(<"$STATE_DIR/wallpaper-path")"
    if [[ -f "$cached" ]]; then
      echo "$cached"
      return 0
    fi
  fi
  if command -v hyprctl >/dev/null 2>&1 && [[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]]; then
    local loaded
    loaded="$(hyprctl hyprpaper listloaded 2>/dev/null | head -n1 || true)"
    if [[ -n "$loaded" && -f "$loaded" ]]; then
      echo "$loaded"
      return 0
    fi
  fi
  local hyprpaper_conf="${XDG_CONFIG_HOME:-$HOME/.config}/hypr/hyprpaper.conf"
  if [[ -f "$hyprpaper_conf" ]]; then
    local parsed
    parsed="$(grep -E '^\s*path\s*=' "$hyprpaper_conf" | head -n1 | sed -E 's/.*=\s*//;s/\s*$//' || true)"
    parsed="${parsed/#\~/$HOME}"
    if [[ -n "$parsed" && -f "$parsed" ]]; then
      echo "$parsed"
      return 0
    fi
  fi
  if [[ -f "$default_wp" ]]; then
    echo "$default_wp"
    return 0
  fi
  return 1
}

set_style_defaults() {
  local t="$1"
  GREEN="#a6e3a1"
  WARNING="#f9e2af"
  DANGER="#f38ba8"
  DANGER_SOFT="rgba(243, 139, 168, 0.20)"
  GLASS_HIGHLIGHT="rgba(255, 255, 255, 0.18)"
  WATER_SHEEN="rgba(255, 255, 255, 0.08)"
  WATER_RIM="rgba(255, 255, 255, 0.20)"
  WATER_DEPTH="rgba(12, 14, 24, 0.82)"
  LIQUID_SHEEN="rgba(255, 255, 255, 0.18)"
  LIQUID_RIM="rgba(255, 255, 255, 0.36)"
  LIQUID_GLOW="rgba(168, 85, 247, 0.38)"
  CARD_RADIUS="20px"
  NEU_LIGHT="rgba(255, 255, 255, 0.07)"
  NEU_DARK="rgba(0, 0, 0, 0.45)"
  SOLID_BG="#14141e"
  SOLID_ALT="#1f202e"
  SOLID_HOVER="#2b2d3f"
  ON_ACCENT="#ffffff"

  case "$t" in
    glassmorphism)
      THEME_STYLE="glassmorphism"
      BAR_BG="rgba(24, 24, 37, 0.58)"
      BAR_BG_ALT="rgba(30, 30, 46, 0.68)"
      BAR_BORDER="rgba(205, 214, 244, 0.18)"
      BAR_GLOW="rgba(137, 180, 250, 0.22)"
      SURFACE="rgba(24, 24, 37, 0.74)"
      SURFACE_ALT="rgba(205, 214, 244, 0.07)"
      SURFACE_HOVER="rgba(205, 214, 244, 0.14)"
      WATER_SHEEN="rgba(205, 214, 244, 0.10)"
      WATER_RIM="rgba(205, 214, 244, 0.22)"
      WATER_DEPTH="rgba(17, 17, 27, 0.80)"
      LIQUID_SHEEN="rgba(205, 214, 244, 0.16)"
      LIQUID_RIM="rgba(205, 214, 244, 0.34)"
      LIQUID_GLOW="rgba(137, 180, 250, 0.34)"
      BORDER_SUBTLE="rgba(205, 214, 244, 0.14)"
      BORDER_ACTIVE="rgba(137, 180, 250, 0.65)"
      TEXT_PRIMARY="#cdd6f4"
      TEXT_SECONDARY="#bac2de"
      TEXT_MUTED="#7f849c"
      ACCENT="#89b4fa"
      ACCENT_ALT="#b4befe"
      ACCENT_BRIGHT="#cba6f7"
      ACCENT_SOFT="rgba(137, 180, 250, 0.22)"
      ACCENT_GLOW="rgba(180, 190, 254, 0.42)"
      CARD_RADIUS="18px"
      ;;
    liquid-glass)
      THEME_STYLE="liquid-glass"
      BAR_BG="rgba(25, 23, 36, 0.52)"
      BAR_BG_ALT="rgba(31, 29, 46, 0.64)"
      BAR_BORDER="rgba(255, 255, 255, 0.26)"
      BAR_GLOW="rgba(235, 188, 186, 0.24)"
      SURFACE="rgba(25, 23, 36, 0.66)"
      SURFACE_ALT="rgba(255, 255, 255, 0.08)"
      SURFACE_HOVER="rgba(255, 255, 255, 0.16)"
      GLASS_HIGHLIGHT="rgba(255, 255, 255, 0.36)"
      WATER_SHEEN="rgba(255, 255, 255, 0.16)"
      WATER_RIM="rgba(255, 255, 255, 0.30)"
      WATER_DEPTH="rgba(18, 16, 28, 0.72)"
      LIQUID_SHEEN="rgba(255, 255, 255, 0.24)"
      LIQUID_RIM="rgba(255, 255, 255, 0.46)"
      LIQUID_GLOW="rgba(235, 188, 186, 0.42)"
      BORDER_SUBTLE="rgba(255, 255, 255, 0.18)"
      BORDER_ACTIVE="rgba(235, 188, 186, 0.78)"
      TEXT_PRIMARY="#e0def4"
      TEXT_SECONDARY="#c4a7e7"
      TEXT_MUTED="#908caa"
      ACCENT="#c4a7e7"
      ACCENT_ALT="#ebbcba"
      ACCENT_BRIGHT="#f6c177"
      ACCENT_SOFT="rgba(196, 167, 231, 0.24)"
      ACCENT_GLOW="rgba(235, 188, 186, 0.45)"
      CARD_RADIUS="24px"
      ;;
    neumorphism)
      THEME_STYLE="neumorphism"
      BAR_BG="#2e3440"
      BAR_BG_ALT="#323946"
      BAR_BORDER="#3b4252"
      BAR_GLOW="rgba(0, 0, 0, 0.45)"
      SURFACE="#2e3440"
      SURFACE_ALT="#343b48"
      SURFACE_HOVER="#3b4252"
      GLASS_HIGHLIGHT="rgba(255, 255, 255, 0.08)"
      WATER_SHEEN="#343b48"
      WATER_RIM="#3b4252"
      WATER_DEPTH="#292e39"
      LIQUID_SHEEN="rgba(255, 255, 255, 0.12)"
      LIQUID_RIM="rgba(255, 255, 255, 0.22)"
      LIQUID_GLOW="rgba(136, 192, 208, 0.32)"
      NEU_LIGHT="rgba(255, 255, 255, 0.07)"
      NEU_DARK="rgba(15, 18, 24, 0.65)"
      BORDER_SUBTLE="rgba(255, 255, 255, 0.05)"
      BORDER_ACTIVE="#88c0d0"
      TEXT_PRIMARY="#eceff4"
      TEXT_SECONDARY="#d8dee9"
      TEXT_MUTED="#81a1c1"
      ACCENT="#88c0d0"
      ACCENT_ALT="#81a1c1"
      ACCENT_BRIGHT="#8fbcbb"
      ACCENT_SOFT="rgba(136, 192, 208, 0.20)"
      ACCENT_GLOW="rgba(136, 192, 208, 0.35)"
      GREEN="#a3be8c"
      WARNING="#ebcb8b"
      DANGER="#bf616a"
      DANGER_SOFT="rgba(191, 97, 106, 0.22)"
      CARD_RADIUS="18px"
      ;;
    cyberpunk-neon)
      THEME_STYLE="cyberpunk-neon"
      BAR_BG="rgba(10, 11, 22, 0.90)"
      BAR_BG_ALT="rgba(18, 16, 36, 0.94)"
      BAR_BORDER="#00f0ff"
      BAR_GLOW="rgba(0, 240, 255, 0.35)"
      SURFACE="rgba(11, 12, 24, 0.92)"
      SURFACE_ALT="rgba(24, 20, 48, 0.85)"
      SURFACE_HOVER="rgba(44, 24, 72, 0.90)"
      GLASS_HIGHLIGHT="rgba(0, 240, 255, 0.35)"
      WATER_SHEEN="rgba(255, 42, 133, 0.14)"
      WATER_RIM="#00f0ff"
      WATER_DEPTH="rgba(8, 8, 18, 0.96)"
      LIQUID_SHEEN="rgba(0, 240, 255, 0.18)"
      LIQUID_RIM="#00f0ff"
      LIQUID_GLOW="rgba(255, 42, 133, 0.50)"
      BORDER_SUBTLE="rgba(0, 240, 255, 0.35)"
      BORDER_ACTIVE="#ff2a85"
      TEXT_PRIMARY="#e6faff"
      TEXT_SECONDARY="#7dcfff"
      TEXT_MUTED="#7a82aa"
      ACCENT="#00f0ff"
      ACCENT_ALT="#ff2a85"
      ACCENT_BRIGHT="#ff79c6"
      ACCENT_SOFT="rgba(0, 240, 255, 0.18)"
      ACCENT_GLOW="rgba(255, 42, 133, 0.55)"
      GREEN="#50fa7b"
      WARNING="#f1fa8c"
      DANGER="#ff5555"
      DANGER_SOFT="rgba(255, 85, 85, 0.22)"
      CARD_RADIUS="6px"
      ;;
    minimal-flat)
      THEME_STYLE="minimal-flat"
      BAR_BG="rgba(29, 32, 33, 0.92)"
      BAR_BG_ALT="rgba(40, 40, 40, 0.94)"
      BAR_BORDER="rgba(235, 219, 178, 0.12)"
      BAR_GLOW="rgba(0, 0, 0, 0.30)"
      SURFACE="rgba(34, 37, 38, 0.94)"
      SURFACE_ALT="rgba(60, 56, 54, 0.72)"
      SURFACE_HOVER="rgba(80, 73, 69, 0.85)"
      GLASS_HIGHLIGHT="rgba(235, 219, 178, 0.12)"
      WATER_SHEEN="rgba(40, 40, 40, 0.92)"
      WATER_RIM="rgba(235, 219, 178, 0.14)"
      WATER_DEPTH="rgba(29, 32, 33, 0.96)"
      LIQUID_SHEEN="rgba(235, 219, 178, 0.14)"
      LIQUID_RIM="rgba(235, 219, 178, 0.28)"
      LIQUID_GLOW="rgba(131, 165, 152, 0.34)"
      BORDER_SUBTLE="rgba(235, 219, 178, 0.12)"
      BORDER_ACTIVE="#83a598"
      TEXT_PRIMARY="#ebdbb2"
      TEXT_SECONDARY="#d5c4a1"
      TEXT_MUTED="#928374"
      ACCENT="#83a598"
      ACCENT_ALT="#8ec07c"
      ACCENT_BRIGHT="#fabd2f"
      ACCENT_SOFT="rgba(131, 165, 152, 0.20)"
      ACCENT_GLOW="rgba(131, 165, 152, 0.35)"
      GREEN="#b8bb26"
      WARNING="#fabd2f"
      DANGER="#fb4934"
      DANGER_SOFT="rgba(251, 73, 52, 0.20)"
      CARD_RADIUS="10px"
      ;;
    dock-center)
      THEME_STYLE="dock-center"
      BAR_BG="rgba(24, 24, 37, 0.84)"
      BAR_BG_ALT="rgba(30, 30, 46, 0.90)"
      BAR_BORDER="rgba(203, 166, 247, 0.34)"
      BAR_GLOW="rgba(203, 166, 247, 0.24)"
      SURFACE="rgba(24, 24, 37, 0.88)"
      SURFACE_ALT="rgba(49, 50, 68, 0.65)"
      SURFACE_HOVER="rgba(69, 71, 90, 0.80)"
      WATER_SHEEN="rgba(49, 50, 68, 0.72)"
      WATER_RIM="rgba(203, 166, 247, 0.36)"
      WATER_DEPTH="rgba(17, 17, 27, 0.92)"
      LIQUID_SHEEN="rgba(203, 166, 247, 0.18)"
      LIQUID_RIM="rgba(245, 194, 231, 0.36)"
      LIQUID_GLOW="rgba(203, 166, 247, 0.42)"
      BORDER_SUBTLE="rgba(205, 214, 244, 0.12)"
      BORDER_ACTIVE="#cba6f7"
      TEXT_PRIMARY="#cdd6f4"
      TEXT_SECONDARY="#bac2de"
      TEXT_MUTED="#7f849c"
      ACCENT="#cba6f7"
      ACCENT_ALT="#89b4fa"
      ACCENT_BRIGHT="#f5c2e7"
      ACCENT_SOFT="rgba(203, 166, 247, 0.22)"
      ACCENT_GLOW="rgba(203, 166, 247, 0.42)"
      CARD_RADIUS="20px"
      ;;
    minimal-solid)
      THEME_STYLE="minimal-solid"
      BAR_BG="#101114"
      BAR_BG_ALT="#121318"
      BAR_BORDER="rgba(255, 255, 255, 0.10)"
      BAR_GLOW="rgba(0, 0, 0, 0.35)"
      SURFACE="rgba(18, 19, 24, 0.94)"
      SURFACE_ALT="rgba(255, 255, 255, 0.06)"
      SURFACE_HOVER="rgba(255, 255, 255, 0.12)"
      WATER_SHEEN="#1b1c24"
      WATER_RIM="rgba(255, 255, 255, 0.14)"
      WATER_DEPTH="#0d0e12"
      LIQUID_SHEEN="rgba(255, 255, 255, 0.10)"
      LIQUID_RIM="rgba(255, 255, 255, 0.22)"
      LIQUID_GLOW="rgba(255, 255, 255, 0.14)"
      BORDER_SUBTLE="rgba(255, 255, 255, 0.09)"
      BORDER_ACTIVE="rgba(255, 255, 255, 0.24)"
      TEXT_PRIMARY="#f4f4f6"
      TEXT_SECONDARY="#a1a7b3"
      TEXT_MUTED="#6b7280"
      ACCENT="#e4e4e7"
      ACCENT_ALT="#9ca3af"
      ACCENT_BRIGHT="#ffffff"
      ACCENT_SOFT="rgba(255, 255, 255, 0.12)"
      ACCENT_GLOW="rgba(255, 255, 255, 0.20)"
      SOLID_BG="#111216"
      SOLID_ALT="#1b1d24"
      SOLID_HOVER="#262934"
      CARD_RADIUS="12px"
      ;;
    split-pills)
      THEME_STYLE="split-pills"
      BAR_BG="rgba(18, 20, 30, 0.88)"
      BAR_BG_ALT="rgba(24, 27, 40, 0.94)"
      BAR_BORDER="rgba(122, 162, 247, 0.30)"
      BAR_GLOW="rgba(122, 162, 247, 0.24)"
      SURFACE="rgba(20, 22, 34, 0.88)"
      SURFACE_ALT="rgba(122, 162, 247, 0.10)"
      SURFACE_HOVER="rgba(122, 162, 247, 0.20)"
      WATER_SHEEN="rgba(122, 162, 247, 0.12)"
      WATER_RIM="rgba(125, 207, 255, 0.28)"
      WATER_DEPTH="rgba(13, 15, 24, 0.92)"
      LIQUID_SHEEN="rgba(125, 207, 255, 0.16)"
      LIQUID_RIM="rgba(122, 162, 247, 0.38)"
      LIQUID_GLOW="rgba(122, 162, 247, 0.36)"
      BORDER_SUBTLE="rgba(192, 202, 245, 0.12)"
      BORDER_ACTIVE="rgba(125, 207, 255, 0.65)"
      TEXT_PRIMARY="#e2e8f0"
      TEXT_SECONDARY="#a9b1d6"
      TEXT_MUTED="#64748b"
      ACCENT="#7aa2f7"
      ACCENT_ALT="#38bdf8"
      ACCENT_BRIGHT="#7dcfff"
      ACCENT_SOFT="rgba(122, 162, 247, 0.22)"
      ACCENT_GLOW="rgba(56, 189, 248, 0.36)"
      SOLID_BG="#141621"
      SOLID_ALT="#1d2130"
      SOLID_HOVER="#282d42"
      CARD_RADIUS="16px"
      ;;
    *)
      THEME_STYLE="floating-islands"
      BAR_BG="rgba(14, 12, 26, 0.82)"
      BAR_BG_ALT="rgba(22, 18, 40, 0.88)"
      BAR_BORDER="rgba(139, 92, 246, 0.38)"
      BAR_GLOW="rgba(139, 92, 246, 0.26)"
      SURFACE="rgba(14, 12, 26, 0.86)"
      SURFACE_ALT="rgba(28, 22, 52, 0.76)"
      SURFACE_HOVER="rgba(46, 36, 82, 0.86)"
      GLASS_HIGHLIGHT="rgba(255, 255, 255, 0.22)"
      WATER_SHEEN="rgba(30, 24, 56, 0.78)"
      WATER_RIM="rgba(155, 118, 255, 0.36)"
      WATER_DEPTH="rgba(10, 8, 20, 0.90)"
      LIQUID_SHEEN="rgba(255, 255, 255, 0.16)"
      LIQUID_RIM="rgba(220, 204, 255, 0.40)"
      LIQUID_GLOW="rgba(168, 85, 247, 0.44)"
      BORDER_SUBTLE="rgba(255, 255, 255, 0.10)"
      BORDER_ACTIVE="rgba(168, 85, 247, 0.70)"
      TEXT_PRIMARY="#f3f0ff"
      TEXT_SECONDARY="#c4b5fd"
      TEXT_MUTED="#8e82b4"
      ACCENT="#8b5cf6"
      ACCENT_ALT="#a855f7"
      ACCENT_BRIGHT="#c084fc"
      ACCENT_SOFT="rgba(139, 92, 246, 0.24)"
      ACCENT_GLOW="rgba(168, 85, 247, 0.48)"
      GREEN="#22c55e"
      WARNING="#f59e0b"
      DANGER="#ef4444"
      DANGER_SOFT="rgba(239, 68, 68, 0.20)"
      CARD_RADIUS="20px"
      ;;
  esac
}

apply_palette_override() {
  local p="$1"
  [[ "$p" == "style-default" || -z "$p" ]] && return 0

  case "$p" in
    catppuccin)
      BAR_BG="rgba(24, 24, 37, 0.78)"
      BAR_BG_ALT="rgba(30, 30, 46, 0.86)"
      SURFACE="rgba(24, 24, 37, 0.86)"
      SURFACE_ALT="rgba(49, 50, 68, 0.72)"
      SURFACE_HOVER="rgba(69, 71, 90, 0.84)"
      SOLID_BG="#181825"
      SOLID_ALT="#232436"
      SOLID_HOVER="#313244"
      WATER_SHEEN="rgba(203, 166, 247, 0.14)"
      WATER_RIM="rgba(203, 166, 247, 0.34)"
      WATER_DEPTH="rgba(17, 17, 27, 0.90)"
      BAR_BORDER="rgba(180, 190, 254, 0.32)"
      BAR_GLOW="rgba(203, 166, 247, 0.28)"
      BORDER_SUBTLE="rgba(205, 214, 244, 0.12)"
      BORDER_ACTIVE="#cba6f7"
      TEXT_PRIMARY="#cdd6f4"
      TEXT_SECONDARY="#bac2de"
      TEXT_MUTED="#7f849c"
      ACCENT="#89b4fa"
      ACCENT_ALT="#cba6f7"
      ACCENT_BRIGHT="#f5c2e7"
      ACCENT_SOFT="rgba(203, 166, 247, 0.22)"
      ACCENT_GLOW="rgba(203, 166, 247, 0.45)"
      LIQUID_SHEEN="rgba(205, 214, 244, 0.18)"
      LIQUID_RIM="rgba(203, 166, 247, 0.42)"
      LIQUID_GLOW="rgba(137, 180, 250, 0.40)"
      GREEN="#a6e3a1"
      WARNING="#f9e2af"
      DANGER="#f38ba8"
      DANGER_SOFT="rgba(243, 139, 168, 0.20)"
      ;;
    rose-pine)
      BAR_BG="rgba(25, 23, 36, 0.76)"
      BAR_BG_ALT="rgba(31, 29, 46, 0.85)"
      SURFACE="rgba(25, 23, 36, 0.84)"
      SURFACE_ALT="rgba(38, 35, 58, 0.72)"
      SURFACE_HOVER="rgba(64, 61, 82, 0.84)"
      SOLID_BG="#191724"
      SOLID_ALT="#242136"
      SOLID_HOVER="#332f4a"
      WATER_SHEEN="rgba(235, 188, 186, 0.14)"
      WATER_RIM="rgba(235, 188, 186, 0.34)"
      WATER_DEPTH="rgba(18, 16, 28, 0.88)"
      BAR_BORDER="rgba(235, 188, 186, 0.32)"
      BAR_GLOW="rgba(196, 167, 231, 0.28)"
      BORDER_SUBTLE="rgba(224, 222, 244, 0.14)"
      BORDER_ACTIVE="#ebbcba"
      TEXT_PRIMARY="#e0def4"
      TEXT_SECONDARY="#c4a7e7"
      TEXT_MUTED="#908caa"
      ACCENT="#c4a7e7"
      ACCENT_ALT="#ebbcba"
      ACCENT_BRIGHT="#f6c177"
      ACCENT_SOFT="rgba(235, 188, 186, 0.22)"
      ACCENT_GLOW="rgba(235, 188, 186, 0.44)"
      LIQUID_SHEEN="rgba(255, 255, 255, 0.20)"
      LIQUID_RIM="rgba(235, 188, 186, 0.46)"
      LIQUID_GLOW="rgba(196, 167, 231, 0.42)"
      GREEN="#9ccfd8"
      WARNING="#f6c177"
      DANGER="#eb6f92"
      DANGER_SOFT="rgba(235, 111, 146, 0.20)"
      ;;
    tokyo-night)
      BAR_BG="rgba(22, 22, 30, 0.80)"
      BAR_BG_ALT="rgba(26, 27, 38, 0.88)"
      SURFACE="rgba(26, 27, 38, 0.88)"
      SURFACE_ALT="rgba(36, 40, 59, 0.74)"
      SURFACE_HOVER="rgba(52, 59, 88, 0.84)"
      SOLID_BG="#1a1b26"
      SOLID_ALT="#24283b"
      SOLID_HOVER="#343b58"
      WATER_SHEEN="rgba(122, 162, 247, 0.14)"
      WATER_RIM="rgba(125, 207, 255, 0.34)"
      WATER_DEPTH="rgba(15, 16, 24, 0.90)"
      BAR_BORDER="rgba(122, 162, 247, 0.34)"
      BAR_GLOW="rgba(125, 207, 255, 0.26)"
      BORDER_SUBTLE="rgba(192, 202, 245, 0.12)"
      BORDER_ACTIVE="#7aa2f7"
      TEXT_PRIMARY="#c0caf5"
      TEXT_SECONDARY="#a9b1d6"
      TEXT_MUTED="#565f89"
      ACCENT="#7aa2f7"
      ACCENT_ALT="#bb9af7"
      ACCENT_BRIGHT="#7dcfff"
      ACCENT_SOFT="rgba(122, 162, 247, 0.22)"
      ACCENT_GLOW="rgba(125, 207, 255, 0.42)"
      LIQUID_SHEEN="rgba(125, 207, 255, 0.16)"
      LIQUID_RIM="rgba(122, 162, 247, 0.42)"
      LIQUID_GLOW="rgba(125, 207, 255, 0.42)"
      GREEN="#9ece6a"
      WARNING="#e0af68"
      DANGER="#f7768e"
      DANGER_SOFT="rgba(247, 118, 142, 0.22)"
      ;;
    nord)
      BAR_BG="#2e3440"
      BAR_BG_ALT="#3b4252"
      SURFACE="rgba(46, 52, 64, 0.92)"
      SURFACE_ALT="rgba(59, 66, 82, 0.80)"
      SURFACE_HOVER="rgba(67, 76, 94, 0.90)"
      SOLID_BG="#2e3440"
      SOLID_ALT="#3b4252"
      SOLID_HOVER="#434c5e"
      WATER_SHEEN="#3b4252"
      WATER_RIM="#4c566a"
      WATER_DEPTH="#242933"
      BAR_BORDER="rgba(136, 192, 208, 0.30)"
      BAR_GLOW="rgba(136, 192, 208, 0.22)"
      BORDER_SUBTLE="rgba(236, 239, 244, 0.10)"
      BORDER_ACTIVE="#88c0d0"
      TEXT_PRIMARY="#eceff4"
      TEXT_SECONDARY="#d8dee9"
      TEXT_MUTED="#81a1c1"
      ACCENT="#88c0d0"
      ACCENT_ALT="#81a1c1"
      ACCENT_BRIGHT="#8fbcbb"
      ACCENT_SOFT="rgba(136, 192, 208, 0.22)"
      ACCENT_GLOW="rgba(136, 192, 208, 0.38)"
      LIQUID_SHEEN="rgba(236, 239, 244, 0.14)"
      LIQUID_RIM="rgba(136, 192, 208, 0.38)"
      LIQUID_GLOW="rgba(136, 192, 208, 0.36)"
      GREEN="#a3be8c"
      WARNING="#ebcb8b"
      DANGER="#bf616a"
      DANGER_SOFT="rgba(191, 97, 106, 0.22)"
      ;;
    gruvbox)
      BAR_BG="rgba(29, 32, 33, 0.88)"
      BAR_BG_ALT="rgba(40, 40, 40, 0.92)"
      SURFACE="rgba(40, 40, 40, 0.92)"
      SURFACE_ALT="rgba(60, 56, 54, 0.78)"
      SURFACE_HOVER="rgba(80, 73, 69, 0.88)"
      SOLID_BG="#282828"
      SOLID_ALT="#3c3836"
      SOLID_HOVER="#504945"
      WATER_SHEEN="rgba(80, 73, 69, 0.40)"
      WATER_RIM="rgba(250, 189, 47, 0.28)"
      WATER_DEPTH="rgba(24, 24, 24, 0.94)"
      BAR_BORDER="rgba(250, 189, 47, 0.30)"
      BAR_GLOW="rgba(254, 128, 25, 0.24)"
      BORDER_SUBTLE="rgba(235, 219, 178, 0.12)"
      BORDER_ACTIVE="#fabd2f"
      TEXT_PRIMARY="#ebdbb2"
      TEXT_SECONDARY="#d5c4a1"
      TEXT_MUTED="#928374"
      ACCENT="#83a598"
      ACCENT_ALT="#d79921"
      ACCENT_BRIGHT="#fabd2f"
      ACCENT_SOFT="rgba(215, 153, 33, 0.22)"
      ACCENT_GLOW="rgba(250, 189, 47, 0.38)"
      LIQUID_SHEEN="rgba(235, 219, 178, 0.14)"
      LIQUID_RIM="rgba(250, 189, 47, 0.38)"
      LIQUID_GLOW="rgba(250, 189, 47, 0.36)"
      GREEN="#b8bb26"
      WARNING="#fabd2f"
      DANGER="#fb4934"
      DANGER_SOFT="rgba(251, 73, 52, 0.20)"
      ;;
    obsidian)
      BAR_BG="rgba(8, 8, 10, 0.88)"
      BAR_BG_ALT="rgba(14, 14, 18, 0.94)"
      SURFACE="rgba(10, 10, 14, 0.92)"
      SURFACE_ALT="rgba(24, 24, 30, 0.80)"
      SURFACE_HOVER="rgba(38, 38, 46, 0.90)"
      SOLID_BG="#0e0e12"
      SOLID_ALT="#18181f"
      SOLID_HOVER="#252530"
      WATER_SHEEN="rgba(255, 255, 255, 0.10)"
      WATER_RIM="rgba(255, 255, 255, 0.22)"
      WATER_DEPTH="rgba(4, 4, 6, 0.96)"
      BAR_BORDER="rgba(255, 255, 255, 0.20)"
      BAR_GLOW="rgba(255, 255, 255, 0.14)"
      BORDER_SUBTLE="rgba(255, 255, 255, 0.12)"
      BORDER_ACTIVE="rgba(244, 244, 245, 0.65)"
      TEXT_PRIMARY="#fafafa"
      TEXT_SECONDARY="#d4d4d8"
      TEXT_MUTED="#71717a"
      ACCENT="#e4e4e7"
      ACCENT_ALT="#a1a1aa"
      ACCENT_BRIGHT="#ffffff"
      ACCENT_SOFT="rgba(255, 255, 255, 0.14)"
      ACCENT_GLOW="rgba(255, 255, 255, 0.28)"
      LIQUID_SHEEN="rgba(255, 255, 255, 0.22)"
      LIQUID_RIM="rgba(255, 255, 255, 0.42)"
      LIQUID_GLOW="rgba(255, 255, 255, 0.26)"
      GREEN="#4ade80"
      WARNING="#facc15"
      DANGER="#f87171"
      DANGER_SOFT="rgba(248, 113, 113, 0.20)"
      ;;
    minimal-dark)
      BAR_BG="rgba(16, 17, 20, 0.92)"
      BAR_BG_ALT="rgba(20, 22, 26, 0.97)"
      SURFACE="rgba(18, 19, 23, 0.94)"
      SURFACE_ALT="rgba(30, 32, 39, 0.88)"
      SURFACE_HOVER="rgba(46, 49, 58, 0.95)"
      SOLID_BG="#101114"
      SOLID_ALT="#1a1c22"
      SOLID_HOVER="#2a2d37"
      WATER_SHEEN="#1b1d23"
      WATER_RIM="rgba(255, 255, 255, 0.14)"
      WATER_DEPTH="#0d0e11"
      BAR_BORDER="rgba(255, 255, 255, 0.10)"
      BAR_GLOW="rgba(0, 0, 0, 0.35)"
      BORDER_SUBTLE="rgba(255, 255, 255, 0.09)"
      BORDER_ACTIVE="rgba(255, 255, 255, 0.24)"
      TEXT_PRIMARY="#f4f4f6"
      TEXT_SECONDARY="#a1a7b3"
      TEXT_MUTED="#6b7280"
      ACCENT="#d4d4d8"
      ACCENT_ALT="#9ca3af"
      ACCENT_BRIGHT="#ffffff"
      ACCENT_SOFT="rgba(255, 255, 255, 0.11)"
      ACCENT_GLOW="rgba(255, 255, 255, 0.18)"
      LIQUID_SHEEN="rgba(255, 255, 255, 0.12)"
      LIQUID_RIM="rgba(255, 255, 255, 0.22)"
      LIQUID_GLOW="rgba(255, 255, 255, 0.14)"
      GREEN="#4ade80"
      WARNING="#f59e0b"
      DANGER="#ff5c7a"
      DANGER_SOFT="rgba(255, 92, 122, 0.20)"
      ;;
    dracula)
      BAR_BG="rgba(40, 42, 54, 0.84)"
      BAR_BG_ALT="rgba(40, 42, 54, 0.94)"
      SURFACE="rgba(40, 42, 54, 0.90)"
      SURFACE_ALT="rgba(68, 71, 90, 0.78)"
      SURFACE_HOVER="rgba(98, 114, 164, 0.55)"
      SOLID_BG="#282a36"
      SOLID_ALT="#343746"
      SOLID_HOVER="#44475a"
      WATER_SHEEN="rgba(189, 147, 249, 0.14)"
      WATER_RIM="rgba(189, 147, 249, 0.36)"
      WATER_DEPTH="rgba(30, 31, 41, 0.94)"
      BAR_BORDER="rgba(189, 147, 249, 0.34)"
      BAR_GLOW="rgba(189, 147, 249, 0.28)"
      BORDER_SUBTLE="rgba(248, 248, 242, 0.12)"
      BORDER_ACTIVE="#bd93f9"
      TEXT_PRIMARY="#f8f8f2"
      TEXT_SECONDARY="#d6d8e6"
      TEXT_MUTED="#6272a4"
      ACCENT="#bd93f9"
      ACCENT_ALT="#ff79c6"
      ACCENT_BRIGHT="#8be9fd"
      ACCENT_SOFT="rgba(189, 147, 249, 0.24)"
      ACCENT_GLOW="rgba(189, 147, 249, 0.42)"
      LIQUID_SHEEN="rgba(248, 248, 242, 0.16)"
      LIQUID_RIM="rgba(189, 147, 249, 0.42)"
      LIQUID_GLOW="rgba(255, 121, 198, 0.36)"
      GREEN="#50fa7b"
      WARNING="#f1fa8c"
      DANGER="#ff5555"
      DANGER_SOFT="rgba(255, 85, 85, 0.22)"
      ;;
    everforest)
      BAR_BG="rgba(39, 46, 51, 0.88)"
      BAR_BG_ALT="rgba(45, 53, 59, 0.95)"
      SURFACE="rgba(45, 53, 59, 0.92)"
      SURFACE_ALT="rgba(55, 65, 69, 0.82)"
      SURFACE_HOVER="rgba(71, 82, 88, 0.90)"
      SOLID_BG="#272e33"
      SOLID_ALT="#323b41"
      SOLID_HOVER="#414b50"
      WATER_SHEEN="rgba(167, 192, 128, 0.14)"
      WATER_RIM="rgba(167, 192, 128, 0.32)"
      WATER_DEPTH="rgba(30, 35, 38, 0.94)"
      BAR_BORDER="rgba(167, 192, 128, 0.30)"
      BAR_GLOW="rgba(167, 192, 128, 0.22)"
      BORDER_SUBTLE="rgba(211, 198, 170, 0.12)"
      BORDER_ACTIVE="#a7c080"
      TEXT_PRIMARY="#d3c6aa"
      TEXT_SECONDARY="#b9c0ab"
      TEXT_MUTED="#859289"
      ACCENT="#a7c080"
      ACCENT_ALT="#83c092"
      ACCENT_BRIGHT="#dbbc7f"
      ACCENT_SOFT="rgba(167, 192, 128, 0.22)"
      ACCENT_GLOW="rgba(167, 192, 128, 0.36)"
      LIQUID_SHEEN="rgba(211, 198, 170, 0.14)"
      LIQUID_RIM="rgba(167, 192, 128, 0.38)"
      LIQUID_GLOW="rgba(131, 192, 146, 0.34)"
      GREEN="#a7c080"
      WARNING="#dbbc7f"
      DANGER="#e67e80"
      DANGER_SOFT="rgba(230, 126, 128, 0.22)"
      ;;
    kanagawa)
      BAR_BG="rgba(31, 31, 40, 0.88)"
      BAR_BG_ALT="rgba(38, 38, 48, 0.95)"
      SURFACE="rgba(31, 31, 40, 0.92)"
      SURFACE_ALT="rgba(54, 54, 70, 0.80)"
      SURFACE_HOVER="rgba(73, 73, 94, 0.90)"
      SOLID_BG="#1f1f28"
      SOLID_ALT="#2a2a37"
      SOLID_HOVER="#363646"
      WATER_SHEEN="rgba(126, 156, 216, 0.14)"
      WATER_RIM="rgba(126, 156, 216, 0.32)"
      WATER_DEPTH="rgba(22, 22, 29, 0.94)"
      BAR_BORDER="rgba(126, 156, 216, 0.32)"
      BAR_GLOW="rgba(126, 156, 216, 0.24)"
      BORDER_SUBTLE="rgba(220, 215, 186, 0.12)"
      BORDER_ACTIVE="#7e9cd8"
      TEXT_PRIMARY="#dcd7ba"
      TEXT_SECONDARY="#c8c093"
      TEXT_MUTED="#727169"
      ACCENT="#7e9cd8"
      ACCENT_ALT="#957fb8"
      ACCENT_BRIGHT="#dca561"
      ACCENT_SOFT="rgba(126, 156, 216, 0.22)"
      ACCENT_GLOW="rgba(126, 156, 216, 0.38)"
      LIQUID_SHEEN="rgba(220, 215, 186, 0.14)"
      LIQUID_RIM="rgba(126, 156, 216, 0.38)"
      LIQUID_GLOW="rgba(149, 127, 184, 0.36)"
      GREEN="#98bb6c"
      WARNING="#dca561"
      DANGER="#e46876"
      DANGER_SOFT="rgba(228, 104, 118, 0.22)"
      ;;
    synthwave)
      BAR_BG="rgba(22, 15, 36, 0.86)"
      BAR_BG_ALT="rgba(30, 20, 48, 0.94)"
      SURFACE="rgba(24, 16, 40, 0.90)"
      SURFACE_ALT="rgba(46, 30, 74, 0.78)"
      SURFACE_HOVER="rgba(68, 44, 106, 0.88)"
      SOLID_BG="#160f24"
      SOLID_ALT="#23173a"
      SOLID_HOVER="#342254"
      WATER_SHEEN="rgba(54, 249, 246, 0.14)"
      WATER_RIM="rgba(255, 126, 219, 0.36)"
      WATER_DEPTH="rgba(16, 10, 28, 0.94)"
      BAR_BORDER="rgba(54, 249, 246, 0.34)"
      BAR_GLOW="rgba(255, 126, 219, 0.26)"
      BORDER_SUBTLE="rgba(255, 255, 255, 0.12)"
      BORDER_ACTIVE="#36f9f6"
      TEXT_PRIMARY="#fdfdfd"
      TEXT_SECONDARY="#e2d9f3"
      TEXT_MUTED="#8c7ba8"
      ACCENT="#36f9f6"
      ACCENT_ALT="#ff7edb"
      ACCENT_BRIGHT="#fede5d"
      ACCENT_SOFT="rgba(54, 249, 246, 0.20)"
      ACCENT_GLOW="rgba(255, 126, 219, 0.42)"
      LIQUID_SHEEN="rgba(54, 249, 246, 0.18)"
      LIQUID_RIM="rgba(255, 126, 219, 0.44)"
      LIQUID_GLOW="rgba(54, 249, 246, 0.40)"
      GREEN="#72f1b8"
      WARNING="#fede5d"
      DANGER="#fe4450"
      DANGER_SOFT="rgba(254, 68, 80, 0.24)"
      ;;
  esac
}

apply_wallpaper_palette() {
  local img="$1"
  local extracted=""

  if command -v matugen >/dev/null 2>&1; then
    extracted="$(matugen image "$img" --json hex -m dark 2>/dev/null || true)"
  fi

  if [[ -n "$extracted" ]] && command -v jq >/dev/null 2>&1; then
    local p s b
    p="$(echo "$extracted" | jq -r '.colors.dark.primary // .colors.primary.dark // empty' 2>/dev/null || true)"
    s="$(echo "$extracted" | jq -r '.colors.dark.secondary // .colors.secondary.dark // empty' 2>/dev/null || true)"
    b="$(echo "$extracted" | jq -r '.colors.dark.surface // .colors.surface.dark // empty' 2>/dev/null || true)"
    if [[ "$p" =~ ^#[0-9a-fA-F]{6}$ ]]; then
      ACCENT="$p"
      ACCENT_ALT="${s:-$p}"
      ACCENT_BRIGHT="$p"
    fi
    if [[ "$b" =~ ^#[0-9a-fA-F]{6}$ ]]; then
      local r g bl
      r=$((16#${b:1:2}))
      g=$((16#${b:3:2}))
      bl=$((16#${b:5:2}))
      BAR_BG="rgba($r, $g, $bl, 0.78)"
      SURFACE="rgba($r, $g, $bl, 0.86)"
    fi
  elif [[ -x "$WAYBAR_DIR/scripts/extract-accent.py" ]]; then
    local hex
    hex="$("$WAYBAR_DIR/scripts/extract-accent.py" "$img" 2>/dev/null || true)"
    if [[ "$hex" =~ ^#[0-9a-fA-F]{6}$ ]]; then
      ACCENT="$hex"
      ACCENT_ALT="$hex"
      ACCENT_BRIGHT="$hex"
    fi
  fi

  local glass_a="0.72"
  local surf_a="0.78"
  local _im_bin
  _im_bin="$(command -v magick 2>/dev/null || command -v convert 2>/dev/null || true)"
  if [[ -n "$_im_bin" ]]; then
    local lum
    lum="$("$_im_bin" "$img" -colorspace Gray -format "%[fx:mean]" info: 2>/dev/null || echo 0.35)"
    if awk "BEGIN{exit !($lum > 0.55)}"; then
      glass_a="0.86"
      surf_a="0.90"
    elif awk "BEGIN{exit !($lum < 0.25)}"; then
      glass_a="0.60"
      surf_a="0.68"
    fi
  fi

  if [[ "$ACCENT" =~ ^#[0-9a-fA-F]{6}$ ]]; then
    local ar ag ab
    ar=$((16#${ACCENT:1:2}))
    ag=$((16#${ACCENT:3:2}))
    ab=$((16#${ACCENT:5:2}))
    BAR_BG="rgba(14, 14, 24, $glass_a)"
    SURFACE="rgba(16, 16, 28, $surf_a)"
    BAR_BORDER="rgba($ar, $ag, $ab, 0.42)"
    BAR_GLOW="rgba($ar, $ag, $ab, 0.28)"
    WATER_RIM="rgba($ar, $ag, $ab, 0.36)"
    LIQUID_SHEEN="rgba(255, 255, 255, 0.20)"
    LIQUID_RIM="rgba($ar, $ag, $ab, 0.52)"
    LIQUID_GLOW="rgba($ar, $ag, $ab, 0.46)"
    BORDER_SUBTLE="rgba($ar, $ag, $ab, 0.30)"
    BORDER_ACTIVE="rgba($ar, $ag, $ab, 0.72)"
    ACCENT_SOFT="rgba($ar, $ag, $ab, 0.22)"
    ACCENT_GLOW="rgba($ar, $ag, $ab, 0.48)"
  fi
}

set_style_defaults "$THEME"
apply_palette_override "$PALETTE"

if [[ "$WALLPAPER_MODE" -eq 1 ]]; then
  if wp="$(detect_wallpaper)"; then
    echo "$wp" > "$STATE_DIR/wallpaper-path"
    apply_wallpaper_palette "$wp"
  fi
fi

# User Appearance overrides from ~/.config/waybar-shell/config.json (v5.3+)
SHELL_JSON="${XDG_CONFIG_HOME:-$HOME/.config}/waybar-shell/config.json"
if [[ -f "$SHELL_JSON" ]] && command -v python3 >/dev/null 2>&1; then
  IFS=$'\t' read -r _ov_rad _ov_acc <<EOF
$(python3 - "$SHELL_JSON" <<'PY' 2>/dev/null || true
import json, sys
try:
    a = json.loads(open(sys.argv[1], encoding="utf-8").read()).get("appearance", {})
    print(f"{a.get('card_radius', '')}\t{a.get('accent_override', '')}")
except Exception:
    print("\t")
PY
)
EOF
  if [[ "$_ov_rad" =~ ^[0-9]+px$ ]]; then
    CARD_RADIUS="$_ov_rad"
  fi
  if [[ "$_ov_acc" =~ ^#[0-9a-fA-F]{6}$ ]]; then
    ACCENT="$_ov_acc"
    ACCENT_BRIGHT="$_ov_acc"
    ACCENT_ALT="$_ov_acc"
    _oar=$((16#${_ov_acc:1:2})); _oag=$((16#${_ov_acc:3:2})); _oab=$((16#${_ov_acc:5:2}))
    ACCENT_SOFT="rgba($_oar, $_oag, $_oab, 0.22)"
    ACCENT_GLOW="rgba($_oar, $_oag, $_oab, 0.42)"
    BORDER_ACTIVE="rgba($_oar, $_oag, $_oab, 0.72)"
    LIQUID_GLOW="rgba($_oar, $_oag, $_oab, 0.38)"
  fi
fi

# Choose dark or light foreground text on $ACCENT fills based on perceived brightness
if [[ "$ACCENT" =~ ^#[0-9a-fA-F]{6}$ ]]; then
  _ar=$((16#${ACCENT:1:2}))
  _ag=$((16#${ACCENT:3:2}))
  _ab=$((16#${ACCENT:5:2}))
  _alum=$(( (2126 * _ar + 7152 * _ag + 722 * _ab) / 2550 ))
  if (( _alum > 480 )); then
    ON_ACCENT="#101114"
  else
    ON_ACCENT="#ffffff"
  fi
fi

[ -f "$WAYBAR_DIR/style-tokens.css" ] || : > "$WAYBAR_DIR/style-tokens.css"
cat > "$WAYBAR_DIR/colors.css" <<EOF
/* Generated by generate-colors.sh — style: $THEME, palette: $PALETTE (wallpaper_mode=$WALLPAPER_MODE) */
@import "style-tokens.css";
@define-color bar_bg $BAR_BG;
@define-color bar_bg_alt $BAR_BG_ALT;
@define-color bar_border $BAR_BORDER;
@define-color bar_glow $BAR_GLOW;
@define-color surface $SURFACE;
@define-color surface_alt $SURFACE_ALT;
@define-color surface_hover $SURFACE_HOVER;
@define-color glass_highlight $GLASS_HIGHLIGHT;
@define-color water_sheen $WATER_SHEEN;
@define-color water_rim $WATER_RIM;
@define-color water_depth $WATER_DEPTH;
@define-color liquid_sheen $LIQUID_SHEEN;
@define-color liquid_rim $LIQUID_RIM;
@define-color liquid_glow $LIQUID_GLOW;
@define-color neu_light $NEU_LIGHT;
@define-color neu_dark $NEU_DARK;
@define-color border_subtle $BORDER_SUBTLE;
@define-color border_active $BORDER_ACTIVE;
@define-color text_primary $TEXT_PRIMARY;
@define-color text_secondary $TEXT_SECONDARY;
@define-color text_muted $TEXT_MUTED;
@define-color accent $ACCENT;
@define-color accent_alt $ACCENT_ALT;
@define-color accent_bright $ACCENT_BRIGHT;
@define-color accent_soft $ACCENT_SOFT;
@define-color accent_glow $ACCENT_GLOW;
@define-color on_accent $ON_ACCENT;
@define-color green $GREEN;
@define-color warning $WARNING;
@define-color danger $DANGER;
@define-color danger_soft $DANGER_SOFT;
EOF

cat > "$EWW_DIR/colors.scss" <<EOF
// Generated by generate-colors.sh — style: $THEME, palette: $PALETTE (wallpaper_mode=$WALLPAPER_MODE)
\$theme-name: "$THEME";
\$theme-style: "$THEME_STYLE";
\$palette-name: "$PALETTE";
\$card-radius: $CARD_RADIUS;
\$bar-bg: $BAR_BG;
\$bar-bg-alt: $BAR_BG_ALT;
\$bar-border: $BAR_BORDER;
\$bar-glow: $BAR_GLOW;
\$surface: $SURFACE;
\$surface-alt: $SURFACE_ALT;
\$surface-hover: $SURFACE_HOVER;
\$solid-bg: $SOLID_BG;
\$solid-alt: $SOLID_ALT;
\$solid-hover: $SOLID_HOVER;
\$glass-highlight: $GLASS_HIGHLIGHT;
\$water-sheen: $WATER_SHEEN;
\$water-rim: $WATER_RIM;
\$water-depth: $WATER_DEPTH;
\$liquid-sheen: $LIQUID_SHEEN;
\$liquid-rim: $LIQUID_RIM;
\$liquid-glow: $LIQUID_GLOW;
\$hitbox-bg: rgba(0, 0, 0, 0.005);
\$border-subtle: $BORDER_SUBTLE;
\$border-active: $BORDER_ACTIVE;
\$text-primary: $TEXT_PRIMARY;
\$text-secondary: $TEXT_SECONDARY;
\$text-muted: $TEXT_MUTED;
\$accent: $ACCENT;
\$accent-alt: $ACCENT_ALT;
\$accent-bright: $ACCENT_BRIGHT;
\$accent-soft: $ACCENT_SOFT;
\$accent-glow: $ACCENT_GLOW;
\$on-accent: $ON_ACCENT;
\$green: $GREEN;
\$warning: $WARNING;
\$danger: $DANGER;
\$danger-soft: $DANGER_SOFT;
\$swatch-glass: #89b4fa;
\$swatch-liquid: #ebbcba;
\$swatch-islands: #8b5cf6;
\$swatch-neu: #88c0d0;
\$swatch-cyber: #00f0ff;
\$swatch-minimal: #fabd2f;
\$swatch-dock: #cba6f7;
\$swatch-minimal-solid: #e4e4e7;
\$swatch-split-pills: #7aa2f7;
\$pal-default: #8b5cf6;
\$pal-catppuccin: #cba6f7;
\$pal-rose: #ebbcba;
\$pal-tokyo: #7aa2f7;
\$pal-nord: #88c0d0;
\$pal-gruvbox: #fabd2f;
\$pal-obsidian: #e4e4e7;
\$pal-minimal-dark: #a1a7b3;
\$pal-dracula: #bd93f9;
\$pal-everforest: #a7c080;
\$pal-kanagawa: #7e9cd8;
\$pal-synthwave: #36f9f6;
EOF

if [[ ! -f "$EWW_DIR/colors-art.scss" ]]; then
  cat > "$EWW_DIR/colors-art.scss" <<EOF
\$art-accent: \$accent;
\$art-accent-secondary: \$accent-alt;
\$art-accent-glow: \$accent-glow;
\$art-accent-soft: \$accent-soft;
EOF
fi

LOCK_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/lock"
REPO_ROOT="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/../.." && pwd)"
STYLE_ENGINE="$REPO_ROOT/scripts/style-engine.py"
if [[ -d "$LOCK_DIR" ]]; then
  POPUP_STYLE="glass"
  [[ -f "$STATE_DIR/popup-style" ]] && POPUP_STYLE="$(<"$STATE_DIR/popup-style")"
  if [[ -f "$STYLE_ENGINE" ]] && command -v python3 >/dev/null 2>&1; then
    POPUP_STYLE="$(python3 "$STYLE_ENGINE" --validate "$POPUP_STYLE" 2>/dev/null | jq -r '.resolved // "glass"' 2>/dev/null || echo glass)"
  fi

  _sr=20; _sg=20; _sb=30
  if [[ "$SOLID_BG" =~ ^#[0-9a-fA-F]{6}$ ]]; then
    _sr=$((16#${SOLID_BG:1:2}))
    _sg=$((16#${SOLID_BG:3:2}))
    _sb=$((16#${SOLID_BG:5:2}))
  fi
  if [[ "$POPUP_STYLE" == "minimal" || "$POPUP_STYLE" == "oled" || "$POPUP_STYLE" == "tui" || "$POPUP_STYLE" == "brutalist" || "$POPUP_STYLE" == "bauhaus" || "$POPUP_STYLE" == "swiss" || "$POPUP_STYLE" == "monochrome" || "$POPUP_STYLE" == "pixel-art" || "$POPUP_STYLE" == "retro-desktop" || "$POPUP_STYLE" == "constructivist" ]]; then
    LOCK_PANEL_BG="$SOLID_BG"
    LOCK_SURF="rgba($_sr,$_sg,$_sb,0.92)"
    LOCK_SURF_HOVER="$SOLID_HOVER"
    LOCK_SURF_LIGHT="$SOLID_ALT"
    LOCK_INPUT_BG="$SOLID_ALT"
    LOCK_GLOW="rgba(0,0,0,0.0)"
    LOCK_BORDER="$BORDER_SUBTLE"
  else
    LOCK_PANEL_BG="rgba($_sr,$_sg,$_sb,0.88)"
    LOCK_SURF="rgba($_sr,$_sg,$_sb,0.58)"
    LOCK_SURF_HOVER="$SURFACE_HOVER"
    LOCK_SURF_LIGHT="rgba(255,255,255,0.08)"
    LOCK_INPUT_BG="rgba($_sr,$_sg,$_sb,0.68)"
    LOCK_GLOW="$ACCENT_GLOW"
    LOCK_BORDER="$BORDER_ACTIVE"
  fi

  cat > "$LOCK_DIR/colors-waybar" <<EOF
# Synced from Milkyway Shell generate-colors.sh — style: $THEME, palette: $PALETTE, surface: $POPUP_STYLE
waybar_accent = $ACCENT
waybar_accent2 = $ACCENT_BRIGHT
waybar_accent_bright = $ACCENT_BRIGHT
waybar_border = $LOCK_BORDER
waybar_border_typing = $ACCENT_BRIGHT
waybar_glow = $LOCK_GLOW
waybar_ring_glow = $ACCENT_GLOW
waybar_bg_tint = $ACCENT_SOFT
waybar_vignette = rgba($_sr,$_sg,$_sb,0.62)
waybar_text = $TEXT_PRIMARY
waybar_text_dim = $TEXT_SECONDARY
waybar_text_muted = $TEXT_MUTED
waybar_surface = $LOCK_SURF
waybar_surface_hover = $LOCK_SURF_HOVER
waybar_surface_light = $LOCK_SURF_LIGHT
waybar_panel_bg = $LOCK_PANEL_BG
waybar_input_bg = $LOCK_INPUT_BG
waybar_on_accent = $ON_ACCENT
waybar_error = $DANGER
waybar_success = $GREEN
waybar_warning = $WARNING
waybar_tint_hex = $SOLID_BG
waybar_solid_alt_hex = $SOLID_ALT
waybar_popup_style = $POPUP_STYLE
waybar_card_radius = $CARD_RADIUS
EOF
fi

ROFI_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/rofi"
if [[ -d "$ROFI_DIR/themes" ]]; then
  POPUP_STYLE="${POPUP_STYLE:-glass}"
  [[ -f "$STATE_DIR/popup-style" ]] && POPUP_STYLE="$(<"$STATE_DIR/popup-style")"
  ROFI_MODE="glass"
  [[ "$POPUP_STYLE" == "minimal" || "$POPUP_STYLE" == "oled" || "$POPUP_STYLE" == "tui" || "$POPUP_STYLE" == "brutalist" || "$POPUP_STYLE" == "bauhaus" || "$POPUP_STYLE" == "swiss" || "$POPUP_STYLE" == "monochrome" || "$POPUP_STYLE" == "pixel-art" || "$POPUP_STYLE" == "retro-desktop" || "$POPUP_STYLE" == "constructivist" ]] && ROFI_MODE="minimal"

  _sr=24; _sg=24; _sb=37
  if [[ "$SOLID_BG" =~ ^#[0-9a-fA-F]{6}$ ]]; then
    _sr=$((16#${SOLID_BG:1:2})); _sg=$((16#${SOLID_BG:3:2})); _sb=$((16#${SOLID_BG:5:2}))
  fi
  _ar=137; _ag=180; _ab=250
  if [[ "$ACCENT" =~ ^#[0-9a-fA-F]{6}$ ]]; then
    _ar=$((16#${ACCENT:1:2})); _ag=$((16#${ACCENT:3:2})); _sb_unused=0; _ab=$((16#${ACCENT:5:2}))
  fi

  if [[ "$ROFI_MODE" == "minimal" ]]; then
    ROFI_WIN_BG="$SOLID_BG"
    ROFI_SURF_BG="$SOLID_ALT"
    ROFI_ELEV_BG="$SOLID_HOVER"
  else
    ROFI_WIN_BG="rgba($_sr, $_sg, $_sb, 89%)"
    ROFI_SURF_BG="rgba($_sr, $_sg, $_sb, 95%)"
    ROFI_ELEV_BG="$SOLID_HOVER"
  fi

  cat > "$ROFI_DIR/themes/colors.rasi" <<EOF
/* Auto-synced by generate-colors.sh — style: $THEME, palette: $PALETTE, surface: $POPUP_STYLE */
* {
    bg-window:      $ROFI_WIN_BG;
    bg-surface:     $ROFI_SURF_BG;
    bg-elevated:    $ROFI_ELEV_BG;
    bg-subtle:      rgba(255, 255, 255, 5%);
    bg-accent-soft: rgba($_ar, $_ag, $_ab, 16%);

    border-subtle:  rgba(255, 255, 255, 10%);
    border-active:  rgba($_ar, $_ag, $_ab, 48%);

    fg-primary:     $TEXT_PRIMARY;
    fg-secondary:   $TEXT_SECONDARY;
    fg-muted:       $TEXT_MUTED;
    accent:         $ACCENT;
    accent-alt:     $ACCENT_BRIGHT;
    on-accent:      $ON_ACCENT;
    urgent-color:   $DANGER;
}
EOF
fi

SWAYNC_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/swaync"
if [[ -d "$SWAYNC_DIR" ]]; then
  _sr=20; _sg=22; _sb=36
  if [[ "$SOLID_BG" =~ ^#[0-9a-fA-F]{6}$ ]]; then
    _sr=$((16#${SOLID_BG:1:2})); _sg=$((16#${SOLID_BG:3:2})); _sb=$((16#${SOLID_BG:5:2}))
  fi
  _ar=137; _ag=180; _ab=250
  if [[ "$ACCENT" =~ ^#[0-9a-fA-F]{6}$ ]]; then
    _ar=$((16#${ACCENT:1:2})); _ag=$((16#${ACCENT:3:2})); _ab=$((16#${ACCENT:5:2}))
  fi
  cat > "$SWAYNC_DIR/colors-waybar.css" <<EOF
/* Auto-synced by generate-colors.sh — style: $THEME, palette: $PALETTE */
@define-color cc-bg $SURFACE;
@define-color noti-border-color $BORDER_SUBTLE;
@define-color noti-bg $SURFACE_ALT;
@define-color noti-bg-opaque $SOLID_ALT;
@define-color noti-bg-darker $SOLID_BG;
@define-color noti-bg-hover $SURFACE_HOVER;
@define-color noti-bg-hover-opaque $SOLID_HOVER;
@define-color noti-bg-focus $SURFACE_HOVER;
@define-color noti-close-bg rgba(255, 255, 255, 0.10);
@define-color noti-close-bg-hover rgba($_ar, $_ag, $_ab, 0.35);
@define-color text-color $TEXT_PRIMARY;
@define-color text-color-disabled $TEXT_MUTED;
@define-color bg-selected $ACCENT;
@define-color mw-accent $ACCENT;
@define-color mw-accent-bright $ACCENT_BRIGHT;
@define-color mw-on-accent $ON_ACCENT;
@define-color mw-danger $DANGER;
@define-color mw-border-active $BORDER_ACTIVE;

:root {
  --cc-bg: rgba($_sr, $_sg, $_sb, 0.90);
  --noti-border-color: rgba($_ar, $_ag, $_ab, 0.28);
  --noti-bg: $_sr, $_sg, $_sb;
  --noti-bg-alpha: 0.78;
  --noti-bg-darker: $SOLID_BG;
  --noti-bg-hover: $SOLID_HOVER;
  --noti-bg-focus: $SURFACE_HOVER;
  --noti-close-bg: rgba(255, 255, 255, 0.10);
  --noti-close-bg-hover: rgba($_ar, $_ag, $_ab, 0.34);
  --text-color: $TEXT_PRIMARY;
  --text-color-disabled: $TEXT_MUTED;
  --bg-selected: $ACCENT;
  --mw-accent: $ACCENT;
  --mw-accent-bright: $ACCENT_BRIGHT;
  --mw-accent-soft: rgba($_ar, $_ag, $_ab, 0.20);
  --mw-text-secondary: $TEXT_SECONDARY;
  --mw-danger: $DANGER;
  --mw-danger-soft: $DANGER_SOFT;
  --mw-glass-sheen: $GLASS_HIGHLIGHT;
  --border-radius: $CARD_RADIUS;
}
EOF
  if command -v swaync-client >/dev/null 2>&1 && pgrep -x swaync >/dev/null 2>&1; then
    swaync-client -rs >/dev/null 2>&1 || true
  fi
fi

# Emit unified 28-style design tokens across Waybar, Eww, SwayNC, Rofi, Wlogout & Lockscreen
if [[ -f "$STYLE_ENGINE" ]] && command -v python3 >/dev/null 2>&1; then
  python3 "$STYLE_ENGINE" --emit "${POPUP_STYLE:-glass}" >/dev/null 2>&1 || true
  if command -v swaync-client >/dev/null 2>&1 && pgrep -x swaync >/dev/null 2>&1; then
    swaync-client -rs >/dev/null 2>&1 || true
  fi
fi
