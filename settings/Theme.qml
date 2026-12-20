// Theme.qml — Reactive color & 28-style design tokens for Milkyway Settings Window.
import QtQuick
import Quickshell
import Quickshell.Io

QtObject {
    id: theme

    readonly property string lockDir: Quickshell.env("HOME") + "/.config/lock"
    property var colMap: ({})
    property var styleTok: ({})

    property FileView waybarColorsFile: FileView {
        path: theme.lockDir + "/colors-waybar"
        blockLoading: true
        watchChanges: true
        onFileChanged: {
            reload();
            theme.refreshColors();
        }
    }

    property FileView styleTokensFile: FileView {
        path: theme.lockDir + "/style-tokens.json"
        blockLoading: true
        watchChanges: true
        onFileChanged: {
            reload();
            theme.refreshStyleTok();
        }
    }

    function refreshStyleTok() {
        try {
            const raw = styleTokensFile.text();
            if (!raw) return;
            const obj = JSON.parse(raw);
            if (obj && typeof obj === "object") styleTok = obj;
        } catch (e) {}
    }

    function refreshColors() {
        const raw = waybarColorsFile.text();
        const out = {};
        if (raw) {
            const lines = raw.split(/\r?\n/);
            for (let i = 0; i < lines.length; i++) {
                const line = lines[i].trim();
                if (!line || line.startsWith("#")) continue;
                const eq = line.indexOf("=");
                if (eq <= 0) continue;
                const k = line.slice(0, eq).trim();
                let v = line.slice(eq + 1).trim();
                v = v.replace(/^["']|["']$/g, "");
                out[k] = v;
            }
        }
        colMap = out;
    }

    function parseColorStr(raw, fallbackColor) {
        if (!raw) return fallbackColor;
        const s = raw.trim();
        if (s.startsWith("#")) return Qt.color(s);
        const m = s.match(/^rgba?\(\s*([0-9.]+)\s*,\s*([0-9.]+)\s*,\s*([0-9.]+)(?:\s*,\s*([0-9.]+))?\s*\)$/i);
        if (m) {
            return Qt.rgba(
                parseFloat(m[1]) / 255.0,
                parseFloat(m[2]) / 255.0,
                parseFloat(m[3]) / 255.0,
                m[4] !== undefined ? parseFloat(m[4]) : 1.0
            );
        }
        return fallbackColor;
    }

    function hexWithAlpha(hexStr, alpha, fallbackColor) {
        const c = parseColorStr(hexStr, fallbackColor);
        return Qt.rgba(c.r, c.g, c.b, alpha);
    }

    readonly property string uiStyleId: styleTok.id || colMap["waybar_popup_style"] || "glass"
    readonly property string uiStyleName: styleTok.name || "Frosted Glass"
    readonly property string uiCategory: styleTok.category || "Core"
    readonly property int cardRadiusPx: styleTok.radius_px !== undefined ? parseInt(styleTok.radius_px, 10) : 14
    readonly property int subRadiusPx: styleTok.sub_radius_px !== undefined ? parseInt(styleTok.sub_radius_px, 10) : Math.max(0, cardRadiusPx - 3)
    readonly property int pillRadiusPx: styleTok.pill_radius_px !== undefined ? Math.min(24, parseInt(styleTok.pill_radius_px, 10)) : 10
    readonly property int borderWidthPx: styleTok.border_width_px !== undefined ? Math.max(0, parseInt(styleTok.border_width_px, 10)) : 1
    readonly property int ctrlBorderPx: styleTok.ctrl_border_width_px !== undefined ? Math.max(1, parseInt(styleTok.ctrl_border_width_px, 10)) : Math.max(1, borderWidthPx)
    readonly property string borderStyle: styleTok.border_style || "solid"
    readonly property string shadowMode: styleTok.shadow_mode || "soft"
    readonly property string gradientMode: styleTok.gradient_mode || "glass"
    readonly property string buttonShape: styleTok.button_shape || "pill"
    readonly property int animMs: styleTok.anim_ms !== undefined ? parseInt(styleTok.anim_ms, 10) : 180
    readonly property int spacingPx: styleTok.spacing_px !== undefined ? parseInt(styleTok.spacing_px, 10) : 8
    readonly property real fontScale: styleTok.font_scale !== undefined ? parseFloat(styleTok.font_scale) : 1.0
    readonly property bool isSharp: cardRadiusPx <= 4
    readonly property bool isHardShadow: shadowMode === "hard" || shadowMode === "brutal" || shadowMode === "pixel"
    readonly property bool isBevel: shadowMode === "bevel" || shadowMode === "retro_bevel"
    readonly property bool isNeon: shadowMode === "neon" || shadowMode === "crt"
    readonly property bool isDoubleFrame: borderStyle === "double"
    readonly property bool isMonoStyle: (styleTok.font_family || "").indexOf("monospace") >= 0

    readonly property color bgSolid: parseColorStr(styleTok.solid_bg || colMap["waybar_tint_hex"], Qt.color("#0d101c"))
    readonly property color sidebarBg: parseColorStr(styleTok.solid_alt || colMap["waybar_solid_alt_hex"], Qt.color("#121626"))
    readonly property color cardBg: styleTok.surface_alt ? parseColorStr(styleTok.surface_alt, Qt.color("#181d30")) : hexWithAlpha(colMap["waybar_surface"] || "#1a1f34", 0.90, Qt.color("#181d30"))
    readonly property color cardHover: styleTok.surface_hover ? parseColorStr(styleTok.surface_hover, Qt.rgba(1.0, 1.0, 1.0, 0.08)) : Qt.rgba(1.0, 1.0, 1.0, 0.08)
    readonly property color accent: parseColorStr(styleTok.accent || colMap["waybar_accent"], Qt.color("#8b7cff"))
    readonly property color accentAlt: parseColorStr(styleTok.accent_bright || colMap["waybar_accent2"], Qt.color("#55c7ff"))
    readonly property color onAccent: parseColorStr(styleTok.on_accent || colMap["waybar_on_accent"], Qt.color("#0d101c"))
    readonly property color textPrimary: parseColorStr(styleTok.text_primary || colMap["waybar_text"], Qt.color("#f3f4ff"))
    readonly property color textMuted: parseColorStr(styleTok.text_muted || colMap["waybar_text_muted"], Qt.color("#9ba7c4"))
    readonly property color borderSubtle: styleTok.border_color ? parseColorStr(styleTok.border_color, Qt.rgba(textPrimary.r, textPrimary.g, textPrimary.b, 0.12)) : Qt.rgba(textPrimary.r, textPrimary.g, textPrimary.b, 0.12)
    readonly property color borderActive: styleTok.border_active ? parseColorStr(styleTok.border_active, accent) : accent
    readonly property color green: Qt.color("#54d6a0")
    readonly property color red: Qt.color("#ff657a")
    readonly property color amber: Qt.color("#ffc76a")

    readonly property string fontUI: "JetBrainsMono Nerd Font"
    readonly property string fontBody: isMonoStyle ? "JetBrainsMono Nerd Font" : "Inter"

    Component.onCompleted: {
        refreshColors();
        refreshStyleTok();
    }
}
