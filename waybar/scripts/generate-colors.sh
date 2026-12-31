#!/usr/bin/env bash
# generate-colors.sh — Generates Meridian colors.css (Waybar), colors.scss (Eww), SwayNC & Lock color tokens across all 12 palettes + --wallpaper.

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
      THEME="${2:-meridian}"
      shift 2
      ;;
    --palette)
      PALETTE="${2:-minimal-dark}"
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

[[ -z "$THEME" ]] && { [[ -f "$STATE_DIR/theme" ]] && THEME="$(<"$STATE_DIR/theme")" || THEME="meridian"; }
[[ -z "$PALETTE" ]] && { [[ -f "$STATE_DIR/palette" ]] && PALETTE="$(<"$STATE_DIR/palette")" || PALETTE="minimal-dark"; }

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
    [[ -n "$aw" && -f "$aw" ]] && { echo "$aw"; return 0; }
  fi
  if command -v swww >/dev/null 2>&1; then
    local sw
    sw="$(swww query 2>/dev/null | sed -nE 's/.*currently displaying: image: (.*)$/\1/p' | head -n1 || true)"
    [[ -n "$sw" && -f "$sw" ]] && { echo "$sw"; return 0; }
  fi
  if [[ -f "$STATE_DIR/wallpaper-path" ]]; then
    local cached
    cached="$(<"$STATE_DIR/wallpaper-path")"
    [[ -f "$cached" ]] && { echo "$cached"; return 0; }
  fi
  [[ -f "$default_wp" ]] && { echo "$default_wp"; return 0; }
  return 1
}

set_meridian_defaults() {
  THEME_STYLE="meridian"
  SOLID_BG="#111317"
  SOLID_ALT="#181b21"
  SOLID_HOVER="#22262f"
  BAR_BG="rgba(17, 19, 23, 0.94)"
  BAR_BG_ALT="rgba(24, 27, 33, 0.96)"
  SURFACE="rgba(17, 19, 23, 0.95)"
  SURFACE_ALT="rgba(24, 27, 33, 0.88)"
  SURFACE_HOVER="rgba(34, 38, 47, 0.92)"
  BAR_BORDER="rgba(255, 255, 255, 0.10)"
  BAR_GLOW="rgba(0, 0, 0, 0.25)"
  GLASS_HIGHLIGHT="rgba(255, 255, 255, 0.10)"
  WATER_SHEEN="rgba(255, 255, 255, 0.06)"
  WATER_RIM="rgba(255, 255, 255, 0.12)"
  WATER_DEPTH="#0b0d10"
  LIQUID_SHEEN="rgba(255, 255, 255, 0.08)"
  LIQUID_RIM="rgba(45, 212, 191, 0.30)"
  LIQUID_GLOW="rgba(45, 212, 191, 0.24)"
  NEU_LIGHT="rgba(255, 255, 255, 0.05)"
  NEU_DARK="rgba(0, 0, 0, 0.45)"
  BORDER_SUBTLE="rgba(255, 255, 255, 0.10)"
  BORDER_ACTIVE="#2dd4bf"
  TEXT_PRIMARY="#edf1f7"
  TEXT_SECONDARY="#b7c1d1"
  TEXT_MUTED="#758096"
  ACCENT="#2dd4bf"
  ACCENT_ALT="#e5a95c"
  ACCENT_BRIGHT="#5eead4"
  ACCENT_SOFT="rgba(45, 212, 191, 0.16)"
  ACCENT_GLOW="rgba(45, 212, 191, 0.26)"
  ON_ACCENT="#091012"
  GREEN="#4ade80"
  WARNING="#e5a95c"
  DANGER="#f87171"
  DANGER_SOFT="rgba(248, 113, 113, 0.18)"
  CARD_RADIUS="10px"
}

