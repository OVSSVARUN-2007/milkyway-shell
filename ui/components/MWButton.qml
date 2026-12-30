// MWButton.qml — Chamfered Meridian tactical hardware key with accessible focus ring.
import QtQuick
import "../design-system" as DS

FocusScope {
    id: btn
    property string text: ""
    property string iconGlyph: ""
    property string variant: "secondary" // primary | secondary | danger | ghost
    property bool selected: false
    property bool disabled: false
    property bool errorState: false
    property int heightPx: 30
    property int horizontalPad: 10
    signal clicked()

    implicitHeight: heightPx
    implicitWidth: Math.max(heightPx, row.implicitWidth + horizontalPad * 2)
    opacity: disabled ? DS.Tokens.disabledOpacity : 1.0
    activeFocusOnTab: !disabled

    Keys.onReturnPressed: if (!disabled) clicked()
    Keys.onSpacePressed: if (!disabled) clicked()

    Rectangle {
        anchors.fill: parent
        radius: DS.Tokens.radiusControl
        color: {
            if (btn.disabled) return DS.Tokens.bgControl;
            if (btn.errorState || btn.variant === "danger") return ma.pressed ? DS.Tokens.danger : (ma.containsMouse ? DS.Tokens.dangerSoft : DS.Tokens.bgControl);
            if (btn.variant === "primary" || btn.selected) return ma.pressed ? DS.Tokens.accentBright : DS.Tokens.accent;
            if (btn.variant === "ghost") return ma.pressed ? DS.Tokens.bgPressed : (ma.containsMouse ? DS.Tokens.bgHover : "transparent");
            return ma.pressed ? DS.Tokens.bgPressed : (ma.containsMouse ? DS.Tokens.bgHover : DS.Tokens.bgControl);
        }
        border.width: btn.activeFocus ? 2 : (btn.variant === "ghost" && !ma.containsMouse ? 0 : DS.Tokens.borderWidth)
        border.color: btn.activeFocus ? DS.Tokens.borderFocus : ((btn.errorState || btn.variant === "danger") ? DS.Tokens.danger : (btn.selected || btn.variant === "primary" ? DS.Tokens.accent : DS.Tokens.borderHairline))

        Behavior on color { ColorAnimation { duration: DS.Motion.fast } }

        Row {
            id: row
            anchors.centerIn: parent
            spacing: 6
            Text {
                visible: btn.iconGlyph !== ""
                anchors.verticalCenter: parent.verticalCenter
                text: btn.iconGlyph
                font.family: DS.Tokens.fontMono
                font.pixelSize: DS.Tokens.iconXs
                color: (btn.selected || btn.variant === "primary") ? DS.Tokens.onAccent : (btn.errorState || btn.variant === "danger" ? DS.Tokens.danger : DS.Tokens.textPrimary)
            }
            Text {
                visible: btn.text !== ""
                anchors.verticalCenter: parent.verticalCenter
                text: btn.text
                font.family: DS.Tokens.fontSans
                font.pixelSize: DS.Tokens.typeXs
                font.weight: (btn.selected || btn.variant === "primary") ? Font.Bold : Font.Medium
                color: (btn.selected || btn.variant === "primary") ? DS.Tokens.onAccent : (btn.errorState || btn.variant === "danger" ? DS.Tokens.danger : DS.Tokens.textPrimary)
            }
        }
    }

    MouseArea {
        id: ma
        anchors.fill: parent
        enabled: !btn.disabled
        hoverEnabled: true
        cursorShape: btn.disabled ? Qt.ArrowCursor : Qt.PointingHandCursor
        onClicked: btn.clicked()
    }
}
