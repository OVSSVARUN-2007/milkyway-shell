#!/usr/bin/env python3
"""style-engine.py — Meridian v8.0.5 centralized design-token compiler for Waybar, Eww, SwayNC, Wlogout, Lockscreen & Quickshell."""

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


def hex_to_rgb(hx: str, default: tuple[int, int, int] = (17, 19, 23)) -> tuple[int, int, int]:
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

    accent = base.get("accent", "#2dd4bf")
    accent_alt = base.get("accent_alt", "#e5a95c")
    accent_bright = base.get("accent_bright", "#5eead4")
    on_accent = base.get("on_accent", "#091012")
    text_primary = base.get("text_primary", "#edf1f7")
    text_secondary = base.get("text_secondary", "#b7c1d1")
    text_muted = base.get("text_muted", "#758096")
    danger = base.get("danger", "#f87171")
    warning = base.get("warning", "#e5a95c")
    green = base.get("green", "#4ade80")
    solid_bg = base.get("solid_bg") or "#111317"
    solid_alt = base.get("solid_alt") or "#181b21"
    solid_hover = base.get("solid_hover") or "#22262f"
    neu_light = base.get("neu_light", "rgba(255, 255, 255, 0.05)")
    neu_dark = base.get("neu_dark", "rgba(0, 0, 0, 0.45)")

    if HEX_RE.match(str(app.get("accent_override", "") or "")):
        accent = app["accent_override"]
        accent_bright = accent

    color_scheme = str(app.get("color_scheme", "dark") or "dark").lower()
    if color_scheme == "auto":
        day_flag = STATE_DIR / "daynight-phase"
        color_scheme = "light" if (day_flag.exists() and day_flag.read_text(encoding="utf-8").strip().lower() == "day") else "dark"
    elif color_scheme not in ("light", "dark"):
        color_scheme = "dark"

    glass_variant = str(app.get("glass_variant", "minimal") or "minimal").lower()
    if glass_variant not in ("minimal", "clear", "tinted"):
        glass_variant = "minimal"

    if color_scheme == "light":
        solid_bg = "#f3f4f6"
        solid_alt = "#ffffff"
        solid_hover = "#e5e8ee"
        text_primary = "#111317"
        text_secondary = "#3f4654"
        text_muted = "#646d7e"
        on_accent = "#ffffff"
        # Ensure high-contrast mineral accent on light surfaces
        ar, ag, ab = hex_to_rgb(accent, (13, 148, 136))
        if (0.2126 * ar + 0.7152 * ag + 0.0722 * ab) > 155:
            accent = f"#{max(0, int(ar * 0.62)):02x}{max(0, int(ag * 0.62)):02x}{max(0, int(ab * 0.62)):02x}"
            accent_bright = accent

    raw_alpha = app.get("surface_alpha", "")
    try:
        if str(raw_alpha).strip() != "":
            opacity = float(raw_alpha)
        elif glass_variant == "clear":
            opacity = 0.80
        elif glass_variant == "tinted":
            opacity = 0.89
        else:
            opacity = float(st.get("surface_opacity", 0.94))
    except Exception:
        opacity = float(st.get("surface_opacity", 0.94))
    opacity = max(0.35, min(1.0, opacity))

    reduced_motion = bool(app.get("reduced_motion", False))
    raw_rad = str(app.get("card_radius", "") or "").replace("px", "").strip()
    try:
        radius_px = int(raw_rad) if raw_rad.isdigit() else int(st.get("radius_px", 10))
    except Exception:
        radius_px = int(st.get("radius_px", 10))

    try:
        bw = max(0, min(3, int(app.get("border_width", st.get("border_width_px", 1)))))
    except Exception:
        bw = 1

    try:
        anim_scale = 0.0 if reduced_motion else float(app.get("animation_scale", 1.0))
    except Exception:
        anim_scale = 0.0 if reduced_motion else 1.0
    anim_ms = max(0, int(round(int(st.get("anim_ms", 120)) * anim_scale)))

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
        bar_height = max(24, min(56, int(app.get("bar_height", 36))))
    except Exception:
        bar_height = 36

    bar_position = app.get("bar_position", "top")
    if bar_position not in ("top", "bottom"):
        bar_position = "top"

    bg_rgb = hex_to_rgb(solid_bg, (17, 19, 23))
    alt_rgb = hex_to_rgb(solid_alt, (24, 27, 33))
    hov_rgb = hex_to_rgb(solid_hover, (34, 38, 47))
    acc_rgb = hex_to_rgb(accent, (45, 212, 191))
    dng_rgb = hex_to_rgb(danger, (248, 113, 113))

    surf_bg = solid_bg if opacity >= 0.99 else rgba(bg_rgb, opacity)
    surf_alt = solid_alt if opacity >= 0.99 else rgba(alt_rgb, min(1.0, opacity))
    surf_hov = solid_hover if opacity >= 0.99 else rgba(hov_rgb, min(1.0, opacity + 0.04))

    border_color = rgba((17, 19, 23), 0.12) if color_scheme == "light" else rgba((255, 255, 255), 0.10)
    border_active = accent
    accent_soft = rgba(acc_rgb, 0.15 if color_scheme == "light" else 0.16)
    accent_glow = rgba(acc_rgb, 0.22)
    danger_soft = rgba(dng_rgb, 0.16)

    bg_sunken = rgba((0, 0, 0), 0.05) if color_scheme == "light" else rgba((0, 0, 0), 0.34)
    bg_control = rgba((17, 19, 23), 0.06) if color_scheme == "light" else rgba((255, 255, 255), 0.06)
    bg_pressed = rgba((17, 19, 23), 0.12) if color_scheme == "light" else rgba((255, 255, 255), 0.14)

    outer_shadow = "none" if shadow_scale <= 0.05 else (
        f"0 10px 26px rgba(17,19,23,{0.10 * min(1.2, shadow_scale):.2f})"
        if color_scheme == "light"
        else f"0 14px 32px rgba(0,0,0,{0.42 * min(1.2, shadow_scale):.2f})"
    )
    inner_shadow = "inset 0 1px 0 rgba(255,255,255,0.65)" if color_scheme == "light" else "inset 0 1px 0 rgba(255,255,255,0.06)"

    return {
        "valid_request": valid,
        "id": st["id"],
        "name": st["name"],
        "category": st.get("category", "Core"),
        "color_scheme": color_scheme,
        "glass_variant": glass_variant,
        "reduced_motion": reduced_motion,
        "radius_px": radius_px,
        "radius_pill_px": 4,
        "border_width_px": bw,
        "border_style": "solid",
        "surface_opacity": round(opacity, 2),
        "blur_mode": "off",
        "glow_intensity": 0.0,
        "shadow_mode": "flat",
        "gradient_mode": "flat",
        "font_family": st.get("font_family", '"Inter", "JetBrainsMono Nerd Font", sans-serif'),
        "mono_font": st.get("mono_font", '"JetBrainsMono Nerd Font", monospace'),
        "font_weight": int(st.get("font_weight", 500)),
        "spacing_px": int(st.get("spacing_px", 8)),
        "button_shape": st.get("button_shape", "rounded"),
        "anim_ms": anim_ms,
        "anim_fast_ms": max(0, int(round(100 * anim_scale))),
        "anim_hover_ms": max(0, int(round(110 * anim_scale))),
        "anim_nav_ms": max(0, int(round(140 * anim_scale))),
        "anim_open_ms": max(0, int(round(150 * anim_scale))),
        "anim_close_ms": max(0, int(round(110 * anim_scale))),
        "font_scale": round(font_scale, 2),
        "icon_scale": round(icon_scale, 2),
        "shadow_scale": round(shadow_scale, 2),
        "bar_height": bar_height,
        "bar_position": bar_position,
        "bg_canvas": solid_bg,
        "bg_surface": surf_bg,
        "bg_elevated": surf_alt,
        "bg_sunken": bg_sunken,
        "bg_control": bg_control,
        "bg_hover": surf_hov,
        "bg_pressed": bg_pressed,
        "bg_selected": accent_soft,
        "solid_bg": solid_bg,
        "solid_alt": solid_alt,
        "solid_hover": solid_hover,
        "surface_bg": surf_bg,
        "surface_alt": surf_alt,
        "surface_hover": surf_hov,
        "card_bg_css": surf_bg,
        "border_hairline": border_color,
        "border_color": border_color,
        "border_active": border_active,
        "border_focus": accent,
        "outer_shadow": outer_shadow,
        "inner_shadow": inner_shadow,
        "neu_light": neu_light,
        "neu_dark": neu_dark,
        "accent": accent,
        "accent_alt": accent_alt,
        "accent_bright": accent_bright,
        "accent_soft": accent_soft,
        "accent_glow": accent_glow,
        "on_accent": on_accent,
        "text_primary": text_primary,
        "text_secondary": text_secondary,
        "text_muted": text_muted,
        "green": green,
        "warning": warning,
        "danger": danger,
        "danger_soft": danger_soft,
        "disabled_opacity": 0.45,
        "bar_row_height": 36,
        "panel_width_cc": 520,
        "osd_width": 320,
        "osd_height": 52,
    }


