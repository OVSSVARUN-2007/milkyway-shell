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
  if [[ -n "$WALLPAPER_PATH" && -f "$WALLPAPER_PATH" ]]; then
    echo "$WALLPAPER_PATH"
    return 0
  fi
  if [[ -f "$STATE_DIR/wallpaper-path" ]]; then
    local cached
    cached="$(<"$STATE_DIR/wallpaper-path")"
    if [[ -f "$cached" ]]; then
      echo "$cached"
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
  if command -v magick >/dev/null 2>&1; then
    local lum
    lum="$(magick "$img" -colorspace Gray -format "%[fx:mean]" info: 2>/dev/null || echo 0.35)"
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

cat > "$WAYBAR_DIR/colors.css" <<EOF
/* Generated by generate-colors.sh — style: $THEME, palette: $PALETTE (wallpaper_mode=$WALLPAPER_MODE) */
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
\$pal-default: #8b5cf6;
\$pal-catppuccin: #cba6f7;
\$pal-rose: #ebbcba;
\$pal-tokyo: #7aa2f7;
\$pal-nord: #88c0d0;
\$pal-gruvbox: #fabd2f;
\$pal-obsidian: #e4e4e7;
EOF

if [[ ! -f "$EWW_DIR/colors-art.scss" ]]; then
  cat > "$EWW_DIR/colors-art.scss" <<EOF
\$art-accent: \$accent;
\$art-accent-glow: \$accent-glow;
\$art-accent-soft: \$accent-soft;
EOF
fi