apply_palette_override() {
  local p="$1"
  case "$p" in
    minimal-dark|"")
      return 0
      ;;
    style-default)
      SOLID_BG="#11151e"; SOLID_ALT="#1a202d"; SOLID_HOVER="#242c3d"
      BAR_BG="rgba(17, 21, 30, 0.94)"; BAR_BG_ALT="rgba(26, 32, 45, 0.96)"
      SURFACE="rgba(17, 21, 30, 0.95)"; SURFACE_ALT="rgba(26, 32, 45, 0.88)"; SURFACE_HOVER="rgba(36, 44, 61, 0.92)"
      BORDER_SUBTLE="rgba(226, 232, 240, 0.11)"; BORDER_ACTIVE="#38bdf8"
      TEXT_PRIMARY="#edf2f7"; TEXT_SECONDARY="#b8c4d9"; TEXT_MUTED="#718096"
      ACCENT="#38bdf8"; ACCENT_ALT="#818cf8"; ACCENT_BRIGHT="#7dd3fc"
      ACCENT_SOFT="rgba(56, 189, 248, 0.16)"; ACCENT_GLOW="rgba(56, 189, 248, 0.26)"
      GREEN="#4ade80"; WARNING="#f59e0b"; DANGER="#f87171"; DANGER_SOFT="rgba(248, 113, 113, 0.18)"
      ;;
    catppuccin)
      SOLID_BG="#181825"; SOLID_ALT="#222334"; SOLID_HOVER="#313244"
      BAR_BG="rgba(24, 24, 37, 0.94)"; BAR_BG_ALT="rgba(30, 30, 46, 0.96)"
      SURFACE="rgba(24, 24, 37, 0.95)"; SURFACE_ALT="rgba(38, 39, 56, 0.88)"; SURFACE_HOVER="rgba(49, 50, 68, 0.92)"
      BORDER_SUBTLE="rgba(205, 214, 244, 0.11)"; BORDER_ACTIVE="#89b4fa"
      TEXT_PRIMARY="#cdd6f4"; TEXT_SECONDARY="#bac2de"; TEXT_MUTED="#7f849c"
      ACCENT="#89b4fa"; ACCENT_ALT="#94e2d5"; ACCENT_BRIGHT="#cba6f7"
      ACCENT_SOFT="rgba(137, 180, 250, 0.18)"; ACCENT_GLOW="rgba(137, 180, 250, 0.28)"
      GREEN="#a6e3a1"; WARNING="#f9e2af"; DANGER="#f38ba8"; DANGER_SOFT="rgba(243, 139, 168, 0.18)"
      ;;
    rose-pine)
      SOLID_BG="#191724"; SOLID_ALT="#221f32"; SOLID_HOVER="#2e2a42"
      BAR_BG="rgba(25, 23, 36, 0.94)"; BAR_BG_ALT="rgba(31, 29, 46, 0.96)"
      SURFACE="rgba(25, 23, 36, 0.95)"; SURFACE_ALT="rgba(38, 35, 56, 0.88)"; SURFACE_HOVER="rgba(50, 46, 72, 0.92)"
      BORDER_SUBTLE="rgba(224, 222, 244, 0.11)"; BORDER_ACTIVE="#ebbcba"
      TEXT_PRIMARY="#e0def4"; TEXT_SECONDARY="#9ccfd8"; TEXT_MUTED="#908caa"
      ACCENT="#ebbcba"; ACCENT_ALT="#9ccfd8"; ACCENT_BRIGHT="#f6c177"
      ACCENT_SOFT="rgba(235, 188, 186, 0.18)"; ACCENT_GLOW="rgba(235, 188, 186, 0.28)"
      GREEN="#9ccfd8"; WARNING="#f6c177"; DANGER="#eb6f92"; DANGER_SOFT="rgba(235, 111, 146, 0.18)"
      ;;
    tokyo-night)
      SOLID_BG="#1a1b26"; SOLID_ALT="#222434"; SOLID_HOVER="#2e334a"
      BAR_BG="rgba(26, 27, 38, 0.94)"; BAR_BG_ALT="rgba(32, 34, 48, 0.96)"
      SURFACE="rgba(26, 27, 38, 0.95)"; SURFACE_ALT="rgba(36, 40, 59, 0.88)"; SURFACE_HOVER="rgba(52, 59, 88, 0.92)"
      BORDER_SUBTLE="rgba(192, 202, 245, 0.11)"; BORDER_ACTIVE="#7aa2f7"
      TEXT_PRIMARY="#c0caf5"; TEXT_SECONDARY="#a9b1d6"; TEXT_MUTED="#565f89"
      ACCENT="#7aa2f7"; ACCENT_ALT="#7dcfff"; ACCENT_BRIGHT="#73daca"
      ACCENT_SOFT="rgba(122, 162, 247, 0.18)"; ACCENT_GLOW="rgba(122, 162, 247, 0.28)"
      GREEN="#9ece6a"; WARNING="#e0af68"; DANGER="#f7768e"; DANGER_SOFT="rgba(247, 118, 142, 0.18)"
      ;;
    nord)
      SOLID_BG="#2e3440"; SOLID_ALT="#363d4c"; SOLID_HOVER="#434c5e"
      BAR_BG="rgba(46, 52, 64, 0.95)"; BAR_BG_ALT="rgba(59, 66, 82, 0.96)"
      SURFACE="rgba(46, 52, 64, 0.96)"; SURFACE_ALT="rgba(59, 66, 82, 0.88)"; SURFACE_HOVER="rgba(67, 76, 94, 0.94)"
      BORDER_SUBTLE="rgba(236, 239, 244, 0.10)"; BORDER_ACTIVE="#88c0d0"
      TEXT_PRIMARY="#eceff4"; TEXT_SECONDARY="#d8dee9"; TEXT_MUTED="#81a1c1"
      ACCENT="#88c0d0"; ACCENT_ALT="#8fbcbb"; ACCENT_BRIGHT="#81a1c1"
      ACCENT_SOFT="rgba(136, 192, 208, 0.18)"; ACCENT_GLOW="rgba(136, 192, 208, 0.28)"
      GREEN="#a3be8c"; WARNING="#ebcb8b"; DANGER="#bf616a"; DANGER_SOFT="rgba(191, 97, 106, 0.20)"
      ;;
    gruvbox)
      SOLID_BG="#282828"; SOLID_ALT="#32302f"; SOLID_HOVER="#3c3836"
      BAR_BG="rgba(40, 40, 40, 0.95)"; BAR_BG_ALT="rgba(50, 48, 47, 0.96)"
      SURFACE="rgba(40, 40, 40, 0.96)"; SURFACE_ALT="rgba(60, 56, 54, 0.88)"; SURFACE_HOVER="rgba(80, 73, 69, 0.94)"
      BORDER_SUBTLE="rgba(235, 219, 178, 0.11)"; BORDER_ACTIVE="#fabd2f"
      TEXT_PRIMARY="#ebdbb2"; TEXT_SECONDARY="#d5c4a1"; TEXT_MUTED="#928374"
      ACCENT="#83a598"; ACCENT_ALT="#d79921"; ACCENT_BRIGHT="#fabd2f"
      ACCENT_SOFT="rgba(250, 189, 47, 0.18)"; ACCENT_GLOW="rgba(250, 189, 47, 0.26)"
      GREEN="#b8bb26"; WARNING="#fabd2f"; DANGER="#fb4934"; DANGER_SOFT="rgba(251, 73, 52, 0.20)"
      ;;
    obsidian)
      SOLID_BG="#0c0c0f"; SOLID_ALT="#141419"; SOLID_HOVER="#202028"
      BAR_BG="rgba(10, 10, 13, 0.96)"; BAR_BG_ALT="rgba(20, 20, 25, 0.96)"
      SURFACE="rgba(12, 12, 15, 0.96)"; SURFACE_ALT="rgba(22, 22, 28, 0.90)"; SURFACE_HOVER="rgba(34, 34, 42, 0.94)"
      BORDER_SUBTLE="rgba(255, 255, 255, 0.11)"; BORDER_ACTIVE="#e4e4e7"
      TEXT_PRIMARY="#fafafa"; TEXT_SECONDARY="#d4d4d8"; TEXT_MUTED="#71717a"
      ACCENT="#e4e4e7"; ACCENT_ALT="#a1a1aa"; ACCENT_BRIGHT="#ffffff"
      ACCENT_SOFT="rgba(255, 255, 255, 0.14)"; ACCENT_GLOW="rgba(255, 255, 255, 0.22)"
      GREEN="#4ade80"; WARNING="#facc15"; DANGER="#f87171"; DANGER_SOFT="rgba(248, 113, 113, 0.20)"
      ;;
    dracula)
      SOLID_BG="#282a36"; SOLID_ALT="#323544"; SOLID_HOVER="#44475a"
      BAR_BG="rgba(40, 42, 54, 0.94)"; BAR_BG_ALT="rgba(50, 53, 68, 0.96)"
      SURFACE="rgba(40, 42, 54, 0.95)"; SURFACE_ALT="rgba(56, 59, 76, 0.88)"; SURFACE_HOVER="rgba(68, 71, 90, 0.94)"
      BORDER_SUBTLE="rgba(248, 248, 242, 0.11)"; BORDER_ACTIVE="#bd93f9"
      TEXT_PRIMARY="#f8f8f2"; TEXT_SECONDARY="#d6d8e6"; TEXT_MUTED="#6272a4"
      ACCENT="#bd93f9"; ACCENT_ALT="#8be9fd"; ACCENT_BRIGHT="#ff79c6"
      ACCENT_SOFT="rgba(189, 147, 249, 0.18)"; ACCENT_GLOW="rgba(189, 147, 249, 0.28)"
      GREEN="#50fa7b"; WARNING="#f1fa8c"; DANGER="#ff5555"; DANGER_SOFT="rgba(255, 85, 85, 0.20)"
      ;;
    everforest)
      SOLID_BG="#272e33"; SOLID_ALT="#313940"; SOLID_HOVER="#3f4950"
      BAR_BG="rgba(39, 46, 51, 0.95)"; BAR_BG_ALT="rgba(49, 57, 64, 0.96)"
      SURFACE="rgba(39, 46, 51, 0.96)"; SURFACE_ALT="rgba(53, 62, 67, 0.88)"; SURFACE_HOVER="rgba(68, 79, 85, 0.94)"
      BORDER_SUBTLE="rgba(211, 198, 170, 0.11)"; BORDER_ACTIVE="#a7c080"
      TEXT_PRIMARY="#d3c6aa"; TEXT_SECONDARY="#b9c0ab"; TEXT_MUTED="#859289"
      ACCENT="#a7c080"; ACCENT_ALT="#83c092"; ACCENT_BRIGHT="#dbbc7f"
      ACCENT_SOFT="rgba(167, 192, 128, 0.18)"; ACCENT_GLOW="rgba(167, 192, 128, 0.26)"
      GREEN="#a7c080"; WARNING="#dbbc7f"; DANGER="#e67e80"; DANGER_SOFT="rgba(230, 126, 128, 0.20)"
      ;;
    kanagawa)
      SOLID_BG="#1f1f28"; SOLID_ALT="#282834"; SOLID_HOVER="#363646"
      BAR_BG="rgba(31, 31, 40, 0.95)"; BAR_BG_ALT="rgba(40, 40, 52, 0.96)"
      SURFACE="rgba(31, 31, 40, 0.96)"; SURFACE_ALT="rgba(48, 48, 62, 0.88)"; SURFACE_HOVER="rgba(64, 64, 82, 0.94)"
      BORDER_SUBTLE="rgba(220, 215, 186, 0.11)"; BORDER_ACTIVE="#7e9cd8"
      TEXT_PRIMARY="#dcd7ba"; TEXT_SECONDARY="#c8c093"; TEXT_MUTED="#727169"
      ACCENT="#7e9cd8"; ACCENT_ALT="#7aa89f"; ACCENT_BRIGHT="#dca561"
      ACCENT_SOFT="rgba(126, 156, 216, 0.18)"; ACCENT_GLOW="rgba(126, 156, 216, 0.26)"
      GREEN="#98bb6c"; WARNING="#dca561"; DANGER="#e46876"; DANGER_SOFT="rgba(228, 104, 118, 0.20)"
      ;;
    synthwave)
      SOLID_BG="#160f24"; SOLID_ALT="#221738"; SOLID_HOVER="#322250"
      BAR_BG="rgba(22, 15, 36, 0.94)"; BAR_BG_ALT="rgba(34, 23, 56, 0.96)"
      SURFACE="rgba(22, 15, 36, 0.95)"; SURFACE_ALT="rgba(42, 28, 68, 0.88)"; SURFACE_HOVER="rgba(58, 38, 92, 0.92)"
      BORDER_SUBTLE="rgba(255, 255, 255, 0.12)"; BORDER_ACTIVE="#36f9f6"
      TEXT_PRIMARY="#fdfdfd"; TEXT_SECONDARY="#e2d9f3"; TEXT_MUTED="#8c7ba8"
      ACCENT="#36f9f6"; ACCENT_ALT="#ff7edb"; ACCENT_BRIGHT="#fede5d"
      ACCENT_SOFT="rgba(54, 249, 246, 0.18)"; ACCENT_GLOW="rgba(255, 126, 219, 0.30)"
      GREEN="#72f1b8"; WARNING="#fede5d"; DANGER="#fe4450"; DANGER_SOFT="rgba(254, 68, 80, 0.22)"
      ;;
  esac
  BAR_BORDER="$BORDER_SUBTLE"
}

