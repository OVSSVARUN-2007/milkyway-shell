// Theme.qml — Milkyway Meridian Design System facade for Settings Studio.
import QtQuick
import "design-system" as DS

QtObject {
    id: theme

    readonly property string uiStyleId: DS.Tokens.glassVariant
    readonly property string uiStyleName: "Milkyway Meridian"
    readonly property int cardRadiusPx: DS.Tokens.radiusCard
    readonly property int subRadiusPx: DS.Tokens.radiusSub
    readonly property int pillRadiusPx: DS.Tokens.radiusControl
    readonly property int animMs: DS.Tokens.animNavMs
    readonly property real fontScale: DS.Tokens.fontScale

    readonly property color bgSolid: DS.Tokens.bgCanvas
    readonly property color sidebarBg: DS.Tokens.bgSunken
    readonly property color cardBg: DS.Tokens.bgElevated
    readonly property color cardHover: DS.Tokens.bgHover
    readonly property color controlBg: DS.Tokens.bgControl
    readonly property color accent: DS.Tokens.accent
    readonly property color accentAlt: DS.Tokens.accentBright
    readonly property color accentSoft: DS.Tokens.accentSoft
    readonly property color onAccent: DS.Tokens.onAccent
    readonly property color textPrimary: DS.Tokens.textPrimary
    readonly property color textSecondary: DS.Tokens.textSecondary
    readonly property color textMuted: DS.Tokens.textMuted
    readonly property color borderSubtle: DS.Tokens.borderHairline
    readonly property color borderActive: DS.Tokens.borderActive
    readonly property color divider: DS.Tokens.borderHairline
    readonly property color green: DS.Tokens.success
    readonly property color red: DS.Tokens.danger
    readonly property color danger: DS.Tokens.danger
    readonly property color amber: DS.Tokens.warning

    readonly property string fontUI: DS.Tokens.fontMono
    readonly property string fontBody: DS.Tokens.fontSans
}
