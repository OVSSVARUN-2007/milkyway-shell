#!/usr/bin/env python3
"""style-engine.py — Centralized 28-style design-token compiler for Waybar, Eww, SwayNC, Rofi, Wlogout & Quickshell QML."""

import json
import os
import re
import sys
from pathlib import Path

REPO_DIR = Path(__file__).resolve().parents[1]
REGISTRY_FILE = REPO_DIR / "styles" / "registry.json"
CFG_DIR = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config"))
STATE_DIR = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")) / "waybar-shell"
SHELL_CFG = CFG_DIR / "waybar-shell" / "config.json"

HEX_RE = re.compile(r"^#[0-9a-fA-F]{6}$")


def hex_to_rgb(hx: str, default: tuple[int, int, int] = (20, 22, 36)) -> tuple[int, int, int]:
    if isinstance(hx, str) and HEX_RE.match(hx.strip()):
        h = hx.strip()
        return int(h[1:3], 16), int(h[3:5], 16), int(h[5:7], 16)
    return default


def rgba(rgb: tuple[int, int, int], alpha: float) -> str:
    a = max(0.0, min(1.0, float(alpha)))
    return f"rgba({rgb[0]}, {rgb[1]}, {rgb[2]}, {a:.2f})"


def atomic_write(path: Path, text: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_name(f".{path.name}.tmp.{os.getpid()}")
    tmp.write_text(text, encoding="utf-8")
    os.chmod(tmp, 0o644)
    os.replace(tmp, path)


def load_registry() -> dict:
    return json.loads(REGISTRY_FILE.read_text(encoding="utf-8"))


def get_style_map(reg: dict) -> dict[str, dict]:
    return {s["id"]: s for s in reg.get("styles", [])}


def parse_waybar_colors(path: Path) -> dict[str, str]:
    out: dict[str, str] = {}
    if not path.exists():
        return out
    for line in path.read_text(encoding="utf-8", errors="ignore").splitlines():
        m = re.match(r"^\s*@define-color\s+([a-zA-Z0-9_]+)\s+([^;]+);", line)
        if m:
            out[m.group(1)] = m.group(2).strip()
    return out


def load_user_appearance() -> dict:
    try:
        return json.loads(SHELL_CFG.read_text(encoding="utf-8")).get("appearance", {}) or {}
    except Exception:
        return {}


def resolve_style(requested: str | None, reg: dict) -> tuple[dict, bool]:
    smap = get_style_map(reg)
    req = (requested or "").strip().lower()
    if req in smap:
        return smap[req], True
    default_id = reg.get("default_style", "minimal")
    return smap[default_id], False


def build_tokens(style_id: str | None = None, palette_override_file: Path | None = None) -> dict:
    reg = load_registry()
    if not style_id and (STATE_DIR / "popup-style").exists():
        style_id = (STATE_DIR / "popup-style").read_text(encoding="utf-8").strip()
    app = load_user_appearance()
    if not style_id:
        style_id = app.get("ui_style") or "minimal"

    st, valid = resolve_style(style_id, reg)
    colors_path = palette_override_file or (CFG_DIR / "waybar" / "colors.css")
    if not colors_path.exists():
        colors_path = REPO_DIR / "waybar" / "colors.css"
    base = parse_waybar_colors(colors_path)

    # Start with palette base tokens
    accent = base.get("accent", "#89b4fa")
    accent_bright = base.get("accent_bright", "#f5c2e7")
    accent_alt = base.get("accent_alt", "#cba6f7")
    on_accent = base.get("on_accent", "#101114")
    text_primary = base.get("text_primary", "#cdd6f4")
    text_secondary = base.get("text_secondary", "#bac2de")
    text_muted = base.get("text_muted", "#7f849c")
    danger = base.get("danger", "#f38ba8")
    warning = base.get("warning", "#f9e2af")
    green = base.get("green", "#a6e3a1")
    solid_bg = base.get("solid_bg") or "#141624"
    solid_alt = base.get("solid_alt") or "#1e2030"
    solid_hover = base.get("solid_hover") or "#2b2e44"
    neu_light = base.get("neu_light", "rgba(255, 255, 255, 0.08)")
    neu_dark = base.get("neu_dark", "rgba(0, 0, 0, 0.48)")

    # Apply signature style color overrides when defined by style (e.g. oled, art-deco, crt-terminal, bauhaus)
    ov = st.get("palette_override") or {}
    if ov:
        solid_bg = ov.get("solid_bg", solid_bg)
        solid_alt = ov.get("solid_alt", solid_alt)
        solid_hover = ov.get("solid_hover", solid_hover)
        accent = ov.get("accent", accent)
        accent_bright = ov.get("accent_bright", accent_bright)
        accent_alt = ov.get("accent_alt", accent_alt)
        on_accent = ov.get("on_accent", on_accent)
        text_primary = ov.get("text_primary", text_primary)
        text_secondary = ov.get("text_secondary", text_secondary)

    # Apply user custom overrides from Settings / Theme Studio
    if HEX_RE.match(str(app.get("accent_override", "") or "")):
        accent = app["accent_override"]
        accent_bright = accent

    raw_alpha = app.get("surface_alpha", "")
    color_scheme = str(app.get("color_scheme", "dark") or "dark").lower()
    if color_scheme == "auto":
        day_flag = STATE_DIR / "daynight-phase"
        if day_flag.exists() and day_flag.read_text(encoding="utf-8").strip().lower() == "day":
            color_scheme = "light"
        else:
            color_scheme = "dark"
    elif color_scheme not in ("light", "dark"):
        color_scheme = "dark"

    glass_variant = str(app.get("glass_variant", "minimal") or "minimal").lower()
    if glass_variant not in ("minimal", "clear", "tinted"):
        glass_variant = "minimal"

    if color_scheme == "light":
        solid_bg = "#f4f6fb"
        solid_alt = "#e7ebf4"
        solid_hover = "#dce2ef"
        text_primary = "#161925"
        text_secondary = "#3a4158"
        text_muted = "#636b84"
        on_accent = "#ffffff"

    try:
        if str(raw_alpha).strip() != "":
            opacity = float(raw_alpha)
        elif glass_variant == "clear":
            opacity = 0.72
        elif glass_variant == "tinted":
            opacity = 0.84
        else:
            opacity = float(st.get("surface_opacity", 1.0))
    except Exception:
        opacity = float(st.get("surface_opacity", 1.0))
    opacity = max(0.35, min(1.0, opacity))

    reduced_motion = bool(app.get("reduced_motion", False))

    raw_rad = str(app.get("card_radius", "") or "").replace("px", "").strip()
    try:
        radius_px = int(raw_rad) if raw_rad.isdigit() else int(st.get("radius_px", 14))
    except Exception:
        radius_px = int(st.get("radius_px", 14))

    try:
        bw_user = int(app.get("border_width", st.get("border_width_px", 1)))
        border_w = bw_user if app.get("border_width") not in (None, 1) else int(st.get("border_width_px", 1))
    except Exception:
        border_w = int(st.get("border_width_px", 1))

    try:
        anim_scale = 0.0 if reduced_motion else float(app.get("animation_scale", 1.0))
    except Exception:
        anim_scale = 0.0 if reduced_motion else 1.0
    anim_ms = max(0, int(round(int(st.get("anim_ms", 160)) * anim_scale)))

    try:
        icon_scale = max(0.75, min(1.5, float(app.get("icon_scale", 1.0))))
    except Exception:
        icon_scale = 1.0

    try:
        shadow_scale = float(app.get("shadow_intensity", 1.0))
    except Exception:
        shadow_scale = 1.0

    try:
        font_scale = max(0.75, min(1.5, float(app.get("font_scale", 1.0))))
    except Exception:
        font_scale = 1.0

    try:
        bar_height = max(24, min(56, int(app.get("bar_height", 32))))
    except Exception:
        bar_height = 32
    bar_position = app.get("bar_position", "top")
    if bar_position not in ("top", "bottom"):
        bar_position = "top"

    bg_rgb = hex_to_rgb(solid_bg, (18, 20, 32))
    alt_rgb = hex_to_rgb(solid_alt, (28, 30, 46))
    hov_rgb = hex_to_rgb(solid_hover, (45, 48, 70))
    acc_rgb = hex_to_rgb(accent, (137, 180, 250))
    acc2_rgb = hex_to_rgb(accent_bright, (245, 194, 231))
    dng_rgb = hex_to_rgb(danger, (243, 139, 168))

    surf_bg = solid_bg if opacity >= 0.99 else rgba(bg_rgb, opacity)
    surf_alt = solid_alt if opacity >= 0.99 else rgba(alt_rgb, min(1.0, opacity + 0.06))
    surf_hov = solid_hover if opacity >= 0.99 else rgba(hov_rgb, min(1.0, opacity + 0.14))

    gmode = st.get("gradient_mode", "glass")
    custom_grad = str(app.get("custom_gradient") or "").strip()
    if custom_grad:
        card_bg_css = custom_grad
    elif gmode == "liquid":
        card_bg_css = f"linear-gradient(150deg, rgba(255,255,255,0.22) 0%, {rgba(bg_rgb, opacity)} 36%, {rgba(alt_rgb, min(1.0, opacity + 0.14))} 100%)"
    elif gmode == "chrome":
        card_bg_css = f"linear-gradient(160deg, rgba(255,255,255,0.26) 0%, {rgba(alt_rgb, 0.94)} 48%, {rgba(bg_rgb, 0.98)} 100%)"
    elif gmode == "vaporwave":
        card_bg_css = f"linear-gradient(135deg, rgba(255,113,206,0.20) 0%, {rgba(bg_rgb, 0.90)} 45%, rgba(1,205,254,0.18) 100%)"
    elif gmode == "synthwave":
        card_bg_css = f"linear-gradient(165deg, rgba(249,42,173,0.22) 0%, {rgba(bg_rgb, 0.92)} 50%, rgba(54,249,246,0.14) 100%)"
    elif gmode == "holographic":
        card_bg_css = f"linear-gradient(135deg, rgba(103,232,249,0.22) 0%, {rgba(bg_rgb, 0.84)} 40%, rgba(240,171,252,0.22) 75%, rgba(129,140,248,0.20) 100%)"
    elif gmode == "scanline":
        card_bg_css = f"repeating-linear-gradient(180deg, rgba(57,255,132,0.06) 0px, rgba(57,255,132,0.06) 1px, {rgba(bg_rgb, 0.95)} 2px, {rgba(bg_rgb, 0.95)} 4px)"
    elif gmode == "pattern_grid":
        card_bg_css = f"repeating-linear-gradient(135deg, {rgba(acc_rgb, 0.06)} 0px, {rgba(acc_rgb, 0.06)} 1px, transparent 1px, transparent 12px), {rgba(bg_rgb, opacity)}"
    elif gmode == "brushed":
        card_bg_css = f"linear-gradient(180deg, rgba(255,255,255,0.09) 0%, {rgba(bg_rgb, 0.98)} 48%, rgba(0,0,0,0.32) 100%)"
    elif gmode == "flat" or gmode == "tonal":
        card_bg_css = surf_bg
    else:
        card_bg_css = f"linear-gradient(145deg, rgba(255,255,255,0.12) 0%, {surf_bg} 35%, {surf_alt} 100%)"

    smode = st.get("shadow_mode", "soft")
    glow_a = max(0.0, min(0.85, float(st.get("glow_intensity", 0.3)) * shadow_scale))
    if shadow_scale <= 0.05 or smode == "none":
        outer_shadow = "none"
        inner_shadow = "none"
    elif smode == "neumorphic":
        outer_shadow = f"5px 5px 12px {neu_dark}, -4px -4px 10px {neu_light}"
        inner_shadow = f"inset 2px 2px 6px {neu_dark}, inset -2px -2px 5px {neu_light}"
    elif smode == "clay":
        outer_shadow = f"0 14px 28px rgba(0,0,0,{0.42 * min(1.3, shadow_scale):.2f})"
        inner_shadow = "inset 0 2px 6px rgba(255,255,255,0.22), inset 0 -4px 8px rgba(0,0,0,0.35)"
    elif smode in ("brutal", "pixel", "hard"):
        outer_shadow = f"4px 4px 0 {accent}"
        inner_shadow = "none"
    elif smode == "neon" or smode == "crt":
        outer_shadow = f"0 10px 26px rgba(0,0,0,0.55), 0 0 20px {rgba(acc_rgb, glow_a)}"
        inner_shadow = f"inset 0 1px 0 {rgba(acc2_rgb, 0.32)}"
    elif smode in ("bevel", "retro_bevel"):
        outer_shadow = "3px 3px 0 rgba(0,0,0,0.65)"
        inner_shadow = "inset 2px 2px 0 rgba(255,255,255,0.28), inset -2px -2px 0 rgba(0,0,0,0.55)"
    else:
        outer_shadow = f"0 12px 28px rgba(0,0,0,{0.44 * min(1.4, shadow_scale):.2f}), 0 0 18px {rgba(acc_rgb, glow_a * 0.6)}"
        inner_shadow = "inset 0 1px 0 rgba(255,255,255,0.12)"

    border_col = accent if st["id"] in ("tui", "cyberpunk", "brutalist", "crt-terminal", "art-deco") else rgba(acc_rgb, 0.36 if st["id"] != "minimal" else 0.24)
    border_active = accent_bright if st["id"] in ("cyberpunk", "vaporwave", "synthwave", "holographic") else accent

    return {
        "valid_request": valid,
        "id": st["id"],
        "name": st["name"],
        "tagline": st["tagline"],
        "category": st["category"],
        "radius_px": radius_px,
        "radius_pill_px": int(st.get("radius_pill_px", 999)),
        "border_width_px": border_w,
        "border_style": st.get("border_style", "solid"),
        "surface_opacity": round(opacity, 2),
        "blur_mode": "on" if glass_variant in ("clear", "tinted") else st.get("blur_mode", "on"),
        "color_scheme": color_scheme,
        "glass_variant": glass_variant,
        "reduced_motion": reduced_motion,
        "icon_scale": icon_scale,
        "type_xs": round(10.5 * font_scale, 1),
        "type_sm": round(12.0 * font_scale, 1),
        "type_md": round(13.5 * font_scale, 1),
        "type_lg": round(16.0 * font_scale, 1),
        "type_title": round(20.0 * font_scale, 1),
        "space_xs": 4,
        "space_sm": 8,
        "space_md": 12,
        "space_lg": 16,
        "space_xl": 24,
        "anim_hover_ms": 0 if reduced_motion else min(150, max(90, int(round(120 * anim_scale)))),
        "anim_open_ms": 0 if reduced_motion else min(220, max(120, int(round(180 * anim_scale)))),
        "anim_close_ms": 0 if reduced_motion else min(180, max(100, int(round(140 * anim_scale)))),
        "glow_intensity": round(glow_a, 2),
        "shadow_mode": smode,
        "gradient_mode": gmode,
        "outer_shadow": outer_shadow,
        "inner_shadow": inner_shadow,
        "card_bg_css": card_bg_css,
        "surface_bg": surf_bg,
        "surface_alt": surf_alt,
        "surface_hover": surf_hov,
        "solid_bg": solid_bg,
        "solid_alt": solid_alt,
        "solid_hover": solid_hover,
        "border_color": border_col,
        "border_active": border_active,
        "accent": accent,
        "accent_bright": accent_bright,
        "accent_alt": accent_alt,
        "accent_soft": rgba(acc_rgb, 0.22),
        "accent_glow": rgba(acc_rgb, max(0.18, glow_a)),
        "on_accent": on_accent,
        "text_primary": text_primary,
        "text_secondary": text_secondary,
        "text_muted": text_muted,
        "danger": danger,
        "danger_soft": rgba(dng_rgb, 0.20),
        "warning": warning,
        "green": green,
        "font_family": st.get("font_family", "\"Inter\", sans-serif"),
        "mono_font": st.get("mono_font", "\"JetBrainsMono Nerd Font\", monospace"),
        "font_weight": int(st.get("font_weight", 600)),
        "font_scale": font_scale,
        "spacing_px": int(st.get("spacing_px", 8)),
        "button_shape": st.get("button_shape", "pill"),
        "anim_ms": anim_ms,
        "bar_height": bar_height,
        "bar_position": bar_position,
    }


def emit_all_targets(tok: dict) -> None:
    box_shadow_combined = tok["outer_shadow"] if tok["inner_shadow"] == "none" else (
        tok["inner_shadow"] if tok["outer_shadow"] == "none" else f"{tok['inner_shadow']}, {tok['outer_shadow']}"
    )
    font_px = round(12.5 * tok["font_scale"], 1)
    title_px = round(14.0 * tok["font_scale"], 1)

    rad = int(tok["radius_px"])
    sub_rad = 0 if rad == 0 else max(2, rad - 3)
    bshape = tok.get("button_shape", "pill")
    if rad == 0 or bshape in ("square", "pixel"):
        btn_rad = 0 if rad == 0 else min(4, rad)
    elif bshape == "rounded":
        btn_rad = min(12, max(4, rad - 2))
    else:
        btn_rad = int(tok.get("radius_pill_px", 999))

    smode = tok.get("shadow_mode", "soft")
    if smode in ("bevel", "retro_bevel"):
        ctrl_shadow = "inset 2px 2px 0 rgba(255,255,255,0.28), inset -2px -2px 0 rgba(0,0,0,0.55)"
        active_shadow = "inset -2px -2px 0 rgba(255,255,255,0.24), inset 2px 2px 0 rgba(0,0,0,0.65)"
    elif smode in ("hard", "brutal", "pixel"):
        ctrl_shadow = f"2px 2px 0 {tok['accent']}"
        active_shadow = f"3px 3px 0 {tok['accent_bright']}"
    elif smode == "neumorphic":
        ctrl_shadow = "3px 3px 7px rgba(0,0,0,0.46), -2px -2px 6px rgba(255,255,255,0.06)"
        active_shadow = "inset 2px 2px 5px rgba(0,0,0,0.52), inset -2px -2px 4px rgba(255,255,255,0.05)"
    elif smode == "clay":
        ctrl_shadow = "0 6px 14px rgba(0,0,0,0.34), inset 0 2px 4px rgba(255,255,255,0.24)"
        active_shadow = "0 2px 6px rgba(0,0,0,0.35), inset 0 2px 5px rgba(0,0,0,0.28)"
    elif smode in ("neon", "crt"):
        ctrl_shadow = f"0 0 10px {tok['accent_glow']}"
        active_shadow = f"0 0 16px {tok['accent_glow']}"
    else:
        ctrl_shadow = "none"
        active_shadow = f"0 0 12px {tok['accent_glow']}"

    bw = int(tok["border_width_px"])
    bstyle = tok["border_style"]
    ctrl_bw = max(1, bw) if (bw > 0 or smode in ("bevel", "retro_bevel", "hard", "brutal", "pixel")) else 1
    border_rule = f"{bw}px {bstyle} {tok['border_color']}" if bw > 0 else "none"
    sub_border_rule = f"{ctrl_bw}px {bstyle} {tok['border_color']}"

    # 1. Eww SCSS tokens + live structural rules across controls
    eww_scss = CFG_DIR / "eww" / "style-tokens.scss"
    atomic_write(
        eww_scss,
        "\n".join([
            f"// Auto-generated by style-engine.py — ui_style: {tok['id']} ({tok['name']})",
            f"$ui-style-id: \"{tok['id']}\";",
            f"$ui-radius: {rad}px;",
            f"$ui-subcard-radius: {sub_rad}px;",
            f"$ui-pill-radius: {btn_rad}px;",
            f"$ui-border-width: {bw}px;",
            f"$ui-ctrl-border-width: {ctrl_bw}px;",
            f"$ui-border-style: {bstyle};",
            f"$ui-border-color: {tok['border_color']};",
            f"$ui-border-active: {tok['border_active']};",
            f"$ui-border-rule: {border_rule};",
            f"$ui-sub-border-rule: {sub_border_rule};",
            f"$ui-card-bg: {tok['card_bg_css']};",
            f"$ui-surface-bg: {tok['surface_bg']};",
            f"$ui-surface-alt: {tok['surface_alt']};",
            f"$ui-surface-hover: {tok['surface_hover']};",
            f"$ui-shadow-outer: {tok['outer_shadow']};",
            f"$ui-shadow-inner: {tok['inner_shadow']};",
            f"$ui-shadow-combined: {box_shadow_combined};",
            f"$ui-shadow-control: {ctrl_shadow};",
            f"$ui-shadow-active: {active_shadow};",
            f"$ui-accent: {tok['accent']};",
            f"$ui-accent-bright: {tok['accent_bright']};",
            f"$ui-accent-soft: {tok['accent_soft']};",
            f"$ui-accent-glow: {tok['accent_glow']};",
            f"$ui-on-accent: {tok['on_accent']};",
            f"$ui-text-primary: {tok['text_primary']};",
            f"$ui-text-secondary: {tok['text_secondary']};",
            f"$ui-text-muted: {tok['text_muted']};",
            f"$ui-font-family: {tok['font_family']};",
            f"$ui-font-size: {font_px}px;",
            f"$ui-title-size: {title_px}px;",
            f"$ui-font-weight: {tok['font_weight']};",
            f"$ui-spacing: {tok['spacing_px']}px;",
            f"$ui-anim-ms: {tok['anim_ms']}ms;",
            "",
        ]),
    )

    # 2. Waybar CSS tokens & UI-style surface rules (for all 9 layouts)
    wb_css = CFG_DIR / "waybar" / "style-tokens.css"
    wb_rad = max(0, min(rad, 18))
    wb_pill_rad = 0 if rad == 0 else min(btn_rad, 16)
    wb_bw = max(0, min(bw, 3))
    wb_font_px = round(11.5 * tok["font_scale"], 1)
    atomic_write(
        wb_css,
        "\n".join([
            f"/* Auto-generated by style-engine.py — ui_style: {tok['id']} ({tok['name']}) */",
            f"@define-color ui_surface {tok['surface_bg']};",
            f"@define-color ui_surface_alt {tok['surface_alt']};",
            f"@define-color ui_surface_hover {tok['surface_hover']};",
            f"@define-color ui_border {tok['border_color']};",
            f"@define-color ui_border_active {tok['border_active']};",
            f"@define-color ui_accent {tok['accent']};",
            f"@define-color ui_accent_bright {tok['accent_bright']};",
            f"@define-color ui_on_accent {tok['on_accent']};",
            f"@define-color ui_text {tok['text_primary']};",
            "",
            "window#waybar * {",
            f"  font-family: {tok['font_family']};",
            f"  font-size: {wb_font_px}px;",
            f"  font-weight: {tok['font_weight']};",
            "}",
            "",
            "window#waybar {",
            f"  min-height: {tok['bar_height']}px;",
            f"  color: {tok['text_primary']};",
            f"  border-radius: {0 if rad == 0 else wb_rad}px;",
            f"  transition: all {tok['anim_ms']}ms ease;",
            "}",
            *([] if tok.get("bar_position", "top") != "bottom" else [
                "window#waybar {",
                "  border-bottom: none;",
                f"  border-top: {max(1, wb_bw)}px {bstyle} {tok['border_color']};",
                "}",
            ]),
            "",
            "window#waybar #custom-submap.hidden,",
            "window#waybar #custom-recording.hidden,",
            "window#waybar #custom-live-activity.hidden,",
            "window#waybar #custom-updates.hidden,",
            "window#waybar #custom-submap.empty,",
            "window#waybar #custom-recording.empty,",
            "window#waybar #custom-live-activity.empty {",
            "  min-width: 0;",
            "  padding: 0;",
            "  margin: 0;",
            "  border: none;",
            "  background: transparent;",
            "  box-shadow: none;",
            "}",
            "",
            "window#waybar tooltip {",
            f"  background: {tok['surface_bg']};",
            f"  border: {max(1, wb_bw)}px {bstyle} {tok['border_active']};",
            f"  border-radius: {wb_pill_rad}px;",
            f"  color: {tok['text_primary']};",
            "}",
            "",
            "window#waybar .modules-left > widget > *,",
            "window#waybar .modules-center > widget > *,",
            "window#waybar .modules-right > widget > *,",
            "window#waybar #island-pill,",
            "window#waybar #flat-media,",
            "window#waybar #islands-sys,",
            "window#waybar #islands-status,",
            "window#waybar #split-left,",
            "window#waybar #split-center,",
            "window#waybar #split-right,",
            "window#waybar #tray-drawer,",
            "window#waybar #workspaces {",
            f"  border-radius: {wb_pill_rad}px;",
            f"  transition: all {tok['anim_ms']}ms ease;",
            "}",
            "",
            "window#waybar #tray-drawer {",
            "  padding: 0 2px;",
            "}",
            "",
            "window#waybar #custom-tray-toggle {",
            "  padding: 0 6px;",
            f"  color: {tok['text_muted']};",
            "}",
            "",
            "window#waybar #workspaces button {",
            f"  border-radius: {0 if rad == 0 else min(btn_rad, 14)}px;",
            f"  transition: all {tok['anim_ms']}ms cubic-bezier(0.22, 1, 0.36, 1);",
            "}",
            "",
            "window#waybar #workspaces button.urgent {",
            f"  background: {tok['danger_soft']};",
            f"  color: {tok['danger']};",
            f"  border: {max(1, wb_bw)}px {bstyle} {tok['danger']};",
            "}",
            "",
            "window#waybar #workspaces button.active,",
            "window#waybar #workspaces button.focused {",
            f"  background: {tok['accent']};",
            f"  color: {tok['on_accent']};",
            f"  border: {max(1, wb_bw)}px {bstyle} {tok['border_active']};",
            f"  box-shadow: {ctrl_shadow};",
            "}",
            "",
            "window#waybar #workspaces button:hover,",
            "window#waybar #custom-date:hover,",
            "window#waybar #clock:hover,",
            "window#waybar #custom-clock:hover,",
            "window#waybar #custom-flat-datetime:hover,",
            "window#waybar #window:hover,",
            "window#waybar #pulseaudio:hover,",
            "window#waybar #network:hover,",
            "window#waybar #bluetooth:hover,",
            "window#waybar #battery:hover,",
            "window#waybar #custom-weather:hover,",
            "window#waybar #custom-notifications:hover,",
            "window#waybar #custom-quicksettings:hover,",
            "window#waybar #custom-tray-toggle:hover,",
            "window#waybar #custom-power:hover,",
            "window#waybar #custom-launcher:hover {",
            f"  background: {tok['surface_hover']};",
            f"  box-shadow: {ctrl_shadow};",
            "}",
            "",
            # Distinctive bar + module treatment for structured / solid / neon / bevel styles
            *([] if tok["id"] in ("glass", "minimal") else [
                "window#waybar {",
                f"  background: {tok['card_bg_css']};",
                f"  border: {wb_bw}px {bstyle} {tok['border_color']};",
                f"  box-shadow: {box_shadow_combined};",
                "}",
                "window#waybar #custom-date,",
                "window#waybar #clock,",
                "window#waybar #custom-clock,",
                "window#waybar #custom-flat-datetime,",
                "window#waybar #window,",
                "window#waybar #pulseaudio,",
                "window#waybar #network,",
                "window#waybar #bluetooth,",
                "window#waybar #battery,",
                "window#waybar #custom-weather,",
                "window#waybar #custom-updates,",
                "window#waybar #custom-notifications,",
                "window#waybar #custom-quicksettings,",
                "window#waybar #custom-tray-toggle,",
                "window#waybar #custom-power,",
                "window#waybar #custom-launcher,",
                "window#waybar #island-pill,",
                "window#waybar #flat-media,",
                "window#waybar #islands-sys,",
                "window#waybar #islands-status,",
                "window#waybar #split-left,",
                "window#waybar #split-center,",
                "window#waybar #split-right,",
                "window#waybar #workspaces {",
                f"  background: {tok['surface_alt']};",
                f"  border: {ctrl_bw if smode in ('bevel', 'retro_bevel', 'hard', 'brutal', 'pixel') or bstyle == 'double' else min(1, wb_bw)}px {bstyle} {tok['border_color']};",
                f"  box-shadow: {ctrl_shadow};",
                "}",
                "",
            ]),
        ]),
    )

    # 3. SwayNC CSS tokens
    swaync_css = CFG_DIR / "swaync" / "colors-waybar.css"
    if swaync_css.parent.exists():
        rgb = hex_to_rgb(tok["solid_bg"], (20, 22, 36))
        atomic_write(
            swaync_css,
            "\n".join([
                f"/* Auto-synced by style-engine.py — ui_style: {tok['id']} */",
                f"@define-color cc-bg {tok['surface_bg']};",
                f"@define-color noti-border-color {tok['border_color']};",
                f"@define-color noti-bg {tok['surface_alt']};",
                f"@define-color noti-bg-opaque {tok['solid_alt']};",
                f"@define-color noti-bg-darker {tok['solid_bg']};",
                f"@define-color noti-bg-hover {tok['surface_hover']};",
                f"@define-color noti-bg-focus {tok['surface_hover']};",
                "@define-color noti-close-bg rgba(255, 255, 255, 0.10);",
                f"@define-color noti-close-bg-hover {tok['accent_soft']};",
                f"@define-color text-color {tok['text_primary']};",
                f"@define-color text-color-disabled {tok['text_muted']};",
                f"@define-color bg-selected {tok['accent']};",
                f"@define-color mw-accent {tok['accent']};",
                f"@define-color mw-accent-bright {tok['accent_bright']};",
                f"@define-color mw-on-accent {tok['on_accent']};",
                f"@define-color mw-danger {tok['danger']};",
                f"@define-color mw-border-active {tok['border_active']};",
                ":root {",
                f"  --cc-bg: {tok['surface_bg']};",
                f"  --noti-border-color: {tok['border_color']};",
                f"  --noti-bg: {rgb[0]}, {rgb[1]}, {rgb[2]};",
                f"  --noti-bg-alpha: {tok['surface_opacity']};",
                f"  --noti-bg-darker: {tok['solid_bg']};",
                f"  --noti-bg-hover: {tok['solid_hover']};",
                f"  --noti-bg-focus: {tok['surface_hover']};",
                "  --noti-close-bg: rgba(255, 255, 255, 0.10);",
                f"  --noti-close-bg-hover: {tok['accent_soft']};",
                f"  --text-color: {tok['text_primary']};",
                f"  --text-color-disabled: {tok['text_muted']};",
                f"  --bg-selected: {tok['accent']};",
                f"  --mw-accent: {tok['accent']};",
                f"  --mw-accent-bright: {tok['accent_bright']};",
                f"  --mw-accent-soft: {tok['accent_soft']};",
                f"  --mw-text-secondary: {tok['text_secondary']};",
                f"  --mw-danger: {tok['danger']};",
                f"  --mw-danger-soft: {tok['danger_soft']};",
                f"  --mw-glass-sheen: {'rgba(255, 255, 255, 0.14)' if tok['gradient_mode'] in ('glass', 'liquid', 'chrome', 'holographic') else 'rgba(255, 255, 255, 0.0)'};",
                f"  --notification-shadow: {box_shadow_combined};",
                f"  --border-radius: {tok['radius_px']}px;",
                f"  --border: {tok['border_width_px']}px {tok['border_style']} {tok['border_color']};",
                f"  --hover-tranistion: all {tok['anim_ms']}ms cubic-bezier(0.22, 1, 0.36, 1);",
                "}",
                "",
            ]),
        )

    # 4. Rofi tokens
    rofi_colors = CFG_DIR / "rofi" / "themes" / "colors.rasi"
    if rofi_colors.parent.exists():
        rofi_rad = max(0, tok["radius_px"])
        rofi_elem_rad = max(0, min(tok["radius_pill_px"], max(0, rofi_rad - 4)))
        atomic_write(
            rofi_colors,
            "\n".join([
                f"/* Auto-synced by style-engine.py — ui_style: {tok['id']} */",
                "* {",
                f"    bg-window:      {tok['surface_bg']};",
                f"    bg-surface:     {tok['surface_alt']};",
                f"    bg-elevated:    {tok['solid_hover']};",
                "    bg-subtle:      rgba(255, 255, 255, 5%);",
                f"    bg-accent-soft: {tok['accent_soft']};",
                f"    border-subtle:  {tok['border_color']};",
                f"    border-active:  {tok['border_active']};",
                f"    fg-primary:     {tok['text_primary']};",
                f"    fg-secondary:   {tok['text_secondary']};",
                f"    fg-muted:       {tok['text_muted']};",
                f"    accent:         {tok['accent']};",
                f"    accent-alt:     {tok['accent_bright']};",
                f"    on-accent:      {tok['on_accent']};",
                f"    urgent-color:   {tok['danger']};",
                f"    ui-radius:      {rofi_rad}px;",
                f"    ui-elem-radius: {rofi_elem_rad}px;",
                f"    ui-border-px:   {max(1, tok['border_width_px'])}px;",
                "}",
                "",
            ]),
        )

    # 5. Wlogout tokens & style rules
    wl_tokens = CFG_DIR / "wlogout" / "style-tokens.css"
    if wl_tokens.parent.exists():
        atomic_write(
            wl_tokens,
            "\n".join([
                f"/* Auto-synced by style-engine.py — ui_style: {tok['id']} */",
                f"@define-color ui_surface {tok['surface_bg']};",
                f"@define-color ui_border {tok['border_color']};",
                f"@define-color ui_border_active {tok['border_active']};",
                f"@define-color ui_accent_soft {tok['accent_soft']};",
                f"@define-color ui_accent_glow {tok['accent_glow']};",
                f"@define-color ui_text {tok['text_primary']};",
                "",
                "button {",
                f"  color: {tok['text_primary']};",
                f"  background: {tok['card_bg_css']};",
                f"  border: {max(1, tok['border_width_px'])}px {tok['border_style']} {tok['border_color']};",
                f"  border-radius: {tok['radius_px']}px;",
                f"  box-shadow: {box_shadow_combined};",
                f"  transition: all {tok['anim_ms']}ms ease;",
                "}",
                "button:focus, button:active, button:hover {",
                f"  background-color: {tok['accent_soft']};",
                f"  border-color: {tok['border_active']};",
                f"  box-shadow: 0 0 22px {tok['accent_glow']};",
                "}",
                "",
            ]),
        )

    # 6. Quickshell shared tokens JSON (Lockscreen + Launcher + Settings + DesignSystem)
    qml_tok = dict(tok)
    qml_tok["sub_radius_px"] = sub_rad
    qml_tok["pill_radius_px"] = btn_rad
    qml_tok["ctrl_border_width_px"] = ctrl_bw
    qml_json_text = json.dumps(qml_tok, indent=2, ensure_ascii=False) + "\n"

    lock_json = CFG_DIR / "lock" / "style-tokens.json"
    if lock_json.parent.exists():
        atomic_write(lock_json, qml_json_text)

    ds_json = STATE_DIR / "design-tokens.json"
    atomic_write(ds_json, qml_json_text)


def main() -> None:
    args = sys.argv[1:]
    reg = load_registry()
    cmd = args[0] if args else "--emit"

    if cmd == "--list":
        as_json = "--json" in args
        styles = reg.get("styles", [])
        if as_json:
            print(json.dumps(styles, indent=2))
        else:
            for i, s in enumerate(styles, 1):
                print(f"{i:2d}. {s['id']:16s}  [{s['category']:12s}]  {s['name']} — {s['tagline']}")
        return

    if cmd == "--validate":
        cand = args[1] if len(args) > 1 else ""
        st, ok = resolve_style(cand, reg)
        print(json.dumps({"valid": ok, "resolved": st["id"], "name": st["name"]}))
        raise SystemExit(0 if ok else 1)

    if cmd == "--auto-pair" and len(args) > 1:
        bar = args[1].strip()
        paired = reg.get("bar_auto_pair", {}).get(bar, reg.get("default_style", "glass"))
        print(paired)
        return

    if cmd == "--tokens":
        style_arg = args[1] if len(args) > 1 and not args[1].startswith("--") else None
        tok = build_tokens(style_arg)
        print(json.dumps(tok, indent=2, ensure_ascii=False))
        return

    if cmd == "--emit":
        style_arg = None
        if len(args) > 1 and not args[1].startswith("--"):
            style_arg = args[1]
        tok = build_tokens(style_arg)
        emit_all_targets(tok)
        print(json.dumps({"ok": True, "id": tok["id"], "name": tok["name"], "blur_mode": tok["blur_mode"]}))
        return

    print("Usage: style-engine.py [--list [--json] | --validate <id> | --auto-pair <bar> | --tokens [id] | --emit [id]]", file=sys.stderr)
    raise SystemExit(1)


if __name__ == "__main__":
    main()