apply_wallpaper_palette() {
  local img="$1"
  local extracted=""
  if command -v matugen >/dev/null 2>&1; then
    extracted="$(matugen image "$img" --json hex -m dark 2>/dev/null || true)"
  fi
  if [[ -n "$extracted" ]] && command -v jq >/dev/null 2>&1; then
    local p s
    p="$(echo "$extracted" | jq -r '.colors.dark.primary // .colors.primary.dark // empty' 2>/dev/null || true)"
    s="$(echo "$extracted" | jq -r '.colors.dark.secondary // .colors.secondary.dark // empty' 2>/dev/null || true)"
    if [[ "$p" =~ ^#[0-9a-fA-F]{6}$ ]]; then
      ACCENT="$p"; ACCENT_ALT="${s:-$p}"; ACCENT_BRIGHT="$p"
    fi
  elif [[ -x "$WAYBAR_DIR/scripts/extract-accent.py" ]]; then
    local hex
    hex="$("$WAYBAR_DIR/scripts/extract-accent.py" "$img" 2>/dev/null || true)"
    if [[ "$hex" =~ ^#[0-9a-fA-F]{6}$ ]]; then
      ACCENT="$hex"; ACCENT_ALT="$hex"; ACCENT_BRIGHT="$hex"
    fi
  fi
  if [[ "$ACCENT" =~ ^#[0-9a-fA-F]{6}$ ]]; then
    local ar=$((16#${ACCENT:1:2})) ag=$((16#${ACCENT:3:2})) ab=$((16#${ACCENT:5:2}))
    BORDER_ACTIVE="$ACCENT"
    ACCENT_SOFT="rgba($ar, $ag, $ab, 0.18)"
    ACCENT_GLOW="rgba($ar, $ag, $ab, 0.28)"
    LIQUID_RIM="rgba($ar, $ag, $ab, 0.36)"
    LIQUID_GLOW="rgba($ar, $ag, $ab, 0.26)"
  fi
}

set_meridian_defaults
apply_palette_override "$PALETTE"

if [[ "$WALLPAPER_MODE" -eq 1 ]]; then
  if wp="$(detect_wallpaper)"; then
    echo "$wp" > "$STATE_DIR/wallpaper-path"
    apply_wallpaper_palette "$wp"
  fi
fi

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
  [[ "$_ov_rad" =~ ^[0-9]+px$ ]] && CARD_RADIUS="$_ov_rad"
  if [[ "$_ov_acc" =~ ^#[0-9a-fA-F]{6}$ ]]; then
    ACCENT="$_ov_acc"; ACCENT_BRIGHT="$_ov_acc"; ACCENT_ALT="$_ov_acc"
    _oar=$((16#${_ov_acc:1:2})); _oag=$((16#${_ov_acc:3:2})); _oab=$((16#${_ov_acc:5:2}))
    ACCENT_SOFT="rgba($_oar, $_oag, $_oab, 0.18)"
    ACCENT_GLOW="rgba($_oar, $_oag, $_oab, 0.28)"
    BORDER_ACTIVE="$_ov_acc"
  fi
fi

if [[ "$ACCENT" =~ ^#[0-9a-fA-F]{6}$ ]]; then
  _ar=$((16#${ACCENT:1:2})); _ag=$((16#${ACCENT:3:2})); _ab=$((16#${ACCENT:5:2}))
  _alum=$(( (2126 * _ar + 7152 * _ag + 722 * _ab) / 2550 ))
  if (( _alum > 480 )); then
    ON_ACCENT="#0c1014"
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
@define-color solid_bg $SOLID_BG;
@define-color solid_alt $SOLID_ALT;
@define-color solid_hover $SOLID_HOVER;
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
\$swatch-glass: #2dd4bf;
\$swatch-liquid: #ebbcba;
\$swatch-islands: #e5a95c;
\$swatch-neu: #88c0d0;
\$swatch-cyber: #36f9f6;
\$swatch-minimal: #2dd4bf;
\$swatch-dock: #a7c080;
\$swatch-minimal-solid: #e4e4e7;
\$swatch-split-pills: #7aa2f7;
\$pal-default: #2dd4bf;
\$pal-catppuccin: #89b4fa;
\$pal-rose: #ebbcba;
\$pal-tokyo: #7aa2f7;
\$pal-nord: #88c0d0;
\$pal-gruvbox: #fabd2f;
\$pal-obsidian: #e4e4e7;
\$pal-minimal-dark: #2dd4bf;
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
  POPUP_STYLE="minimal"
  [[ -f "$STATE_DIR/popup-style" ]] && POPUP_STYLE="$(<"$STATE_DIR/popup-style")"
  _sr=17; _sg=19; _sb=23
  if [[ "$SOLID_BG" =~ ^#[0-9a-fA-F]{6}$ ]]; then
    _sr=$((16#${SOLID_BG:1:2})); _sg=$((16#${SOLID_BG:3:2})); _sb=$((16#${SOLID_BG:5:2}))
  fi
  cat > "$LOCK_DIR/colors-waybar" <<EOF
# Synced from Milkyway Meridian — style: $THEME, palette: $PALETTE
waybar_accent = $ACCENT
waybar_accent2 = $ACCENT_BRIGHT
waybar_accent_bright = $ACCENT_BRIGHT
waybar_border = $BORDER_SUBTLE
waybar_border_typing = $BORDER_ACTIVE
waybar_glow = rgba(0,0,0,0)
waybar_ring_glow = $ACCENT_GLOW
waybar_bg_tint = $ACCENT_SOFT
waybar_vignette = rgba($_sr,$_sg,$_sb,0.58)
waybar_text = $TEXT_PRIMARY
waybar_text_dim = $TEXT_SECONDARY
waybar_text_muted = $TEXT_MUTED
waybar_surface = rgba($_sr,$_sg,$_sb,0.92)
waybar_surface_hover = $SOLID_HOVER
waybar_surface_light = $SOLID_ALT
waybar_panel_bg = $SOLID_BG
waybar_input_bg = $SOLID_ALT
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

SWAYNC_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/swaync"
if [[ -d "$SWAYNC_DIR" ]]; then
  _sr=17; _sg=19; _sb=23
  if [[ "$SOLID_BG" =~ ^#[0-9a-fA-F]{6}$ ]]; then
    _sr=$((16#${SOLID_BG:1:2})); _sg=$((16#${SOLID_BG:3:2})); _sb=$((16#${SOLID_BG:5:2}))
  fi
  _ar=45; _ag=212; _ab=191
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
@define-color noti-close-bg rgba(255, 255, 255, 0.08);
@define-color noti-close-bg-hover rgba($_ar, $_ag, $_ab, 0.28);
@define-color text-color $TEXT_PRIMARY;
@define-color text-color-disabled $TEXT_MUTED;
@define-color bg-selected $ACCENT;
@define-color mw-accent $ACCENT;
@define-color mw-accent-bright $ACCENT_BRIGHT;
@define-color mw-on-accent $ON_ACCENT;
@define-color mw-danger $DANGER;
@define-color mw-border-active $BORDER_ACTIVE;

:root {
  --cc-bg: rgba($_sr, $_sg, $_sb, 0.94);
  --noti-border-color: $BORDER_SUBTLE;
  --noti-bg: $_sr, $_sg, $_sb;
  --noti-bg-alpha: 0.90;
  --noti-bg-darker: $SOLID_BG;
  --noti-bg-hover: $SOLID_HOVER;
  --noti-bg-focus: $SURFACE_HOVER;
  --noti-close-bg: rgba(255, 255, 255, 0.08);
  --noti-close-bg-hover: rgba($_ar, $_ag, $_ab, 0.28);
  --text-color: $TEXT_PRIMARY;
  --text-color-disabled: $TEXT_MUTED;
  --bg-selected: $ACCENT;
  --mw-accent: $ACCENT;
  --mw-accent-bright: $ACCENT_BRIGHT;
  --mw-accent-soft: rgba($_ar, $_ag, $_ab, 0.16);
  --mw-text-secondary: $TEXT_SECONDARY;
  --mw-danger: $DANGER;
  --mw-danger-soft: $DANGER_SOFT;
  --mw-glass-sheen: $GLASS_HIGHLIGHT;
  --border-radius: $CARD_RADIUS;
}
EOF
fi

if [[ -f "$STYLE_ENGINE" ]] && command -v python3 >/dev/null 2>&1; then
  python3 "$STYLE_ENGINE" --emit "${POPUP_STYLE:-minimal}" >/dev/null 2>&1 || true
  if command -v swaync-client >/dev/null 2>&1 && pgrep -x swaync >/dev/null 2>&1; then
    swaync-client -rs >/dev/null 2>&1 || true
  fi
fi
