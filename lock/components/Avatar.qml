// Avatar.qml — Circular user avatar (~0.11H) with 3px accent ring, soft glow, and semibold username around 0.52H.
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Widgets

Item {
    id: root
    required property var theme
    required property real screenH
    required property string avatarPath
    required property string username

    readonly property real avatarSize: Math.round(root.screenH * 0.11)
    width: Math.max(avatarSize + 32, userLabel.implicitWidth + 16)
    implicitHeight: col.implicitHeight

    Column {
        id: col
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: root.theme.grid(1.5, root.screenH)

        Item {
            id: ringHolder
            anchors.horizontalCenter: parent.horizontalCenter
            width: root.avatarSize
            height: root.avatarSize

            // Soft outer glow in accent color (24-32px blur radius)
            MultiEffect {
                source: ringFrame
                anchors.fill: ringFrame
                shadowEnabled: true
                shadowColor: root.theme.ringGlow
                shadowBlur: 0.92
                shadowHorizontalOffset: 0
                shadowVerticalOffset: 0
            }

            Rectangle {
                id: ringFrame
                anchors.fill: parent
                radius: width / 2
                color: root.theme.surface
                border.width: 3
                border.color: root.theme.accent

                ClippingRectangle {
                    anchors.fill: parent
                    anchors.margins: 3
                    radius: width / 2
                    color: root.theme.surface

                    Image {
                        id: faceImg
                        anchors.fill: parent
                        source: root.avatarPath ? ("file://" + root.avatarPath) : ""
                        fillMode: Image.PreserveAspectCrop
                        cache: false
                        smooth: true
                        visible: status === Image.Ready
                    }

                    // Initials fallback when ~/.face is absent or cleared
                    Text {
                        anchors.centerIn: parent
                        visible: faceImg.status !== Image.Ready
                        text: {
                            const u = (root.username || "U").trim();
                            return u.length >= 2 ? (u[0] + u[1]).toUpperCase() : u.toUpperCase();
                        }
                        color: root.theme.accentBright
                        font.family: root.theme.fontDisplay
                        font.pixelSize: Math.round(root.avatarSize * 0.36)
                        font.weight: Font.Bold
                    }
                }
            }
        }

        Text {
            id: userLabel
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.username
            color: root.theme.text
            font.family: root.theme.fontSans
            font.pixelSize: Math.max(14, Math.round(root.screenH * 0.020))
            font.weight: Font.DemiBold
        }
    }
}
