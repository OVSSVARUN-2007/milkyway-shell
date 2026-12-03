// Clock.qml — Thin/light tabular-numeral Hero Clock ("07:41" + "AM") and Date around 0.30H.
import QtQuick
import QtQuick.Effects
import Quickshell

Item {
    id: root
    required property var theme
    required property real screenH
    property bool use24h: false

    width: parent ? parent.width : 800
    implicitHeight: col.implicitHeight

    SystemClock {
        id: sysClock
        precision: SystemClock.Seconds
    }

    readonly property string timeDigits: {
        if (root.use24h) return Qt.formatDateTime(sysClock.date, "HH:mm");
        return Qt.formatDateTime(sysClock.date, "hh:mm AP").split(" ")[0];
    }
    readonly property string ampmText: {
        if (root.use24h) return "";
        const parts = Qt.formatDateTime(sysClock.date, "hh:mm AP").split(" ");
        return parts.length > 1 ? parts[1] : "";
    }
    readonly property string dateText: Qt.formatDateTime(sysClock.date, "dddd, d MMMM yyyy")

    Column {
        id: col
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: root.theme.grid(1, root.screenH)

        Item {
            id: clockRow
            anchors.horizontalCenter: parent.horizontalCenter
            width: digitsText.implicitWidth
            height: digitsText.implicitHeight

            // Outer glow behind clock digits
            MultiEffect {
                source: digitsText
                anchors.fill: digitsText
                shadowEnabled: true
                shadowColor: root.theme.isBlue ? root.theme.ringGlow : root.theme.glow
                shadowBlur: 0.9
                shadowScale: 1.0
                shadowHorizontalOffset: 0
                shadowVerticalOffset: 0
                visible: root.theme.isPurple || root.theme.isBlue
            }

            Text {
                id: digitsText
                text: root.timeDigits
                color: root.theme.text
                font.family: root.theme.fontDisplay
                font.pixelSize: Math.round(root.screenH * 0.17)
                font.weight: Font.Thin
                font.features: ({ "tnum": 1 })
                renderType: Text.NativeRendering
            }

            Text {
                id: ampmLabel
                visible: !root.use24h && root.ampmText !== ""
                text: root.ampmText
                color: root.theme.textDim
                font.family: root.theme.fontSans
                font.pixelSize: Math.max(14, Math.round(root.screenH * 0.028))
                font.weight: Font.Medium
                anchors.left: digitsText.right
                anchors.leftMargin: root.theme.grid(1.5, root.screenH)
                anchors.top: digitsText.top
                anchors.topMargin: Math.round(digitsText.font.pixelSize * 0.18)
            }
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.dateText
            color: root.theme.textDim
            font.family: root.theme.fontSans
            font.pixelSize: Math.max(14, Math.round(root.screenH * 0.028))
            font.weight: Font.Normal
        }
    }
}
