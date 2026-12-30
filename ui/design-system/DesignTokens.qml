// DesignTokens.qml — Legacy alias wrapping Meridian Tokens singleton.
import QtQuick
import "." as DS

QtObject {
    readonly property string colorScheme: DS.Tokens.colorScheme
    readonly property string glassVariant: DS.Tokens.glassVariant
    readonly property bool isLight: DS.Tokens.isLight
    readonly property bool reducedMotion: DS.Tokens.reducedMotion
    readonly property color bgPrimary: DS.Tokens.bgCanvas
    readonly property color bgSurface: DS.Tokens.bgSurface
    readonly property color bgElevated: DS.Tokens.bgElevated
    readonly property color bgHover: DS.Tokens.bgHover
    readonly property color borderColor: DS.Tokens.borderColor
    readonly property color borderActive: DS.Tokens.borderActive
    readonly property color accent: DS.Tokens.accent
    readonly property color accentBright: DS.Tokens.accentBright
    readonly property color accentAlt: DS.Tokens.accentAlt
    readonly property color onAccent: DS.Tokens.onAccent
    readonly property color accentSoft: DS.Tokens.accentSoft
    readonly property color textPrimary: DS.Tokens.textPrimary
    readonly property color textSecondary: DS.Tokens.textSecondary
    readonly property color textMuted: DS.Tokens.textMuted
    readonly property color danger: DS.Tokens.danger
    readonly property color warning: DS.Tokens.warning
    readonly property color green: DS.Tokens.green
    readonly property int radiusCard: DS.Tokens.radiusPanel
    readonly property int radiusSub: DS.Tokens.radiusSub
    readonly property int animMs: DS.Tokens.animNavMs
    readonly property string fontSans: DS.Tokens.fontSans
    readonly property string fontMono: DS.Tokens.fontMono
}
