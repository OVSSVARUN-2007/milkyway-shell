// Avatar.qml — Circular user avatar (~0.11H) with accent ring, greeting, and username/uptime label.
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
    property string displayName: ""
    property string uptimeStr: ""
    property bool strictPrivacy: false

    readonly property real avatarSize: Math.round(root.screenH * 0.11)
    width: Math.max(avatarSize + 32, userLabel.implicitWidth + 16, greetingLabel.implicitWidth + 16)
    implicitHeight: col.implicitHeight

    SystemClock {
        id: greetClock
        precision: SystemClock.Minutes
    }

    readonly property string greetingPrefix: {
        const h = greetClock.date.getHours();
        if (h >= 5 && h < 12) return "Good morning";
        if (h >= 12 && h < 17) return "Good afternoon";
        if (h >= 17 && h < 22) return "Good evening";
        return "Good night";
    }
    readonly property string shownName: {
        if (root.displayName && root.displayName.trim() !== "") return root.displayName.trim();
        const u = (root.username || "user").trim();
        return u.length > 0 ? (u[0].toUpperCase() + u.slice(1)) : "User";
    }

    Column {
        id: col
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: root.theme.grid(1.1, root.screenH)

        Item {
            id: ringHolder
            anchors.horizontalCenter: parent.horizontalCenter
            width: root.avatarSize
            height: root.avatarSize

            // Subtle depth shadow (macOS restraint)
            MultiEffect {
                source: ringFrame
                anchors.fill: ringFrame
                shadowEnabled: true
                shadowColor: Qt.rgba(0, 0, 0, 0.34)
                shadowBlur: 0.45
                shadowHorizontalOffset: 0
                shadowVerticalOffset: 4
            }

            Rectangle {
                id: ringFrame
                anchors.fill: parent
                radius: Math.max(8, Math.round(width * 0.14))
                color: root.theme.surface
                border.width: 1
                border.color: root.theme.accent

                ClippingRectangle {
                    anchors.fill: parent
                    anchors.margins: 3
                    radius: Math.max(6, Math.round(width * 0.12))
                    color: root.theme.surface

                    Image {
                        id: faceImg
                        anchors.fill: parent
                        source: (!root.strictPrivacy && root.avatarPath) ? ("file://" + root.avatarPath) : ""
                        fillMode: Image.PreserveAspectCrop
                        cache: false
                        smooth: true
                        visible: !root.strictPrivacy && status === Image.Ready
                    }

                    // Initials fallback when ~/.face is absent or strict privacy mask when locked privately
                    Text {
                        anchors.centerIn: parent
                        visible: root.strictPrivacy || faceImg.status !== Image.Ready
                        text: {
                            if (root.strictPrivacy) return "󰌾";
                            const u = (root.username || "U").trim();
                            return u.length >= 2 ? (u[0] + u[1]).toUpperCase() : u.toUpperCase();
                        }
                        color: root.theme.accentBright
                        font.family: root.strictPrivacy ? root.theme.fontMono : root.theme.fontDisplay
                        font.pixelSize: Math.round(root.avatarSize * 0.36)
                        font.weight: Font.Bold
                    }
                }
            }
        }

        Text {
            id: greetingLabel
            visible: root.theme.showGreeting
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.strictPrivacy ? "Locked Session" : (root.greetingPrefix + ", " + root.shownName)
            color: root.theme.text
            font.family: root.theme.fontDisplay
            font.pixelSize: Math.max(15, Math.round(root.screenH * 0.020))
            font.weight: Font.DemiBold
        }

        Text {
            id: userLabel
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.strictPrivacy ? "Strict privacy enabled" : (root.uptimeStr !== "" ? (root.username + " · " + root.uptimeStr) : root.username)
            color: root.theme.showGreeting ? root.theme.textDim : root.theme.text
            font.family: root.theme.fontSans
            font.pixelSize: root.theme.showGreeting ? Math.max(12, Math.round(root.screenH * 0.0135)) : Math.max(14, Math.round(root.screenH * 0.020))
            font.weight: root.theme.showGreeting ? Font.Medium : Font.DemiBold
        }
    }
}
