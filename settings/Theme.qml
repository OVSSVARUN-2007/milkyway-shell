// Theme.qml — Reactive, clean GNOME/macOS-style surface tokens synced with active palette & style.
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

    readonly property string uiStyleId: styleTok.id || colMap["waybar_popup_style"] || "minimal"
    readonly property string uiStyleName: styleTok.name || "Normal Minimal"
    readonly property int cardRadiusPx: styleTok.radius_px !== undefined ? Math.max(8, Math.min(18, parseInt(styleTok.radius_px, 10))) : 12
    readonly property int subRadiusPx: Math.max(6, cardRadiusPx - 3)
    readonly property int pillRadiusPx: 8
    readonly property int animMs: styleTok.anim_ms !== undefined ? Math.min(220, parseInt(styleTok.anim_ms, 10)) : 150
    readonly property real fontScale: styleTok.font_scale !== undefined ? parseFloat(styleTok.font_scale) : 1.0

    readonly property color bgSolid: parseColorStr(styleTok.solid_bg || colMap["waybar_tint_hex"], Qt.color("#11131e"))
    readonly property color sidebarBg: parseColorStr(styleTok.solid_alt || colMap["waybar_solid_alt_hex"], Qt.color("#161927"))
    readonly property color cardBg: styleTok.surface_alt ? parseColorStr(styleTok.surface_alt, Qt.color("#1b1f31")) : hexWithAlpha(colMap["waybar_surface"] || "#1b1f31", 0.96, Qt.color("#1b1f31"))
    readonly property color cardHover: styleTok.surface_hover ? parseColorStr(styleTok.surface_hover, Qt.color("#252a40")) : Qt.color("#252a40")
    readonly property color controlBg: Qt.rgba(textPrimary.r, textPrimary.g, textPrimary.b, 0.06)
    readonly property color accent: parseColorStr(styleTok.accent || colMap["waybar_accent"], Qt.color("#89b4fa"))
    readonly property color accentAlt: parseColorStr(styleTok.accent_bright || colMap["waybar_accent2"], Qt.color("#f5c2e7"))
    readonly property color accentSoft: Qt.rgba(accent.r, accent.g, accent.b, 0.16)
    readonly property color onAccent: parseColorStr(styleTok.on_accent || colMap["waybar_on_accent"], Qt.color("#11111b"))
    readonly property color textPrimary: parseColorStr(styleTok.text_primary || colMap["waybar_text"], Qt.color("#cdd6f4"))
    readonly property color textSecondary: parseColorStr(styleTok.text_secondary || colMap["waybar_text_dim"], Qt.color("#bac2de"))
    readonly property color textMuted: parseColorStr(styleTok.text_muted || colMap["waybar_text_muted"], Qt.color("#7f849c"))
    readonly property color borderSubtle: Qt.rgba(textPrimary.r, textPrimary.g, textPrimary.b, 0.10)
    readonly property color borderActive: styleTok.border_active ? parseColorStr(styleTok.border_active, accent) : accent
    readonly property color divider: Qt.rgba(textPrimary.r, textPrimary.g, textPrimary.b, 0.07)
    readonly property color green: Qt.color("#a6e3a1")
    readonly property color red: Qt.color("#f38ba8")
    readonly property color amber: Qt.color("#f9e2af")

    readonly property string fontUI: "JetBrainsMono Nerd Font"
    readonly property string fontBody: "Inter"

    Component.onCompleted: {
        refreshColors();
        refreshStyleTok();
    }
}
