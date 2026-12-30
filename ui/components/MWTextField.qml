// MWTextField.qml — Meridian sunken search/input bar with crisp focus underline.
import QtQuick
import QtQuick.Layouts
import "../design-system" as DS

Rectangle {
    id: field
    property alias text: input.text
    property string placeholder: ""
    property bool monospace: false
    property string leadingIcon: "󰍉"
    property bool showIcon: true
    property bool disabled: false
    signal accepted(string value)
    signal textEdited(string value)

    implicitHeight: 34
    implicitWidth: 220
    radius: DS.Tokens.radiusControl
    color: DS.Tokens.bgSunken
    border.width: 1
    border.color: input.activeFocus ? DS.Tokens.borderFocus : DS.Tokens.borderHairline
    opacity: disabled ? DS.Tokens.disabledOpacity : 1.0

    Behavior on border.color { ColorAnimation { duration: DS.Motion.fast } }

    Rectangle {
        visible: input.activeFocus
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 2
        color: DS.Tokens.accent
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 10
        anchors.rightMargin: 8
        spacing: 8

        Text {
            visible: field.showIcon && field.leadingIcon !== ""
            text: field.leadingIcon
            font.family: DS.Tokens.fontMono
            font.pixelSize: DS.Tokens.iconXs
            color: input.activeFocus ? DS.Tokens.accent : DS.Tokens.textMuted
        }

        TextInput {
            id: input
            Layout.fillWidth: true
            enabled: !field.disabled
            color: DS.Tokens.textPrimary
            selectionColor: DS.Tokens.accent
            selectedTextColor: DS.Tokens.onAccent
            font.family: field.monospace ? DS.Tokens.fontMono : DS.Tokens.fontSans
            font.pixelSize: DS.Tokens.typeSm
            verticalAlignment: TextInput.AlignVCenter
            clip: true

            onTextChanged: field.textEdited(text)
            onAccepted: field.accepted(text)

            Text {
                anchors.fill: parent
                verticalAlignment: Text.AlignVCenter
                visible: input.text.length === 0
                text: field.placeholder
                font: input.font
                color: DS.Tokens.textMuted
                elide: Text.ElideRight
            }
        }

        Text {
            visible: input.text.length > 0 && !field.disabled
            text: "󰅖"
            font.family: DS.Tokens.fontMono
            font.pixelSize: 12
            color: clearMa.containsMouse ? DS.Tokens.textPrimary : DS.Tokens.textMuted
            MouseArea {
                id: clearMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: { input.text = ""; input.forceActiveFocus(); }
            }
        }
    }
}
