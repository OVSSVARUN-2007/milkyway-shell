// Theme.qml — Loads ~/.config/lock/config and ~/.config/lock/colors into reactive theme tokens (zero hard-coded colors in widgets).
import QtQuick
import Quickshell
import Quickshell.Io

QtObject {
    id: theme

    readonly property string lockDir: Quickshell.env("HOME") + "/.config/lock"
    readonly property string cacheDir: (Quickshell.env("XDG_CACHE_HOME") || (Quickshell.env("HOME") + "/.cache")) + "/lock"
    readonly property string shellCfgPath: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/waybar-shell/config.json"

    property var cfgMap: ({})
    property var colMap: ({})
    property bool use24hCfg: false

    property FileView configFile: FileView {
        path: theme.lockDir + "/config"
        blockLoading: true
        watchChanges: true
        onFileChanged: {
            reload();
            theme.cfgMap = theme.parseIni(configFile.text());
        }
    }

    property FileView colorsFile: FileView {
        path: theme.lockDir + "/colors"
        blockLoading: true
        watchChanges: true
        onFileChanged: {
            reload();
            theme.refreshColors();
        }
    }

    property FileView waybarColorsFile: FileView {
        path: theme.lockDir + "/colors-waybar"
        blockLoading: true
        watchChanges: true
        onFileChanged: {
            reload();
            theme.refreshColors();
        }
    }

    property FileView shellConfigFile: FileView {
        path: theme.shellCfgPath
        blockLoading: true
        watchChanges: true
        onFileChanged: {
            reload();
            theme.refreshShellCfg();
        }
    }

    function refreshShellCfg() {
        try {
            const raw = shellConfigFile.text();
            if (!raw) return;
            const parsed = JSON.parse(raw);
            if (parsed && parsed.clock && parsed.clock.format_24h !== undefined) {
                use24hCfg = !!parsed.clock.format_24h;
            }
        } catch (e) {}
    }

    function refreshColors() {
        const base = parseIni(colorsFile.text());
        const wb = parseIni(waybarColorsFile.text());
        const merged = {};
        for (const k in base) merged[k] = base[k];
        for (const k in wb) merged[k] = wb[k];
        colMap = merged;
    }

    function parseIni(raw) {
        const out = {};
        if (!raw) return out;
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
        return out;
    }

    function parseColorStr(raw, fallbackColor) {
        if (!raw) return fallbackColor;
        const s = raw.trim();
        if (s.startsWith("#")) return Qt.color(s);
        const m = s.match(/^rgba?\(\s*([0-9.]+)\s*,\s*([0-9.]+)\s*,\s*([0-9.]+)(?:\s*,\s*([0-9.]+))?\s*\)$/i);
        if (m) {
            const r = parseFloat(m[1]) / 255.0;
            const g = parseFloat(m[2]) / 255.0;
            const b = parseFloat(m[3]) / 255.0;
            const a = m[4] !== undefined ? parseFloat(m[4]) : 1.0;
            return Qt.rgba(r, g, b, a);
        }
        return fallbackColor;
    }

    function tok(key, fallbackKey) {
        const raw = colMap[key] !== undefined ? colMap[key] : (fallbackKey ? colMap[fallbackKey] : "");
        return parseColorStr(raw, Qt.rgba(0, 0, 0, 0));
    }

    Component.onCompleted: {
        cfgMap = parseIni(configFile.text());
        refreshColors();
        refreshShellCfg();
    }

    readonly property string envTheme: Quickshell.env("LOCK_PREVIEW_THEME") || ""
    readonly property string rawTheme: (envTheme || cfgMap["theme"] || "waybar").toLowerCase()
    readonly property string themeName: rawTheme === "blue" ? "blue" : (rawTheme === "purple" ? "purple" : "waybar")
    readonly property bool isBlue: themeName === "blue"
    readonly property bool isWaybar: themeName === "waybar"
    readonly property bool isPurple: !isBlue && !isMinimalSurface
    readonly property bool isMinimalSurface: isWaybar && (colMap["waybar_popup_style"] || "glass") === "minimal"
    readonly property string prefix: isBlue ? "blue_" : (isWaybar && colMap["waybar_accent"] !== undefined ? "waybar_" : "purple_")

    readonly property bool showMedia: (cfgMap["show_media"] || "true") === "true"
    readonly property bool showWeather: (cfgMap["show_weather"] || "true") === "true"
    readonly property bool showNotifications: (cfgMap["show_notifications"] || "true") === "true"
    readonly property bool showGreeting: (cfgMap["show_greeting"] || "true") === "true"
    readonly property bool notifPrivacy: (cfgMap["notif_privacy"] || "false") === "true"
    readonly property bool strictPrivacy: (cfgMap["strict_privacy"] || "false") === "true"
    readonly property bool muteMicOnLock: (cfgMap["mute_mic_on_lock"] || "false") === "true"
    readonly property bool fingerprintCfg: (cfgMap["fingerprint"] || "true") === "true"
    readonly property string clockStyle: {
        const s = (cfgMap["clock_style"] || "minimal").toLowerCase();
        return (s === "split" || s === "compact" || s === "ring") ? s : "minimal";
    }
    readonly property int cardRadiusPx: {
        const raw = colMap["waybar_card_radius"] || "";
        const m = raw.match(/(\d+)/);
        return m ? parseInt(m[1], 10) : (isBlue ? 12 : 18);
    }
    readonly property string blurLevel: {
        const b = (cfgMap["blur_level"] || "balanced").toLowerCase();
        return (b === "soft" || b === "deep") ? b : "balanced";
    }

    readonly property string bgPath: cacheDir + "/bg-" + themeName + ".png"

    readonly property string fontSans: "Inter"
    readonly property string fontDisplay: "Inter Display"
    readonly property string fontMono: "JetBrainsMono Nerd Font"

    // Reactive colors sourced from ~/.config/lock/colors + colors-waybar
    readonly property color accent: tok(prefix + "accent")
    readonly property color accent2: tok(prefix + "accent2", prefix + "accent_bright")
    readonly property color accentBright: tok(prefix + "accent_bright", prefix + "accent")
    readonly property color border: tok(prefix + "border")
    readonly property color borderTyping: tok(prefix + "border_typing")
    readonly property color glow: tok(prefix + "glow")
    readonly property color ringGlow: tok(prefix + "ring_glow")
    readonly property color bgTint: tok(prefix + "bg_tint")
    readonly property color bgStart: tok("blue_bg_start", prefix + "vignette")
    readonly property color bgEnd: tok("blue_bg_end", prefix + "vignette")
    readonly property color vignette: tok(prefix + "vignette")
    readonly property color text: tok(prefix + "text")
    readonly property color textDim: tok(prefix + "text_dim")
    readonly property color textMuted: tok(prefix + "text_muted")
    readonly property color surface: tok(prefix + "surface", "shared_surface")
    readonly property color panelBg: tok(prefix + "panel_bg", "shared_surface")
    readonly property color surfaceHover: tok(prefix + "surface_hover", "shared_surface_hover")
    readonly property color surfaceLight: tok(prefix + "surface_light", "shared_surface_light")
    readonly property color inputBg: tok(prefix + "input_bg", "shared_surface")
    readonly property color error: tok(prefix + "error", "shared_error")
    readonly property color success: tok(prefix + "success", "shared_success")
    readonly property color warning: tok(prefix + "warning", "shared_warning")
    readonly property color transparent: tok("shared_transparent")
    readonly property color onAccent: tok(prefix + "on_accent", "shared_pill_text_on_accent")

    // Scale helper relative to screen height H (base 1080 reference)
    function px(v, screenH) {
        return Math.round(v * (screenH / 1080.0));
    }
    function grid(mult, screenH) {
        return Math.max(4, Math.round(8.0 * mult * (screenH / 1080.0)));
    }
}
