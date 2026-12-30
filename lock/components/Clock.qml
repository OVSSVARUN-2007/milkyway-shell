// Clock.qml — Multi-style reactive Hero Clock (minimal | split | compact) synced with shell 12h/24h setting.
import QtQuick
import QtQuick.Effects
import Quickshell

Item {
    id: root
    required property var theme
    required property real screenH
    property bool ambientMode: false

    readonly property bool use24h: root.theme.use24hCfg
    readonly property string styleName: root.ambientMode ? "minimal" : root.theme.clockStyle
    readonly property int secondsVal: sysClock.date.getSeconds()

    width: parent ? parent.width : 800
    implicitHeight: styleLoader.implicitHeight

    onSecondsValChanged: {
        if (root.styleName === "ring") {
            ringCanvas.requestPaint();
        }
    }

    SystemClock {
        id: sysClock
        precision: root.styleName === "ring" ? SystemClock.Seconds : SystemClock.Minutes
    }

    readonly property string hourStr: {
        const fmt = root.use24h ? "HH:mm" : "hh:mm AP";
        return Qt.formatDateTime(sysClock.date, fmt).split(" ")[0].split(":")[0];
    }
    readonly property string minStr: {
        const fmt = root.use24h ? "HH:mm" : "hh:mm AP";
        return Qt.formatDateTime(sysClock.date, fmt).split(" ")[0].split(":")[1];
    }
    readonly property string timeDigits: hourStr + ":" + minStr
    readonly property string ampmText: {
        if (root.use24h) return "";
        const parts = Qt.formatDateTime(sysClock.date, "hh:mm AP").split(" ");
        return parts.length > 1 ? parts[1] : "";
    }
    readonly property string dateText: Qt.formatDateTime(sysClock.date, "dddd, d MMMM yyyy")

    Item {
        id: styleLoader
        anchors.horizontalCenter: parent.horizontalCenter
        width: parent.width
        implicitHeight: root.styleName === "split" ? splitCol.implicitHeight : (root.styleName === "compact" ? compactCol.implicitHeight : (root.styleName === "ring" ? ringCol.implicitHeight : minimalCol.implicitHeight))

        // 1. Classic Cosmic Thin Minimal Clock
        Column {
            id: minimalCol
            visible: root.styleName === "minimal"
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: root.theme.grid(1, root.screenH)

            Item {
                anchors.horizontalCenter: parent.horizontalCenter
                width: digitsText.implicitWidth
                height: digitsText.implicitHeight

                MultiEffect {
                    source: digitsText
                    anchors.fill: digitsText
                    shadowEnabled: true
                    shadowColor: Qt.rgba(0, 0, 0, 0.35)
                    shadowBlur: 0.45
                    shadowHorizontalOffset: 0
                    shadowVerticalOffset: 3
                    visible: root.theme.isWaybar
                }

                Text {
                    id: digitsText
                    text: root.timeDigits
                    color: root.theme.text
                    font.family: root.theme.fontDisplay
                    font.pixelSize: Math.round(root.screenH * (root.ambientMode ? 0.135 : 0.165))
                    font.weight: Font.Light
                    font.features: ({ "tnum": 1 })
                    renderType: Text.NativeRendering
                }

                Text {
                    visible: !root.use24h && root.ampmText !== ""
                    text: root.ampmText
                    color: root.theme.textDim
                    font.family: root.theme.fontMono
                    font.pixelSize: Math.max(14, Math.round(root.screenH * 0.024))
                    font.weight: Font.Bold
                    anchors.left: digitsText.right
                    anchors.leftMargin: root.theme.grid(1.5, root.screenH)
                    anchors.top: digitsText.top
                    anchors.topMargin: Math.round(digitsText.font.pixelSize * 0.22)
                }
            }

            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.max(40, Math.round(root.screenH * 0.045))
                height: 2
                radius: 1
                color: root.theme.accent
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.dateText
                color: root.theme.textDim
                font.family: root.theme.fontSans
                font.pixelSize: Math.max(14, Math.round(root.screenH * (root.ambientMode ? 0.022 : 0.026)))
                font.weight: Font.Medium
            }
        }

        // 2. Stacked Split Cosmic Clock (Hours above Accented Minutes)
        Column {
            id: splitCol
            visible: root.styleName === "split"
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: root.theme.grid(0.6, root.screenH)

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.hourStr
                color: root.theme.text
                font.family: root.theme.fontDisplay
                font.pixelSize: Math.round(root.screenH * 0.118)
                font.weight: Font.Bold
                font.features: ({ "tnum": 1 })
                renderType: Text.NativeRendering
            }

            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: root.theme.grid(1, root.screenH)

                Text {
                    text: root.minStr
                    color: root.theme.accentBright
                    font.family: root.theme.fontDisplay
                    font.pixelSize: Math.round(root.screenH * 0.118)
                    font.weight: Font.Light
                    font.features: ({ "tnum": 1 })
                    renderType: Text.NativeRendering
                    anchors.verticalCenter: parent.verticalCenter
                }

                Text {
                    visible: !root.use24h && root.ampmText !== ""
                    text: root.ampmText
                    color: root.theme.textMuted
                    font.family: root.theme.fontSans
                    font.pixelSize: Math.max(13, Math.round(root.screenH * 0.022))
                    font.weight: Font.DemiBold
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: Math.round(root.screenH * 0.02)
                }
            }

            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width: splitDateLbl.implicitWidth + root.theme.grid(3, root.screenH)
                height: Math.max(26, Math.round(root.screenH * 0.032))
                radius: height / 2
                color: root.theme.surface
                border.width: 1
                border.color: root.theme.border

                Text {
                    id: splitDateLbl
                    anchors.centerIn: parent
                    text: root.dateText
                    color: root.theme.textDim
                    font.family: root.theme.fontSans
                    font.pixelSize: Math.max(12, Math.round(root.screenH * 0.017))
                    font.weight: Font.Medium
                }
            }
        }

        // 3. Compact Crisp Date-First Clock
        Column {
            id: compactCol
            visible: root.styleName === "compact"
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: root.theme.grid(0.8, root.screenH)

            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width: compactDateLbl.implicitWidth + root.theme.grid(3, root.screenH)
                height: Math.max(24, Math.round(root.screenH * 0.030))
                radius: height / 2
                color: root.theme.surfaceLight
                border.width: 1
                border.color: root.theme.border

                Text {
                    id: compactDateLbl
                    anchors.centerIn: parent
                    text: root.dateText.toUpperCase()
                    color: root.theme.accentBright
                    font.family: root.theme.fontSans
                    font.pixelSize: Math.max(11, Math.round(root.screenH * 0.013))
                    font.weight: Font.DemiBold
                    font.letterSpacing: 1.4
                }
            }

            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: root.theme.grid(1.2, root.screenH)

                Text {
                    text: root.timeDigits
                    color: root.theme.text
                    font.family: root.theme.fontDisplay
                    font.pixelSize: Math.round(root.screenH * 0.145)
                    font.weight: Font.Light
                    font.features: ({ "tnum": 1 })
                    renderType: Text.NativeRendering
                    anchors.baseline: compactAmpm.baseline
                }

                Text {
                    id: compactAmpm
                    visible: !root.use24h && root.ampmText !== ""
                    text: root.ampmText
                    color: root.theme.textDim
                    font.family: root.theme.fontSans
                    font.pixelSize: Math.max(14, Math.round(root.screenH * 0.024))
                    font.weight: Font.Medium
                }
            }
        }

        // 4. Orbital Seconds Progress Ring Clock
        Column {
            id: ringCol
            visible: root.styleName === "ring"
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: root.theme.grid(1, root.screenH)

            Item {
                id: ringDial
                readonly property real dialSize: Math.max(196, Math.round(root.screenH * 0.255))
                width: dialSize
                height: dialSize
                anchors.horizontalCenter: parent.horizontalCenter

                Canvas {
                    id: ringCanvas
                    anchors.fill: parent
                    onPaint: {
                        const ctx = getContext("2d");
                        ctx.reset();
                        const cx = width / 2;
                        const cy = height / 2;
                        const lw = Math.max(3, Math.round(height * 0.022));
                        const r = Math.min(cx, cy) - lw * 1.6;

                        ctx.lineCap = "round";
                        ctx.lineWidth = lw;

                        // Ambient background ring
                        ctx.beginPath();
                        ctx.strokeStyle = root.theme.surfaceLight;
                        ctx.arc(cx, cy, r, 0, Math.PI * 2);
                        ctx.stroke();

                        // Live seconds sweep arc starting at 12 o'clock
                        const frac = Math.max(0.015, (root.secondsVal + 1) / 60.0);
                        const startA = -Math.PI / 2;
                        const endA = startA + Math.PI * 2 * frac;
                        ctx.beginPath();
                        ctx.strokeStyle = root.theme.accentBright;
                        ctx.arc(cx, cy, r, startA, endA);
                        ctx.stroke();
                    }
                    Component.onCompleted: requestPaint()
                }

                Column {
                    anchors.centerIn: parent
                    spacing: Math.max(2, root.theme.px(3, root.screenH))

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: root.timeDigits
                        color: root.theme.text
                        font.family: root.theme.fontDisplay
                        font.pixelSize: Math.round(ringDial.dialSize * 0.30)
                        font.weight: Font.Light
                        font.features: ({ "tnum": 1 })
                        renderType: Text.NativeRendering
                    }

                    Text {
                        visible: !root.use24h && root.ampmText !== ""
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: root.ampmText
                        color: root.theme.accentBright
                        font.family: root.theme.fontSans
                        font.pixelSize: Math.max(11, Math.round(ringDial.dialSize * 0.08))
                        font.weight: Font.DemiBold
                        font.letterSpacing: 1.1
                    }
                }
            }

            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width: ringDateLbl.implicitWidth + root.theme.grid(3, root.screenH)
                height: Math.max(24, Math.round(root.screenH * 0.030))
                radius: height / 2
                color: root.theme.surface
                border.width: 1
                border.color: root.theme.border

                Text {
                    id: ringDateLbl
                    anchors.centerIn: parent
                    text: root.dateText
                    color: root.theme.textDim
                    font.family: root.theme.fontSans
                    font.pixelSize: Math.max(12, Math.round(root.screenH * 0.0155))
                    font.weight: Font.Medium
                }
            }
        }
    }
}