def emit_all_targets(tok: dict) -> None:
    rad = int(tok["radius_px"])
    sub_rad = max(0, rad - 2)
    btn_rad = 4 if rad > 0 else 0
    bw = int(tok["border_width_px"])
    bstyle = tok["border_style"]
    ctrl_bw = max(1, bw)
    font_px = round(12.5 * tok["font_scale"], 1)
    title_px = round(14.0 * tok["font_scale"], 1)
    box_shadow_combined = tok["outer_shadow"] if tok["inner_shadow"] == "none" else f"{tok['inner_shadow']}, {tok['outer_shadow']}"
    border_rule = f"{bw}px {bstyle} {tok['border_color']}" if bw > 0 else "none"
    sub_border_rule = f"{ctrl_bw}px {bstyle} {tok['border_color']}"

    # 1. Eww SCSS tokens (pure design variables, GTK-compatible)
    eww_scss = CFG_DIR / "eww" / "style-tokens.scss"
    atomic_write(
        eww_scss,
        "\n".join([
            f"// Auto-generated by style-engine.py — Meridian {tok['id']} ({tok['color_scheme']})",
            f"$ui-style-id: \"{tok['id']}\";",
            f"$ui-scheme: \"{tok['color_scheme']}\";",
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
            f"$ui-card-bg: {tok['surface_bg']};",
            f"$ui-surface-bg: {tok['surface_bg']};",
            f"$ui-surface-alt: {tok['surface_alt']};",
            f"$ui-surface-sunken: {tok['bg_sunken']};",
            f"$ui-surface-hover: {tok['surface_hover']};",
            f"$ui-shadow-outer: {tok['outer_shadow']};",
            f"$ui-shadow-inner: {tok['inner_shadow']};",
            f"$ui-shadow-combined: {box_shadow_combined};",
            "$ui-shadow-control: none;",
            "$ui-shadow-active: none;",
            f"$ui-accent: {tok['accent']};",
            f"$ui-accent-alt: {tok['accent_alt']};",
            f"$ui-accent-bright: {tok['accent_bright']};",
            f"$ui-accent-soft: {tok['accent_soft']};",
            f"$ui-accent-glow: {tok['accent_glow']};",
            f"$ui-on-accent: {tok['on_accent']};",
            f"$ui-text-primary: {tok['text_primary']};",
            f"$ui-text-secondary: {tok['text_secondary']};",
            f"$ui-text-muted: {tok['text_muted']};",
            f"$ui-green: {tok['green']};",
            f"$ui-warning: {tok['warning']};",
            f"$ui-danger: {tok['danger']};",
            f"$ui-danger-soft: {tok['danger_soft']};",
            f"$ui-font-family: {tok['font_family']};",
            f"$ui-mono-font: {tok['mono_font']};",
            f"$ui-font-size: {font_px}px;",
            f"$ui-title-size: {title_px}px;",
            f"$ui-font-weight: {tok['font_weight']};",
            f"$ui-spacing: {tok['spacing_px']}px;",
            f"$ui-anim-ms: {tok['anim_ms']}ms;",
            "",
        ]),
    )

    # 2. Waybar CSS tokens ONLY — zero structural/pill geometry overrides!
    wb_css = CFG_DIR / "waybar" / "style-tokens.css"
    wb_font_px = round(12.0 * tok["font_scale"], 1)
    atomic_write(
        wb_css,
        "\n".join([
            f"/* Auto-generated by style-engine.py — Meridian ({tok['color_scheme']}) */",
            f"@define-color ui_bg {tok['solid_bg']};",
            f"@define-color ui_surface {tok['surface_bg']};",
            f"@define-color ui_surface_alt {tok['surface_alt']};",
            f"@define-color ui_surface_sunken {tok['bg_sunken']};",
            f"@define-color ui_surface_hover {tok['surface_hover']};",
            f"@define-color ui_border {tok['border_color']};",
            f"@define-color ui_border_active {tok['border_active']};",
            f"@define-color ui_accent {tok['accent']};",
            f"@define-color ui_accent_alt {tok['accent_alt']};",
            f"@define-color ui_accent_bright {tok['accent_bright']};",
            f"@define-color ui_accent_soft {tok['accent_soft']};",
            f"@define-color ui_on_accent {tok['on_accent']};",
            f"@define-color ui_text {tok['text_primary']};",
            f"@define-color ui_text_secondary {tok['text_secondary']};",
            f"@define-color ui_text_muted {tok['text_muted']};",
            f"@define-color ui_green {tok['green']};",
            f"@define-color ui_warning {tok['warning']};",
            f"@define-color ui_danger {tok['danger']};",
            f"@define-color ui_danger_soft {tok['danger_soft']};",
            "",
            "window#waybar * {",
            f"  font-family: {tok['font_family']};",
            f"  font-size: {wb_font_px}px;",
            f"  font-weight: {tok['font_weight']};",
            "}",
            "",
            *([] if tok.get("bar_position", "top") != "bottom" else [
                "window#waybar {",
                "  border-bottom: none;",
                f"  border-top: {max(1, bw)}px solid {tok['border_color']};",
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
            "}",
            "",
            "window#waybar tooltip {",
            f"  background: {tok['solid_alt']};",
            f"  border: 1px solid {tok['border_active']};",
            "  border-radius: 6px;",
            f"  color: {tok['text_primary']};",
            "}",
            "",
        ]),
    )

    # 3. SwayNC CSS tokens
    swaync_css = CFG_DIR / "swaync" / "colors-waybar.css"
    if swaync_css.parent.exists():
        rgb = hex_to_rgb(tok["solid_bg"], (17, 19, 23))
        atomic_write(
            swaync_css,
            "\n".join([
                f"/* Auto-synced by style-engine.py — Meridian ({tok['color_scheme']}) */",
                f"@define-color cc-bg {tok['surface_bg']};",
                f"@define-color noti-border-color {tok['border_color']};",
                f"@define-color noti-bg {tok['surface_alt']};",
                f"@define-color noti-bg-opaque {tok['solid_alt']};",
                f"@define-color noti-bg-darker {tok['solid_bg']};",
                f"@define-color noti-bg-hover {tok['surface_hover']};",
                f"@define-color noti-bg-focus {tok['surface_hover']};",
                f"@define-color noti-close-bg {tok['bg_control']};",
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
                f"  --noti-close-bg: {tok['bg_control']};",
                f"  --noti-close-bg-hover: {tok['accent_soft']};",
                f"  --text-color: {tok['text_primary']};",
                f"  --text-color-disabled: {tok['text_muted']};",
                f"  --bg-selected: {tok['accent']};",
                f"  --mw-accent: {tok['accent']};",
                f"  --mw-accent-alt: {tok['accent_alt']};",
                f"  --mw-accent-bright: {tok['accent_bright']};",
                f"  --mw-accent-soft: {tok['accent_soft']};",
                f"  --mw-text-secondary: {tok['text_secondary']};",
                f"  --mw-danger: {tok['danger']};",
                f"  --mw-danger-soft: {tok['danger_soft']};",
                f"  --notification-shadow: {box_shadow_combined};",
                f"  --border-radius: {rad}px;",
                f"  --border: 1px solid {tok['border_color']};",
                f"  --hover-tranistion: all {tok['anim_ms']}ms ease;",
                "}",
                "",
            ]),
        )

    # 4. Wlogout tokens
    wl_tokens = CFG_DIR / "wlogout" / "style-tokens.css"
    if wl_tokens.parent.exists():
        atomic_write(
            wl_tokens,
            "\n".join([
                f"/* Auto-synced by style-engine.py — Meridian ({tok['color_scheme']}) */",
                f"@define-color ui_bg {tok['solid_bg']};",
                f"@define-color ui_surface {tok['surface_bg']};",
                f"@define-color ui_surface_alt {tok['surface_alt']};",
                f"@define-color ui_surface_hover {tok['surface_hover']};",
                f"@define-color ui_border {tok['border_color']};",
                f"@define-color ui_border_active {tok['border_active']};",
                f"@define-color ui_accent {tok['accent']};",
                f"@define-color ui_accent_soft {tok['accent_soft']};",
                f"@define-color ui_text {tok['text_primary']};",
                f"@define-color ui_text_muted {tok['text_muted']};",
                f"@define-color ui_danger {tok['danger']};",
                f"@define-color ui_danger_soft {tok['danger_soft']};",
                "",
            ]),
        )

    # 5. Quickshell shared tokens JSON (Lockscreen + Control Center + Dock + OSD + Settings)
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
        styles = reg.get("styles", [])
        if "--json" in args:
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
        paired = reg.get("bar_auto_pair", {}).get(bar, reg.get("default_style", "minimal"))
        print(paired)
        return

    if cmd == "--tokens":
        style_arg = args[1] if len(args) > 1 and not args[1].startswith("--") else None
        tok = build_tokens(style_arg)
        print(json.dumps(tok, indent=2, ensure_ascii=False))
        return

    if cmd == "--emit":
        style_arg = args[1] if len(args) > 1 and not args[1].startswith("--") else None
        tok = build_tokens(style_arg)
        emit_all_targets(tok)
        print(json.dumps({"ok": True, "id": tok["id"], "name": tok["name"], "blur_mode": tok["blur_mode"]}))
        return

    print("Usage: style-engine.py [--list [--json] | --validate <id> | --auto-pair <bar> | --tokens [id] | --emit [id]]", file=sys.stderr)
    raise SystemExit(1)


if __name__ == "__main__":
    main()
