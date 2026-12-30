pragma Singleton
// Tokens.qml — Meridian v8.0.1 centralized design token singleton.
import QtQuick
import Quickshell
import Quickshell.Io

QtObject {
    id: ds

    readonly property string cacheFile: (Quickshell.env("XDG_CACHE_HOME") || (Quickshell.env("HOME") + "/.cache")) + "/waybar-shell/design-tokens.json"
    readonly property string fallbackFile: Quickshell.env("HOME") + "/.config/lock/style-tokens.json"
    property var tok: ({})

    property FileView tokensView: FileView {
        path: ds.cacheFile
        blockLoading: true
        watchChanges: true
        onFileChanged: { reload(); ds.refresh(); }
    }

    property FileView fallbackView: FileView {
        path: ds.fallbackFile
        blockLoading: true
        watchChanges: true
        onFileChanged: { reload(); ds.refresh(); }
    }

    function parseCol(val, fallback) {
        if (val === undefined || val === null || val === "") return fallback;
        const s = String(val).trim();
        if (s.startsWith("#")) return Qt.color(s);
        const m = /^rgba?\(\s*([\d.]+)\s*,\s*([\d.]+)\s*,\s*([\d.]+)\s*(?:,\s*([\d.]+)\s*)?\)$/i.exec(s);
        if (m) {
            const r = Math.min(255, Math.max(0, parseFloat(m[1]))) / 255.0;
            const g = Math.min(255, Math.max(0, parseFloat(m[2]))) / 255.0;
            const b = Math.min(255, Math.max(0, parseFloat(m[3]))) / 255.0;
            const a = m[4] !== undefined ? Math.min(1.0, Math.max(0.0, parseFloat(m[4]))) : 1.0;
            return Qt.rgba(r, g, b, a);
        }
        return fallback;
    }

    function refresh() {
        let raw = "";
        try { raw = tokensView.text(); } catch (e) {}
        if (!raw) { try { raw = fallbackView.text(); } catch (e) {} }
        if (!raw) return;
        try {
            const parsed = JSON.parse(raw);
            if (parsed && typeof parsed === "object") tok = parsed;
        } catch (e) {}
    }

    Component.onCompleted: refresh()

    readonly property string colorScheme: tok.color_scheme || "dark"
    readonly property string glassVariant: tok.glass_variant || "minimal"
    readonly property bool isLight: colorScheme === "light"
    readonly property bool reducedMotion: !!tok.reduced_motion

    // Meridian Tonal Surface Scale (Carbon Ink Dark / Porcelain Light)
    readonly property color bgCanvas: parseCol(tok.bg_canvas || tok.solid_bg, isLight ? Qt.color("#f3f4f6") : Qt.color("#111317"))
    readonly property color bgPrimary: bgCanvas
    readonly property color bgSurface: parseCol(tok.bg_surface || tok.surface_bg, isLight ? Qt.color("#ffffff") : Qt.color("#14171c"))
    readonly property color bgElevated: parseCol(tok.bg_elevated || tok.solid_alt, isLight ? Qt.color("#ffffff") : Qt.color("#1a1e25"))
    readonly property color bgSunken: parseCol(tok.bg_sunken, isLight ? Qt.color("#e8eaee") : Qt.color("#0b0d10"))
    readonly property color bgControl: parseCol(tok.bg_control, isLight ? Qt.color("#e5e8ee") : Qt.color("#20252e"))
    readonly property color bgHover: parseCol(tok.bg_hover || tok.solid_hover, isLight ? Qt.color("#dde1e8") : Qt.color("#252a35"))
    readonly property color bgPressed: parseCol(tok.bg_pressed, isLight ? Qt.color("#d0d5df") : Qt.color("#2d3340"))
    readonly property color bgSelected: parseCol(tok.bg_selected, accentSoft)

    // Hairline borders & active rims
    readonly property color borderHairline: parseCol(tok.border_hairline, isLight ? Qt.rgba(0.07, 0.08, 0.10, 0.12) : Qt.rgba(1, 1, 1, 0.10))
    readonly property color borderColor: parseCol(tok.border_color, borderHairline)
    readonly property color borderActive: parseCol(tok.border_active, accent)
    readonly property color borderFocus: accent

    // Mineral Teal & Copper Semantic Accents
    readonly property color accent: parseCol(tok.accent, isLight ? Qt.color("#0d9488") : Qt.color("#2dd4bf"))
    readonly property color accentAlt: parseCol(tok.accent_alt, Qt.color("#e5a95c"))
    readonly property color accentBright: parseCol(tok.accent_bright, isLight ? Qt.color("#0f766e") : Qt.color("#5eead4"))
    readonly property color onAccent: parseCol(tok.on_accent, isLight ? Qt.color("#ffffff") : Qt.color("#091012"))
    readonly property color accentSoft: parseCol(tok.accent_soft, isLight ? Qt.rgba(0.05, 0.58, 0.53, 0.15) : Qt.rgba(0.18, 0.83, 0.75, 0.16))

    readonly property color textPrimary: parseCol(tok.text_primary, isLight ? Qt.color("#111317") : Qt.color("#edf1f7"))
    readonly property color textSecondary: parseCol(tok.text_secondary, isLight ? Qt.color("#3f4654") : Qt.color("#b7c1d1"))
    readonly property color textMuted: parseCol(tok.text_muted, isLight ? Qt.color("#646d7e") : Qt.color("#758096"))
    readonly property color danger: parseCol(tok.danger, Qt.color("#f87171"))
    readonly property color dangerSoft: parseCol(tok.danger_soft, Qt.rgba(0.97, 0.44, 0.44, 0.18))
    readonly property color warning: parseCol(tok.warning, Qt.color("#e5a95c"))
    readonly property color green: parseCol(tok.green, Qt.color("#4ade80"))
    readonly property color success: green

    readonly property real disabledOpacity: 0.45
    readonly property int borderWidth: tok.border_width_px !== undefined ? Math.max(1, tok.border_width_px) : 1

    // Sharp Chamfered Architectural Geometry
    readonly property int radiusPanel: tok.radius_px !== undefined ? tok.radius_px : 10
    readonly property int radiusCard: Math.max(6, radiusPanel - 2)
    readonly property int radiusSub: 6
    readonly property int radiusControl: 4
    readonly property int radiusTrack: 3

    readonly property int spaceXs: 4
    readonly property int spaceSm: 8
    readonly property int spaceMd: 12
    readonly property int spaceLg: 16

    readonly property real fontScale: tok.font_scale !== undefined ? tok.font_scale : 1.0
    readonly property real iconScale: tok.icon_scale !== undefined ? tok.icon_scale : 1.0
    readonly property string fontSans: "Inter"
    readonly property string fontMono: "JetBrainsMono Nerd Font"

    readonly property int typeXs: Math.round(11 * fontScale)
    readonly property int typeSm: Math.round(12.5 * fontScale)
    readonly property int typeMd: Math.round(14 * fontScale)
    readonly property int typeLg: Math.round(17 * fontScale)
    readonly property int typeXl: Math.round(22 * fontScale)

    readonly property int iconXs: Math.round(13 * iconScale)
    readonly property int iconSm: Math.round(15 * iconScale)
    readonly property int iconMd: Math.round(18 * iconScale)
    readonly property int iconLg: Math.round(22 * iconScale)

    readonly property int animFastMs: reducedMotion ? 0 : 95
    readonly property int animHoverMs: reducedMotion ? 0 : 110
    readonly property int animNavMs: reducedMotion ? 0 : 135
    readonly property int animOpenMs: reducedMotion ? 0 : 150
    readonly property int animCloseMs: reducedMotion ? 0 : 110

    readonly property int barRowHeight: 36
    readonly property int panelWidthCc: 520
    readonly property int osdWidth: 320
    readonly property int osdHeight: 52
}
