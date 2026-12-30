// MWSwitch.qml — Rectangular precision rocker switch matching Meridian keys.
import QtQuick
import "../design-system" as DS

FocusScope {
    id: sw
    property bool checked: false
    property bool disabled: false
    signal toggled(bool newValue)

    implicitWidth: 38
    implicitHeight: 20
    opacity: disabled ? DS.Tokens.disabledOpacity : 1.0
    activeFocusOnTab: !disabled

    Keys.onReturnPressed: if (!disabled) toggled(!checked)
    Keys.onSpacePressed: if (!disabled) toggled(!checked)

    Rectangle {
        anchors.fill: parent
        radius: DS.Tokens.radiusControl
        color: sw.checked ? DS.Tokens.accent : DS.Tokens.bgSunken
        border.width: sw.activeFocus ? 2 : DS.Tokens.borderWidth
        border.color: sw.activeFocus ? DS.Tokens.borderFocus : (sw.checked ? DS.Tokens.accent : DS.Tokens.borderHairline)
        Behavior on color { ColorAnimation { duration: DS.Motion.fast } }

        Rectangle {
            width: 14
            height: 14
            radius: 2
            y: 3
            x: sw.checked ? (parent.width - width - 3) : 3
            color: sw.checked ? DS.Tokens.onAccent : DS.Tokens.textSecondary
            Behavior on x { NumberAnimation { duration: DS.Motion.fast; easing.type: DS.Motion.easeSnap } }
        }
    }

    MouseArea {
        anchors.fill: parent
        enabled: !sw.disabled
        hoverEnabled: true
        cursorShape: sw.disabled ? Qt.ArrowCursor : Qt.PointingHandCursor
        onClicked: sw.toggled(!sw.checked)
    }
}
