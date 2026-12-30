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
    property var styleTok: ({})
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
            const parsed = JSON.parse(raw);
            if (parsed && typeof parsed === "object") styleTok = parsed;
        } catch (e) {}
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
        refreshStyleTok();
    }

    readonly property string envTheme: Quickshell.env("LOCK_PREVIEW_THEME") || ""
    readonly property string rawTheme: (envTheme || cfgMap["theme"] || "waybar").toLowerCase()
    readonly property string themeName: rawTheme === "blue" ? "blue" : (rawTheme === "purple" ? "purple" : "waybar")
    readonly property bool isBlue: themeName === "blue"
    readonly property bool isWaybar: themeName === "waybar"
    readonly property string uiStyleId: isWaybar && styleTok.id ? String(styleTok.id) : (colMap["waybar_popup_style"] || "glass")
    readonly property bool isMinimalSurface: isWaybar && ((styleTok.blur_mode === "off") || (colMap["waybar_popup_style"] || "glass") === "minimal")
    readonly property bool isPurple: !isBlue && !isMinimalSurface && (styleTok.glow_intensity === undefined || styleTok.glow_intensity > 0.05)
    readonly property string prefix: isBlue ? "blue_" : (isWaybar && colMap["waybar_accent"] !== undefined ? "waybar_" : "purple_")

    readonly property bool showMedia: (cfgMap["show_media"] || "true") === "true"
    readonly property bool showWeather: (cfgMap["show_weather"] || "true") === "true"
    readonly property bool showNotifications: (cfgMap["show_notifications"] || "true") === "true"
    readonly property bool showGreeting: (cfgMap["show_greeting"] || "true") === "true"
    readonly property bool notifPrivacy: (cfgMap["notif_privacy"] || "false") === "true"
    readonly property bool strictPrivacy: (cfgMap["strict_privacy"] || "false") === "true"
    readonly property bool muteMicOnLock: (cfgMap["mute_mic_on_lock"] || "false") === "true"
    readonly property bool fingerprintCfg: (cfgMap["fingerprint"] || "false") === "true"
    readonly property bool fido2Cfg: (cfgMap["fido2"] || "true") === "true"
    readonly property string authMethodsCfg: (cfgMap["auth_methods"] || "password,fingerprint,fido2").toLowerCase()
    readonly property string fprintPamService: cfgMap["fprint_pam_service"] || "hyprlock-fprint"
    readonly property string u2fPamService: cfgMap["u2f_pam_service"] || "hyprlock-u2f"
    readonly property int graceWarningSeconds: Math.max(0, parseInt(cfgMap["grace_warning_seconds"] || "12", 10) || 0)
    readonly property int autoClearSeconds: Math.max(3, parseInt(cfgMap["auto_clear_seconds"] || "15", 10) || 15)
    readonly property bool retryCooldownEnabled: (cfgMap["retry_cooldown"] || "true") === "true"
    readonly property bool postUnlockSummary: (cfgMap["post_unlock_summary"] || "true") === "true"
    readonly property int auditRetentionDays: Math.max(1, parseInt(cfgMap["audit_retention_days"] || "30", 10) || 30)
    readonly property string clockStyle: {
        const s = (cfgMap["clock_style"] || "minimal").toLowerCase();
        return (s === "split" || s === "compact" || s === "ring") ? s : "minimal";
    }
    readonly property int cardRadiusPx: {
        if (isWaybar && styleTok.radius_px !== undefined) return parseInt(styleTok.radius_px, 10);
        const raw = colMap["waybar_card_radius"] || "";
        const m = raw.match(/(\d+)/);
        return m ? parseInt(m[1], 10) : (isBlue ? 12 : 18);
    }
    readonly property int borderWidthPx: (isWaybar && styleTok.border_width_px !== undefined) ? Math.max(0, parseInt(styleTok.border_width_px, 10)) : 1
    readonly property string blurLevel: {
        const b = (cfgMap["blur_level"] || "sharp").toLowerCase();
        return (b === "soft" || b === "balanced" || b === "deep") ? b : "sharp";
    }

    readonly property string bgPath: cacheDir + "/bg-" + themeName + ".png"

    readonly property string fontSans: "Inter"
    readonly property string fontDisplay: "Inter Display"
    readonly property string fontMono: "JetBrainsMono Nerd Font"

    // Reactive colors sourced from ~/.config/lock/colors + colors-waybar + style-tokens.json
    readonly property color accent: (isWaybar && styleTok.accent) ? parseColorStr(styleTok.accent, tok(prefix + "accent")) : tok(prefix + "accent")
    readonly property color accent2: (isWaybar && styleTok.accent_bright) ? parseColorStr(styleTok.accent_bright, tok(prefix + "accent2", prefix + "accent_bright")) : tok(prefix + "accent2", prefix + "accent_bright")
    readonly property color accentBright: (isWaybar && styleTok.accent_bright) ? parseColorStr(styleTok.accent_bright, tok(prefix + "accent_bright", prefix + "accent")) : tok(prefix + "accent_bright", prefix + "accent")
    readonly property color border: (isWaybar && styleTok.border_color) ? parseColorStr(styleTok.border_color, tok(prefix + "border")) : tok(prefix + "border")
    readonly property color borderTyping: (isWaybar && styleTok.border_active) ? parseColorStr(styleTok.border_active, tok(prefix + "border_typing")) : tok(prefix + "border_typing")
    readonly property color glow: (isWaybar && styleTok.accent_glow) ? parseColorStr(styleTok.accent_glow, tok(prefix + "glow")) : tok(prefix + "glow")
    readonly property color ringGlow: tok(prefix + "ring_glow")
    readonly property color bgTint: tok(prefix + "bg_tint")
    readonly property color bgStart: tok("blue_bg_start", prefix + "vignette")
    readonly property color bgEnd: tok("blue_bg_end", prefix + "vignette")
    readonly property color vignette: tok(prefix + "vignette")
    readonly property color text: (isWaybar && styleTok.text_primary) ? parseColorStr(styleTok.text_primary, tok(prefix + "text")) : tok(prefix + "text")
    readonly property color textDim: (isWaybar && styleTok.text_secondary) ? parseColorStr(styleTok.text_secondary, tok(prefix + "text_dim")) : tok(prefix + "text_dim")
    readonly property color textMuted: (isWaybar && styleTok.text_muted) ? parseColorStr(styleTok.text_muted, tok(prefix + "text_muted")) : tok(prefix + "text_muted")
    readonly property color surface: (isWaybar && styleTok.surface_alt) ? parseColorStr(styleTok.surface_alt, tok(prefix + "surface", "shared_surface")) : tok(prefix + "surface", "shared_surface")
    readonly property color panelBg: (isWaybar && styleTok.surface_bg) ? parseColorStr(styleTok.surface_bg, tok(prefix + "panel_bg", "shared_surface")) : tok(prefix + "panel_bg", "shared_surface")
    readonly property color surfaceHover: (isWaybar && styleTok.surface_hover) ? parseColorStr(styleTok.surface_hover, tok(prefix + "surface_hover", "shared_surface_hover")) : tok(prefix + "surface_hover", "shared_surface_hover")
    readonly property color surfaceLight: tok(prefix + "surface_light", "shared_surface_light")
    readonly property color inputBg: tok(prefix + "input_bg", "shared_surface")
    readonly property color error: tok(prefix + "error", "shared_error")
    readonly property color success: tok(prefix + "success", "shared_success")
    readonly property color warning: tok(prefix + "warning", "shared_warning")
    readonly property color transparent: tok("shared_transparent")
    readonly property color onAccent: (isWaybar && styleTok.on_accent) ? parseColorStr(styleTok.on_accent, tok(prefix + "on_accent", "shared_pill_text_on_accent")) : tok(prefix + "on_accent", "shared_pill_text_on_accent")

    // Scale helper relative to screen height H (base 1080 reference)
    function px(v, screenH) {
        return Math.round(v * (screenH / 1080.0));
    }
    function grid(mult, screenH) {
        return Math.max(4, Math.round(8.0 * mult * (screenH / 1080.0)));
    }
}
