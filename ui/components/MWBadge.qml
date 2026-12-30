// MWBadge.qml — Rectangular architectural telemetry tag (chamfered 3px radius).
import QtQuick
import "../design-system" as DS

Rectangle {
    id: badge
    property string text: ""
    property string tone: "neutral" // neutral | accent | success | warning | error
    property bool monospace: false

    readonly property color fgColor: {
        if (tone === "accent") return DS.Tokens.accent;
        if (tone === "success") return DS.Tokens.success;
        if (tone === "warning") return DS.Tokens.warning;
        if (tone === "error") return DS.Tokens.danger;
        return DS.Tokens.textSecondary;
    }

    implicitHeight: 20
    implicitWidth: lbl.implicitWidth + 12
    radius: DS.Tokens.radiusTrack
    color: {
        if (tone === "accent") return DS.Tokens.accentSoft;
        if (tone === "error") return DS.Tokens.dangerSoft;
        return DS.Tokens.bgControl;
    }
    border.width: DS.Tokens.borderWidth
    border.color: tone === "accent" ? DS.Tokens.borderActive : (tone === "error" ? DS.Tokens.danger : DS.Tokens.borderHairline)

    Text {
        id: lbl
        anchors.centerIn: parent
        text: badge.text
        font.family: badge.monospace ? DS.Tokens.fontMono : DS.Tokens.fontSans
        font.pixelSize: 10
        font.weight: Font.Bold
        color: badge.fgColor
    }
}
