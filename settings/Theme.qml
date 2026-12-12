// Theme.qml — Reactive color & typography tokens for Milkyway Settings Window.
import QtQuick
import Quickshell
import Quickshell.Io

QtObject {
    id: theme

    readonly property string lockDir: Quickshell.env("HOME") + "/.config/lock"
    property var colMap: ({})

    property FileView waybarColorsFile: FileView {
        path: theme.lockDir + "/colors-waybar"
        blockLoading: true
        watchChanges: true
        onFileChanged: {
            reload();
            theme.refreshColors();
        }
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

    readonly property color bgSolid: parseColorStr(colMap["waybar_bg"], Qt.color("#0d101c"))
    readonly property color sidebarBg: parseColorStr(colMap["waybar_bg_alt"], Qt.color("#121626"))
    readonly property color cardBg: hexWithAlpha(colMap["waybar_surface"] || "#1a1f34", 0.90, Qt.color("#181d30"))
    readonly property color cardHover: Qt.rgba(1.0, 1.0, 1.0, 0.08)
    readonly property color accent: parseColorStr(colMap["waybar_accent"], Qt.color("#8b7cff"))
    readonly property color accentAlt: parseColorStr(colMap["waybar_accent_alt"], Qt.color("#55c7ff"))
    readonly property color onAccent: parseColorStr(colMap["waybar_on_accent"], Qt.color("#0d101c"))
    readonly property color textPrimary: parseColorStr(colMap["waybar_fg"], Qt.color("#f3f4ff"))
    readonly property color textMuted: parseColorStr(colMap["waybar_muted"], Qt.color("#9ba7c4"))
    readonly property color borderSubtle: Qt.rgba(textPrimary.r, textPrimary.g, textPrimary.b, 0.10)
    readonly property color green: Qt.color("#54d6a0")
    readonly property color red: Qt.color("#ff657a")
    readonly property color amber: Qt.color("#ffc76a")

    readonly property string fontUI: "JetBrainsMono Nerd Font"
    readonly property string fontBody: "Inter"

    Component.onCompleted: refreshColors()
}
