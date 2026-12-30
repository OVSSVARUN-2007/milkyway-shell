#!/usr/bin/env bash
# media-art.sh — Caches MPRIS album art, builds Theme B circular thumbnail, and extracts dominant art accent color.

set -euo pipefail

ART_URL="${1:-}"
TRACK_KEY="${2:-default}"

EWW_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/eww"
WAYBAR_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/waybar"
CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/waybar-shell"
ART_CACHE="$CACHE_DIR/art"
mkdir -p "$ART_CACHE"

PLACEHOLDER="$ART_CACHE/placeholder.png"
FLAT_ART="/tmp/waybar-shell-flat-art.png"
HASH="$(printf '%s' "$TRACK_KEY|$ART_URL" | sha256sum | cut -c1-20)"
ISLAND_ART="/tmp/waybar-shell-island-art-${HASH}.png"
ISLAND_THUMB="/tmp/waybar-shell-island-thumb.png"
MAGICK_BIN="$(command -v magick 2>/dev/null || command -v convert 2>/dev/null || true)"

ensure_placeholder() {
  if [[ -f "$PLACEHOLDER" ]]; then
    return 0
  fi
  if [[ -n "$MAGICK_BIN" ]]; then
    "$MAGICK_BIN" -size 256x256 xc:'#14171c' \
      -fill '#1d222b' -stroke '#2dd4bf' -strokewidth 3 -draw 'roundrectangle 28,28 228,228 24,24' \
      -fill '#2dd4bf' -stroke none -pointsize 88 -gravity center -annotate +0+0 '♪' \
      "$PLACEHOLDER" 2>/dev/null || true
  fi
}

CACHED="$ART_CACHE/$HASH.png"

ensure_placeholder

find /tmp -maxdepth 1 -name 'waybar-shell-island-art-*.png' ! -name "$(basename "$ISLAND_ART")" -delete 2>/dev/null || true

if [[ ! -f "$CACHED" ]]; then
  if [[ "$ART_URL" == file://* ]]; then
    SRC="${ART_URL#file://}"
    # Decode basic %20 etc. via python
    SRC="$(python3 -c 'import urllib.parse,sys; print(urllib.parse.unquote(sys.argv[1]))' "$SRC" 2>/dev/null || echo "$SRC")"
    if [[ -f "$SRC" ]]; then
      if [[ -n "$MAGICK_BIN" ]]; then
        "$MAGICK_BIN" "$SRC" -resize 256x256^ -gravity center -extent 256x256 "$CACHED" 2>/dev/null || cp "$SRC" "$CACHED"
      else
        cp "$SRC" "$CACHED"
      fi
    fi
  elif [[ "$ART_URL" == http://* || "$ART_URL" == https://* ]]; then
    TMP_DL="$ART_CACHE/$HASH.tmp"
    if curl -fsSL --max-time 6 "$ART_URL" -o "$TMP_DL" 2>/dev/null; then
      if [[ -n "$MAGICK_BIN" ]]; then
        "$MAGICK_BIN" "$TMP_DL" -resize 256x256^ -gravity center -extent 256x256 "$CACHED" 2>/dev/null || mv "$TMP_DL" "$CACHED"
      else
        mv "$TMP_DL" "$CACHED"
      fi
      rm -f "$TMP_DL"
    fi
  fi
fi

ACTIVE_ART="$PLACEHOLDER"
if [[ -f "$CACHED" ]]; then
  ACTIVE_ART="$CACHED"
fi

cp -f "$ACTIVE_ART" "$ISLAND_ART" 2>/dev/null || true

# Build circular 48x48 PNG for Theme B Waybar image module & 48x48 rounded-square for Theme A pill
if [[ -n "$MAGICK_BIN" && -f "$ACTIVE_ART" ]]; then
  "$MAGICK_BIN" "$ACTIVE_ART" -resize 48x48^ -gravity center -extent 48x48 \
    \( -size 48x48 xc:none -fill white -draw "circle 24,24 24,0" \) \
    -compose CopyOpacity -composite "$FLAT_ART" 2>/dev/null || cp -f "$ACTIVE_ART" "$FLAT_ART"
  "$MAGICK_BIN" "$ACTIVE_ART" -resize 48x48^ -gravity center -extent 48x48 \
    \( -size 48x48 xc:none -fill white -draw "roundrectangle 0,0 47,47 10,10" \) \
    -compose CopyOpacity -composite "$ISLAND_THUMB" 2>/dev/null || cp -f "$ACTIVE_ART" "$ISLAND_THUMB"
else
  cp -f "$ACTIVE_ART" "$FLAT_ART" 2>/dev/null || true
  cp -f "$ACTIVE_ART" "$ISLAND_THUMB" 2>/dev/null || true
fi

# Extract top two dominant vibrant colors and write colors-art.scss + art-colors.json
HEX=""
HEX2=""
if [[ -f "$CACHED" && -x "$WAYBAR_DIR/scripts/extract-accent.py" ]]; then
  read -r HEX HEX2 < <("$WAYBAR_DIR/scripts/extract-accent.py" --pair "$CACHED" 2>/dev/null || echo "")
fi

if [[ "$HEX" =~ ^#[0-9a-fA-F]{6}$ ]]; then
  r=$((16#${HEX:1:2}))
  g=$((16#${HEX:3:2}))
  b=$((16#${HEX:5:2}))
  GLOW="rgba($r, $g, $b, 0.50)"
  SOFT="rgba($r, $g, $b, 0.24)"
else
  HEX=""
fi
[[ "$HEX2" =~ ^#[0-9a-fA-F]{6}$ ]] || HEX2="#a855f7"

printf '{"primary":"%s","secondary":"%s"}\n' "${HEX:-#38bdf8}" "$HEX2" > "$CACHE_DIR/art-colors.json"

PREV_HEX=""
[[ -f "$CACHE_DIR/art-hex" ]] && PREV_HEX="$(<"$CACHE_DIR/art-hex")"

if [[ "${HEX}|${HEX2}" != "$PREV_HEX" ]]; then
  echo "${HEX}|${HEX2}" > "$CACHE_DIR/art-hex"
  if [[ -n "$HEX" ]]; then
    cat > "$EWW_DIR/colors-art.scss" <<EOF
// Dynamic album-art tint
\$art-accent: $HEX;
\$art-accent-secondary: $HEX2;
\$art-accent-glow: $GLOW;
\$art-accent-soft: $SOFT;
EOF
  else
    cat > "$EWW_DIR/colors-art.scss" <<EOF
// Dynamic album-art tint (fallback to theme accent)
\$art-accent: \$accent;
\$art-accent-secondary: \$accent-alt;
\$art-accent-glow: \$accent-glow;
\$art-accent-soft: \$accent-soft;
EOF
  fi

  if command -v eww >/dev/null 2>&1 && pgrep -x 'eww(-wayland|-x11)?' >/dev/null 2>&1; then
    eww update media_art="$ISLAND_ART" art_accent="${HEX:-}" media_accent_primary="${HEX:-#38bdf8}" media_accent_secondary="$HEX2" >/dev/null 2>&1 || true
    eww reload >/dev/null 2>&1 || true
  fi
else
  if command -v eww >/dev/null 2>&1 && pgrep -x 'eww(-wayland|-x11)?' >/dev/null 2>&1; then
    eww update media_art="$ISLAND_ART" media_accent_primary="${HEX:-#38bdf8}" media_accent_secondary="$HEX2" >/dev/null 2>&1 || true
  fi
fi

# Refresh Theme B Waybar image module
pkill -RTMIN+8 -x waybar >/dev/null 2>&1 || true
echo "$ISLAND_ART"
