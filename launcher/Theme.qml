// Theme.qml — Reactive theme tokens synced with ~/.config/lock/colors-waybar & ~/.config/lock/style-tokens.json (28 UI styles).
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

    readonly property string uiStyleId: styleTok.id || colMap["waybar_popup_style"] || "glass"
    readonly property bool isMinimal: (styleTok.blur_mode === "off") || ((colMap["waybar_popup_style"] || "glass") === "minimal")
    readonly property int cardRadiusPx: styleTok.radius_px !== undefined ? parseInt(styleTok.radius_px, 10) : 20
    readonly property int subRadiusPx: styleTok.sub_radius_px !== undefined ? parseInt(styleTok.sub_radius_px, 10) : Math.max(0, cardRadiusPx - 4)
    readonly property int pillRadiusPx: styleTok.pill_radius_px !== undefined ? Math.min(24, parseInt(styleTok.pill_radius_px, 10)) : 10
    readonly property int borderWidthPx: styleTok.border_width_px !== undefined ? Math.max(0, parseInt(styleTok.border_width_px, 10)) : 1
    readonly property int ctrlBorderPx: styleTok.ctrl_border_width_px !== undefined ? Math.max(1, parseInt(styleTok.ctrl_border_width_px, 10)) : Math.max(1, borderWidthPx)
    readonly property string shadowMode: styleTok.shadow_mode || "soft"
    readonly property int animMs: styleTok.anim_ms !== undefined ? parseInt(styleTok.anim_ms, 10) : 160
    readonly property bool isHardShadow: shadowMode === "hard" || shadowMode === "brutal" || shadowMode === "pixel"
    readonly property bool isMonoStyle: (styleTok.font_family || "").indexOf("monospace") >= 0
    readonly property string fontBody: isMonoStyle ? "JetBrainsMono Nerd Font" : "Inter"

    readonly property color solidHex: parseColorStr(styleTok.solid_bg || colMap["waybar_tint_hex"], Qt.rgba(0.09, 0.09, 0.14, 1.0))
    readonly property color solidAltHex: parseColorStr(styleTok.solid_alt || colMap["waybar_solid_alt_hex"], Qt.rgba(0.14, 0.15, 0.21, 1.0))

    readonly property color accent: parseColorStr(styleTok.accent || colMap["waybar_accent"], Qt.color("#89B4FA"))
    readonly property color accentAlt: parseColorStr(styleTok.accent_bright || colMap["waybar_accent_bright"], Qt.color("#CBA6F7"))
    readonly property color onAccent: parseColorStr(styleTok.on_accent || colMap["waybar_on_accent"], Qt.color("#11111B"))

    readonly property color textPrimary: parseColorStr(styleTok.text_primary || colMap["waybar_text"], Qt.color("#CDD6F4"))
    readonly property color textSecondary: parseColorStr(styleTok.text_secondary || colMap["waybar_text_dim"], Qt.color("#BAC2DE"))
    readonly property color textMuted: parseColorStr(styleTok.text_muted || colMap["waybar_text_muted"], Qt.color("#7F849C"))

    readonly property color danger: parseColorStr(colMap["waybar_error"], Qt.color("#F38BA8"))
    readonly property color success: parseColorStr(colMap["waybar_success"], Qt.color("#A6E3A1"))
    readonly property color warning: parseColorStr(colMap["waybar_warning"], Qt.color("#F9E2AF"))

    readonly property color bgWindow: styleTok.surface_bg
        ? parseColorStr(styleTok.surface_bg, Qt.rgba(solidHex.r, solidHex.g, solidHex.b, 0.90))
        : (isMinimal ? Qt.rgba(solidHex.r, solidHex.g, solidHex.b, 0.97) : Qt.rgba(solidHex.r, solidHex.g, solidHex.b, 0.86))

    readonly property color bgInput: styleTok.surface_alt
        ? parseColorStr(styleTok.surface_alt, solidAltHex)
        : (isMinimal ? solidAltHex : Qt.rgba(solidAltHex.r, solidAltHex.g, solidAltHex.b, 0.78))

    readonly property color bgCard: Qt.rgba(1, 1, 1, 0.045)
    readonly property color bgElevated: Qt.rgba(accent.r, accent.g, accent.b, 0.16)
    readonly property color bgHover: Qt.rgba(1, 1, 1, 0.075)
    readonly property color borderSubtle: styleTok.border_color ? parseColorStr(styleTok.border_color, Qt.rgba(1, 1, 1, 0.10)) : Qt.rgba(1, 1, 1, 0.10)
    readonly property color borderAccent: styleTok.border_active ? parseColorStr(styleTok.border_active, Qt.rgba(accent.r, accent.g, accent.b, 0.45)) : Qt.rgba(accent.r, accent.g, accent.b, 0.45)

    readonly property color trackBg: Qt.rgba(1, 1, 1, 0.07)
    readonly property color backdropDim: Qt.rgba(0.03, 0.03, 0.06, 0.42)

    Component.onCompleted: {
        refreshColors();
        refreshStyleTok();
    }
}
