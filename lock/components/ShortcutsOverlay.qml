// ShortcutsOverlay.qml — F1 frosted lockscreen keyboard shortcuts cheat-sheet overlay.
import QtQuick
import QtQuick.Effects

Item {
    id: root
    required property var theme
    required property real screenH
    required property real screenW
    required property bool open

    signal closeRequested()

    readonly property real cardW: Math.min(Math.round(root.screenW * 0.44), Math.max(360, Math.round(root.screenH * 0.42)))
    readonly property real cornerR: root.theme.isWaybar ? Math.max(10, root.theme.px(root.theme.cardRadiusPx, root.screenH)) : (root.theme.isBlue ? Math.max(10, root.theme.px(12, root.screenH)) : Math.max(14, root.theme.px(18, root.screenH)))
    readonly property real fontPx: Math.max(12, Math.round(root.screenH * 0.0135))
    readonly property real smallPx: Math.max(11, Math.round(root.screenH * 0.012))

    readonly property var bindings: [
        { key: "Alt + P", desc: "Enable Strict Privacy (unlocks to disable)" },
        { key: "Alt + W", desc: "Toggle Wi-Fi & networks" },
        { key: "Alt + N", desc: "Toggle notification center" },
        { key: "Alt + K", desc: "Toggle quick controls" },
        { key: "Alt + C", desc: "Toggle weather & forecast" },
        { key: "Alt + R", desc: "Reveal password (4s)" },
        { key: "Ctrl + Space", desc: "Cycle keyboard layout" },
        { key: "Ctrl + U", desc: "Clear entered password" },
        { key: "Esc", desc: "Close panel / screen sleep" },
        { key: "F1", desc: "Toggle this shortcuts card" }
    ]

    anchors.centerIn: parent
    width: cardW
    height: visible ? card.implicitHeight : 0
    visible: opacity > 0.01
    opacity: root.open ? 1.0 : 0.0
    scale: root.open ? 1.0 : 0.96

    Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
    Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

    MouseArea {
        anchors.fill: parent
        onClicked: {}
    }

    MultiEffect {
        source: card
        anchors.fill: card
        visible: root.theme.isPurple
        shadowEnabled: true
        shadowColor: root.theme.glow
        shadowBlur: 0.95
    }

    Rectangle {
        id: card
        width: root.cardW
        implicitHeight: col.implicitHeight + root.theme.grid(3, root.screenH)
        radius: root.cornerR
        color: root.theme.panelBg
        border.width: 1
        border.color: root.theme.border

        Column {
            id: col
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: root.theme.grid(1.6, root.screenH)
            spacing: root.theme.grid(1.1, root.screenH)

            Item {
                width: parent.width
                height: Math.max(26, Math.round(root.screenH * 0.028))

                Row {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: root.theme.grid(1, root.screenH)

                    Text {
                        text: "󰌌"
                        color: root.theme.accentBright
                        font.family: root.theme.fontMono
                        font.pixelSize: Math.max(15, Math.round(root.screenH * 0.018))
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Text {
                        text: "Lockscreen Shortcuts"
                        color: root.theme.text
                        font.family: root.theme.fontSans
                        font.pixelSize: Math.max(13, Math.round(root.screenH * 0.015))
                        font.weight: Font.DemiBold
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }

                Item {
                    width: Math.max(24, Math.round(root.screenH * 0.026))
                    height: width
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter

                    Rectangle {
                        anchors.fill: parent
                        radius: width / 2
                        color: closeBtnMa.containsMouse ? root.theme.surfaceHover : root.theme.surfaceLight
                        border.width: 1
                        border.color: root.theme.border
                    }
                    Text {
                        anchors.centerIn: parent
                        text: "󰅖"
                        color: root.theme.textDim
                        font.family: root.theme.fontMono
                        font.pixelSize: root.smallPx
                    }
                    MouseArea {
                        id: closeBtnMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.closeRequested()
                    }
                }
            }

            Column {
                width: parent.width
                spacing: root.theme.grid(0.6, root.screenH)

                Repeater {
                    model: root.bindings
                    delegate: Rectangle {
                        required property var modelData
                        width: parent.width
                        height: Math.max(28, Math.round(root.screenH * 0.030))
                        radius: Math.max(6, Math.round(root.cornerR * 0.45))
                        color: root.theme.surfaceLight
                        border.width: 1
                        border.color: root.theme.border

                        Item {
                            anchors.fill: parent
                            anchors.leftMargin: root.theme.grid(1.2, root.screenH)
                            anchors.rightMargin: root.theme.grid(1.2, root.screenH)

                            Text {
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                text: modelData.desc
                                color: root.theme.textDim
                                font.family: root.theme.fontSans
                                font.pixelSize: root.smallPx
                            }

                            Rectangle {
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                width: keyTxt.implicitWidth + root.theme.grid(1.6, root.screenH)
                                height: Math.max(20, Math.round(root.screenH * 0.021))
                                radius: 6
                                color: root.theme.surface
                                border.width: 1
                                border.color: root.theme.borderTyping

                                Text {
                                    id: keyTxt
                                    anchors.centerIn: parent
                                    text: modelData.key
                                    color: root.theme.accentBright
                                    font.family: root.theme.fontMono
                                    font.pixelSize: Math.max(10, Math.round(root.screenH * 0.011))
                                    font.weight: Font.DemiBold
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
