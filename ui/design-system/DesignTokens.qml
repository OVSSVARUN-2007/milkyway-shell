// DesignTokens.qml — Shared v8 Design System tokens consumed across Quickshell Control Center,
// Notifications, Media Pill, Settings Studio, Launcher, and Lockscreen.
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
        onFileChanged: {
            reload();
            ds.refresh();
        }
    }

    function refresh() {
        try {
            const raw = tokensView.text();
            if (!raw) return;
            const parsed = JSON.parse(raw);
            if (parsed && typeof parsed === "object") tok = parsed;
        } catch (e) {}
    }

    Component.onCompleted: refresh()

    readonly property string colorScheme: tok.color_scheme || "dark"
    readonly property string glassVariant: tok.glass_variant || "minimal"
    readonly property bool isLight: colorScheme === "light"
    readonly property bool isGlass: glassVariant === "clear" || glassVariant === "tinted"
    readonly property bool reducedMotion: !!tok.reduced_motion

    // Surface & Text Colors
    readonly property color bgPrimary: tok.solid_bg || (isLight ? "#f4f6fb" : "#141624")
    readonly property color bgSurface: tok.surface_bg || bgPrimary
    readonly property color bgElevated: tok.solid_alt || (isLight ? "#e7ebf4" : "#1e2030")
    readonly property color bgHover: tok.solid_hover || (isLight ? "#dce2ef" : "#2b2e44")
    readonly property color borderColor: tok.border_color || (isLight ? "rgba(22, 25, 37, 0.14)" : "rgba(137, 180, 250, 0.24)")
    readonly property color borderActive: tok.border_active || accent

    readonly property color accent: tok.accent || "#89b4fa"
    readonly property color accentBright: tok.accent_bright || "#f5c2e7"
    readonly property color accentAlt: tok.accent_alt || "#cba6f7"
    readonly property color onAccent: tok.on_accent || "#101114"
    readonly property color accentSoft: tok.accent_soft || "rgba(137, 180, 250, 0.22)"

    readonly property color textPrimary: tok.text_primary || (isLight ? "#161925" : "#cdd6f4")
    readonly property color textSecondary: tok.text_secondary || (isLight ? "#3a4158" : "#bac2de")
    readonly property color textMuted: tok.text_muted || (isLight ? "#636b84" : "#7f849c")
    readonly property color danger: tok.danger || "#f38ba8"
    readonly property color warning: tok.warning || "#f9e2af"
    readonly property color green: tok.green || "#a6e3a1"

    // Geometry, Spacing & Typography Scales
    readonly property int radiusCard: tok.radius_px !== undefined ? tok.radius_px : 12
    readonly property int radiusSub: tok.sub_radius_px !== undefined ? tok.sub_radius_px : 9
    readonly property int radiusPill: tok.pill_radius_px !== undefined ? tok.pill_radius_px : 10
    readonly property int borderWidth: tok.border_width_px !== undefined ? tok.border_width_px : 1
    readonly property real surfaceOpacity: tok.surface_opacity !== undefined ? tok.surface_opacity : 1.0

    readonly property int spaceXs: tok.space_xs || 4
    readonly property int spaceSm: tok.space_sm || 8
    readonly property int spaceMd: tok.space_md || 12
    readonly property int spaceLg: tok.space_lg || 16
    readonly property int spaceXl: tok.space_xl || 24

    readonly property real fontScale: tok.font_scale || 1.0
    readonly property real iconScale: tok.icon_scale || 1.0
    readonly property real typeXs: tok.type_xs || 10.5
    readonly property real typeSm: tok.type_sm || 12.0
    readonly property real typeMd: tok.type_md || 13.5
    readonly property real typeLg: tok.type_lg || 16.0
    readonly property real typeTitle: tok.type_title || 20.0

    readonly property string fontSans: "Inter"
    readonly property string fontMono: "JetBrainsMono Nerd Font"

    // Explicit Latency Targets (respects reducedMotion)
    readonly property int animHoverMs: reducedMotion ? 0 : (tok.anim_hover_ms !== undefined ? tok.anim_hover_ms : 120)
    readonly property int animOpenMs: reducedMotion ? 0 : (tok.anim_open_ms !== undefined ? tok.anim_open_ms : 180)
    readonly property int animCloseMs: reducedMotion ? 0 : (tok.anim_close_ms !== undefined ? tok.anim_close_ms : 140)
}
