#!/usr/bin/env bash
# generate-colors.sh — Generates shared colors.css (Waybar) and colors.scss (eww)
# from fixed theme palettes or from a wallpaper via matugen / pywal / fallback.

set -euo pipefail

WAYBAR_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/waybar"
EWW_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/eww"
STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/waybar-shell"
mkdir -p "$STATE_DIR" "$WAYBAR_DIR" "$EWW_DIR"

THEME=""
WALLPAPER_MODE=0
WALLPAPER_PATH=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --theme)
      THEME="${2:-floating-purple}"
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
  if [[ -f "$STATE_DIR/theme" ]]; then
    THEME="$(<"$STATE_DIR/theme")"
  else
    THEME="floating-purple"
  fi
fi

# Detect current wallpaper if --wallpaper was passed without an explicit path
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

# Set fixed palette defaults per theme (floating-* and flat-* share layouts with distinct palettes)
set_fixed_palette() {
  local t="$1"
  BAR_BG="rgba(12, 10, 24, 0.80)"
  BAR_BG_ALT="rgba(18, 14, 34, 0.86)"
  SURFACE="rgba(13, 11, 26, 0.86)"
  SURFACE_ALT="rgba(255, 255, 255, 0.05)"
  SURFACE_HOVER="rgba(255, 255, 255, 0.11)"
  GLASS_HIGHLIGHT="rgba(255, 255, 255, 0.12)"
  WATER_SHEEN="rgba(28, 22, 52, 0.72)"
  WATER_RIM="rgba(155, 118, 255, 0.34)"
  WATER_DEPTH="rgba(8, 7, 18, 0.88)"
  BORDER_SUBTLE="rgba(255, 255, 255, 0.10)"
  GREEN="#22c55e"
  WARNING="#f59e0b"
  DANGER="#ef4444"
  DANGER_SOFT="rgba(239, 68, 68, 0.20)"

  case "$t" in
    flat-blue)
      THEME_STYLE="flat"
      BAR_BG="rgba(9, 12, 24, 0.84)"
      BAR_BG_ALT="rgba(14, 19, 38, 0.90)"
      BAR_BORDER="rgba(104, 130, 255, 0.32)"
      BAR_GLOW="rgba(79, 107, 255, 0.22)"
      SURFACE="rgba(10, 13, 26, 0.88)"
      SURFACE_ALT="rgba(255, 255, 255, 0.05)"
      SURFACE_HOVER="rgba(255, 255, 255, 0.11)"
      WATER_SHEEN="rgba(18, 25, 52, 0.78)"
      WATER_RIM="rgba(104, 130, 255, 0.30)"
      WATER_DEPTH="rgba(7, 9, 20, 0.92)"
      BORDER_ACTIVE="rgba(124, 92, 255, 0.68)"
      TEXT_PRIMARY="#eef2ff"
      TEXT_SECONDARY="#a5b4fc"
      TEXT_MUTED="#7988b4"
      ACCENT="#4f6bff"
      ACCENT_ALT="#7c5cff"
      ACCENT_BRIGHT="#8b9eff"
      ACCENT_SOFT="rgba(79, 107, 255, 0.24)"
      ACCENT_GLOW="rgba(124, 92, 255, 0.45)"
      ;;
    flat-purple)
      THEME_STYLE="flat"
      BAR_BORDER="rgba(168, 130, 255, 0.36)"
      BAR_GLOW="rgba(139, 92, 246, 0.28)"
      BORDER_ACTIVE="rgba(168, 85, 247, 0.70)"
      TEXT_PRIMARY="#f3f0ff"
      TEXT_SECONDARY="#c4b5fd"
      TEXT_MUTED="#8e82b4"
      ACCENT="#8b5cf6"
      ACCENT_ALT="#a855f7"
      ACCENT_BRIGHT="#c084fc"
      ACCENT_SOFT="rgba(139, 92, 246, 0.24)"
      ACCENT_GLOW="rgba(168, 85, 247, 0.48)"
      ;;
    floating-blue)
      THEME_STYLE="floating"
      BAR_BG="rgba(8, 12, 22, 0.56)"
      BAR_BG_ALT="rgba(14, 20, 36, 0.68)"
      BAR_BORDER="rgba(56, 189, 248, 0.36)"
      BAR_GLOW="rgba(59, 130, 246, 0.28)"
      SURFACE="rgba(9, 13, 24, 0.68)"
      SURFACE_ALT="rgba(255, 255, 255, 0.06)"
      SURFACE_HOVER="rgba(255, 255, 255, 0.13)"
      BORDER_ACTIVE="rgba(56, 189, 248, 0.70)"
      TEXT_PRIMARY="#eff6ff"
      TEXT_SECONDARY="#93c5fd"
      TEXT_MUTED="#7390b8"
      ACCENT="#3b82f6"
      ACCENT_ALT="#06b6d4"
      ACCENT_BRIGHT="#38bdf8"
      ACCENT_SOFT="rgba(59, 130, 246, 0.24)"
      ACCENT_GLOW="rgba(56, 189, 248, 0.45)"
      ;;
    emerald-glass)
      THEME_STYLE="floating"
      BAR_BG="rgba(7, 14, 13, 0.56)"
      BAR_BG_ALT="rgba(12, 22, 20, 0.68)"
      BAR_BORDER="rgba(52, 211, 153, 0.36)"
      BAR_GLOW="rgba(16, 185, 129, 0.26)"
      SURFACE="rgba(8, 15, 14, 0.68)"
      SURFACE_ALT="rgba(255, 255, 255, 0.06)"
      SURFACE_HOVER="rgba(255, 255, 255, 0.13)"
      BORDER_ACTIVE="rgba(52, 211, 153, 0.70)"
      TEXT_PRIMARY="#ecfdf5"
      TEXT_SECONDARY="#a7f3d0"
      TEXT_MUTED="#6fa390"
      ACCENT="#10b981"
      ACCENT_ALT="#059669"
      ACCENT_BRIGHT="#34d399"
      ACCENT_SOFT="rgba(16, 185, 129, 0.24)"
      ACCENT_GLOW="rgba(52, 211, 153, 0.45)"
      ;;
    crimson-glass)
      THEME_STYLE="floating"
      BAR_BG="rgba(14, 8, 12, 0.56)"
      BAR_BG_ALT="rgba(24, 12, 18, 0.68)"
      BAR_BORDER="rgba(251, 113, 133, 0.38)"
      BAR_GLOW="rgba(244, 63, 94, 0.28)"
      SURFACE="rgba(16, 9, 13, 0.68)"
      SURFACE_ALT="rgba(255, 255, 255, 0.06)"
      SURFACE_HOVER="rgba(255, 255, 255, 0.13)"
      BORDER_ACTIVE="rgba(251, 113, 133, 0.72)"
      TEXT_PRIMARY="#fff1f2"
      TEXT_SECONDARY="#fecdd3"
      TEXT_MUTED="#a67582"
      ACCENT="#f43f5e"
      ACCENT_ALT="#e11d48"
      ACCENT_BRIGHT="#fb7185"
      ACCENT_SOFT="rgba(244, 63, 94, 0.24)"
      ACCENT_GLOW="rgba(251, 113, 133, 0.45)"
      ;;
    black-glass)
      THEME_STYLE="floating"
      BAR_BG="rgba(4, 4, 7, 0.58)"
      BAR_BG_ALT="rgba(10, 10, 14, 0.70)"
      BAR_BORDER="rgba(255, 255, 255, 0.20)"
      BAR_GLOW="rgba(255, 255, 255, 0.12)"
      SURFACE="rgba(6, 6, 10, 0.70)"
      SURFACE_ALT="rgba(255, 255, 255, 0.07)"
      SURFACE_HOVER="rgba(255, 255, 255, 0.14)"
      WATER_SHEEN="rgba(255, 255, 255, 0.10)"
      WATER_RIM="rgba(255, 255, 255, 0.22)"
      WATER_DEPTH="rgba(3, 3, 6, 0.78)"
      BORDER_ACTIVE="rgba(244, 244, 245, 0.55)"
      TEXT_PRIMARY="#fafafa"
      TEXT_SECONDARY="#d4d4d8"
      TEXT_MUTED="#8c8c96"
      ACCENT="#a1a1aa"
      ACCENT_ALT="#e4e4e7"
      ACCENT_BRIGHT="#ffffff"
      ACCENT_SOFT="rgba(255, 255, 255, 0.14)"
      ACCENT_GLOW="rgba(255, 255, 255, 0.25)"
      ;;
    black-theme|black)
      THEME_STYLE="floating"
      BAR_BG="rgba(4, 4, 6, 0.94)"
      BAR_BG_ALT="rgba(8, 8, 10, 0.96)"
      BAR_BORDER="rgba(255, 255, 255, 0.14)"
      BAR_GLOW="rgba(0, 0, 0, 0.50)"
      SURFACE="rgba(6, 6, 8, 0.95)"
      SURFACE_ALT="rgba(20, 20, 24, 0.88)"
      SURFACE_HOVER="rgba(34, 34, 40, 0.92)"
      WATER_SHEEN="rgba(12, 12, 16, 0.94)"
      WATER_RIM="rgba(255, 255, 255, 0.15)"
      WATER_DEPTH="rgba(3, 3, 5, 0.98)"
      BORDER_ACTIVE="rgba(228, 228, 231, 0.48)"
      TEXT_PRIMARY="#f4f4f5"
      TEXT_SECONDARY="#a1a1aa"
      TEXT_MUTED="#71717a"
      ACCENT="#71717a"
      ACCENT_ALT="#d4d4d8"
      ACCENT_BRIGHT="#f4f4f5"
      ACCENT_SOFT="rgba(255, 255, 255, 0.11)"
      ACCENT_GLOW="rgba(255, 255, 255, 0.18)"
      ;;
    *)
      THEME_STYLE="floating"
      BAR_BORDER="rgba(168, 130, 255, 0.36)"
      BAR_GLOW="rgba(139, 92, 246, 0.28)"
      BORDER_ACTIVE="rgba(168, 85, 247, 0.70)"
      TEXT_PRIMARY="#f3f0ff"
      TEXT_SECONDARY="#c4b5fd"
      TEXT_MUTED="#8e82b4"
      ACCENT="#8b5cf6"
      ACCENT_ALT="#a855f7"
      ACCENT_BRIGHT="#c084fc"
      ACCENT_SOFT="rgba(139, 92, 246, 0.24)"
      ACCENT_GLOW="rgba(168, 85, 247, 0.48)"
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
      BAR_BG="rgba($r, $g, $bl, 0.84)"
      SURFACE="rgba($r, $g, $bl, 0.90)"
    fi
  elif command -v wal >/dev/null 2>&1; then
    wal -i "$img" -n -s -t -q 2>/dev/null || true
    if [[ -f "${XDG_CACHE_HOME:-$HOME/.cache}/wal/colors.json" ]] && command -v jq >/dev/null 2>&1; then
      local wbg wacc walt
      wbg="$(jq -r '.special.background // empty' "${XDG_CACHE_HOME:-$HOME/.cache}/wal/colors.json")"
      wacc="$(jq -r '.colors.color4 // .colors.color5 // empty' "${XDG_CACHE_HOME:-$HOME/.cache}/wal/colors.json")"
      walt="$(jq -r '.colors.color5 // .colors.color6 // empty' "${XDG_CACHE_HOME:-$HOME/.cache}/wal/colors.json")"
      if [[ "$wacc" =~ ^#[0-9a-fA-F]{6}$ ]]; then
        ACCENT="$wacc"
        ACCENT_ALT="${walt:-$wacc}"
        ACCENT_BRIGHT="$wacc"
      fi
      if [[ "$wbg" =~ ^#[0-9a-fA-F]{6}$ ]]; then
        local r g bl
        r=$((16#${wbg:1:2}))
        g=$((16#${wbg:3:2}))
        bl=$((16#${wbg:5:2}))
        BAR_BG="rgba($r, $g, $bl, 0.84)"
        SURFACE="rgba($r, $g, $bl, 0.90)"
      fi
    fi
  elif [[ -x "$WAYBAR_DIR/scripts/extract-accent.py" ]]; then
    # Vibrant HSV-filtered palette extraction fallback (Pillow or ImageMagick)
    local hex
    hex="$("$WAYBAR_DIR/scripts/extract-accent.py" "$img" 2>/dev/null || true)"
    if [[ "$hex" =~ ^#[0-9a-fA-F]{6}$ ]]; then
      ACCENT="$hex"
      ACCENT_ALT="$hex"
      ACCENT_BRIGHT="$hex"
    fi
  fi

  # Recompute derived alpha colors + wallpaper-luminance adaptive glass opacity
  local glass_a="0.72"
  local surf_a="0.78"
  if command -v magick >/dev/null 2>&1; then
    local lum
    lum="$(magick "$img" -colorspace Gray -format "%[fx:mean]" info: 2>/dev/null || echo 0.35)"
    if awk "BEGIN{exit !($lum > 0.55)}"; then
      glass_a="0.86"
      surf_a="0.90"
    elif awk "BEGIN{exit !($lum < 0.25)}"; then
      glass_a="0.62"
      surf_a="0.70"
    fi
  fi
  if [[ "$ACCENT" =~ ^#[0-9a-fA-F]{6}$ ]]; then
    local ar ag ab
    ar=$((16#${ACCENT:1:2}))
    ag=$((16#${ACCENT:3:2}))
    ab=$((16#${ACCENT:5:2}))
    BAR_BG="rgba(10, 10, 18, $glass_a)"
    SURFACE="rgba(12, 12, 22, $surf_a)"
    BAR_BORDER="rgba($ar, $ag, $ab, 0.42)"
    BAR_GLOW="rgba($ar, $ag, $ab, 0.28)"
    WATER_RIM="rgba($ar, $ag, $ab, 0.36)"
    BORDER_SUBTLE="rgba($ar, $ag, $ab, 0.30)"
    BORDER_ACTIVE="rgba($ar, $ag, $ab, 0.72)"
    ACCENT_SOFT="rgba($ar, $ag, $ab, 0.22)"
    ACCENT_GLOW="rgba($ar, $ag, $ab, 0.48)"
  fi
}

set_fixed_palette "$THEME"

if [[ "$WALLPAPER_MODE" -eq 1 ]]; then
  if wp="$(detect_wallpaper)"; then
    echo "$wp" > "$STATE_DIR/wallpaper-path"
    apply_wallpaper_palette "$wp"
  fi
fi

# Write Waybar colors.css
cat > "$WAYBAR_DIR/colors.css" <<EOF
/* Generated by generate-colors.sh — theme: $THEME (wallpaper_mode=$WALLPAPER_MODE) */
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

# Write eww colors.scss
cat > "$EWW_DIR/colors.scss" <<EOF
// Generated by generate-colors.sh — theme: $THEME (wallpaper_mode=$WALLPAPER_MODE)
\$theme-name: "$THEME";
\$theme-style: "$THEME_STYLE";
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
\$swatch-purple: #8b5cf6;
\$swatch-blue: #4f6bff;
\$swatch-cyan: #38bdf8;
\$swatch-emerald: #10b981;
\$swatch-crimson: #f43f5e;
\$swatch-black-glass: #d4d4d8;
\$swatch-black: #18181b;
EOF

# Ensure dynamic album-art tint file exists so SCSS import never fails
if [[ ! -f "$EWW_DIR/colors-art.scss" ]]; then
  cat > "$EWW_DIR/colors-art.scss" <<EOF
// Dynamic album-art tint (updated automatically on track change)
\$art-accent: \$accent;
\$art-accent-glow: \$accent-glow;
\$art-accent-soft: \$accent-soft;
EOF
fi
