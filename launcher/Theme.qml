// Theme.qml — Reactive theme tokens synced with ~/.config/lock/colors-waybar & shell surface mode.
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

    readonly property bool isMinimal: (colMap["waybar_popup_style"] || "glass") === "minimal"

    readonly property color solidHex: parseColorStr(colMap["waybar_tint_hex"], Qt.rgba(0.09, 0.09, 0.14, 1.0))
    readonly property color solidAltHex: parseColorStr(colMap["waybar_solid_alt_hex"], Qt.rgba(0.14, 0.15, 0.21, 1.0))

    readonly property color accent: parseColorStr(colMap["waybar_accent"], Qt.color("#89B4FA"))
    readonly property color accentAlt: parseColorStr(colMap["waybar_accent_bright"], Qt.color("#CBA6F7"))
    readonly property color onAccent: parseColorStr(colMap["waybar_on_accent"], Qt.color("#11111B"))

    readonly property color textPrimary: parseColorStr(colMap["waybar_text"], Qt.color("#CDD6F4"))
    readonly property color textSecondary: parseColorStr(colMap["waybar_text_dim"], Qt.color("#BAC2DE"))
    readonly property color textMuted: parseColorStr(colMap["waybar_text_muted"], Qt.color("#7F849C"))

    readonly property color danger: parseColorStr(colMap["waybar_error"], Qt.color("#F38BA8"))
    readonly property color success: parseColorStr(colMap["waybar_success"], Qt.color("#A6E3A1"))
    readonly property color warning: parseColorStr(colMap["waybar_warning"], Qt.color("#F9E2AF"))

    readonly property color bgWindow: isMinimal
        ? Qt.rgba(solidHex.r, solidHex.g, solidHex.b, 0.97)
        : Qt.rgba(solidHex.r, solidHex.g, solidHex.b, 0.86)

    readonly property color bgInput: isMinimal
        ? solidAltHex
        : Qt.rgba(solidAltHex.r, solidAltHex.g, solidAltHex.b, 0.78)

    readonly property color bgCard: Qt.rgba(1, 1, 1, 0.045)
    readonly property color bgElevated: Qt.rgba(accent.r, accent.g, accent.b, 0.16)
    readonly property color bgHover: Qt.rgba(1, 1, 1, 0.075)
    readonly property color borderSubtle: Qt.rgba(1, 1, 1, 0.10)
    readonly property color borderAccent: Qt.rgba(accent.r, accent.g, accent.b, 0.45)

    readonly property color trackBg: Qt.rgba(1, 1, 1, 0.07)
    readonly property color backdropDim: Qt.rgba(0.03, 0.03, 0.06, 0.42)

    Component.onCompleted: refreshColors()
}
