// MediaPill.qml — Bottom-center player pill via playerctl --follow with marquee scroll, circular album art, clickable controls & Blue cava bars.
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Widgets

Item {
    id: root
    required property var theme
    required property real screenH
    required property real screenW

    property bool active: false
    property bool playing: false
    property string title: ""
    property string artist: ""
    property string artPath: ""
    property string posStr: "0:00"
    property string durStr: "0:00"
    property real progress: 0.0
    property int trackDur: 0
    property var cavaLevels: [0.22, 0.48, 0.72, 0.42, 0.64, 0.30]

    readonly property string fullLabel: (title && artist) ? (title + " — " + artist) : (title || artist || "Media")
    readonly property real pillH: Math.max(50, Math.round(root.screenH * 0.060))
    readonly property real artSize: Math.round(pillH * 0.70)
    readonly property real pillMaxW: Math.round(root.screenW * 0.40)
    readonly property real titleClipW: Math.round(pillMaxW * 0.46)

    anchors.bottom: parent.bottom
    anchors.horizontalCenter: parent.horizontalCenter
    anchors.bottomMargin: Math.round(root.screenH * 0.03)

    visible: root.theme.showMedia && root.active
    width: pillBg.width
    height: pillH

    Process {
        id: mediaFollower
        command: [root.theme.lockDir + "/scripts/media", "--follow"]
        running: root.theme.showMedia
        stdout: SplitParser {
            onRead: line => {
                const s = line.trim();
                if (!s) return;
                try {
                    const obj = JSON.parse(s);
                    root.active = !!obj.active;
                    root.playing = !!obj.playing;
                    root.title = obj.title || "";
                    root.artist = obj.artist || "";
                    root.artPath = obj.art || "";
                    root.posStr = obj.posStr || "0:00";
                    root.durStr = obj.durStr || "0:00";
                    root.progress = Math.min(1.0, Math.max(0.0, obj.progress || 0.0));
                    root.trackDur = obj.dur || 0;
                } catch (e) {}
            }
        }
    }

    // Live audio bars via cava raw output when playing across all themes
    Process {
        id: cavaProc
        command: [root.theme.lockDir + "/scripts/cava-bars"]
        running: root.theme.showMedia && root.active && root.playing
        stdout: SplitParser {
            onRead: line => {
                const parts = line.trim().split(";");
                if (parts.length >= 6) {
                    const next = [];
                    for (let i = 0; i < 6; i++) {
                        const v = Math.min(7, Math.max(0, parseInt(parts[i], 10) || 0));
                        next.push(0.18 + (v / 7.0) * 0.82);
                    }
                    root.cavaLevels = next;
                }
            }
        }
    }

    MultiEffect {
        source: pillBg
        anchors.fill: pillBg
        visible: root.theme.isPurple
        shadowEnabled: true
        shadowColor: root.theme.glow
        shadowBlur: 0.90
    }

    Rectangle {
        id: pillBg
        width: mainRow.implicitWidth + Math.round(root.pillH * 0.42)
        height: root.pillH
        radius: height / 2
        color: root.theme.surface
        border.width: 1
        border.color: root.theme.border

        WheelHandler {
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: event => {
                if (event.angleDelta.y > 0) {
                    Quickshell.execDetached(["wpctl", "set-volume", "-l", "1", "@DEFAULT_AUDIO_SINK@", "5%+"]);
                } else if (event.angleDelta.y < 0) {
                    Quickshell.execDetached(["wpctl", "set-volume", "@DEFAULT_AUDIO_SINK@", "5%-"]);
                }
            }
        }

        Row {
            id: mainRow
            anchors.centerIn: parent
            spacing: root.theme.grid(1.5, root.screenH)

            // Circular Album Art thumbnail with subtle playing glow ring
            ClippingRectangle {
                width: root.artSize
                height: root.artSize
                radius: width / 2
                color: root.theme.surfaceLight
                border.width: root.playing ? 2 : 1
                border.color: root.playing ? root.theme.accentBright : root.theme.border
                Behavior on border.color { ColorAnimation { duration: 180 } }
                anchors.verticalCenter: parent.verticalCenter

                Image {
                    id: coverImg
                    anchors.fill: parent
                    source: root.artPath ? ("file://" + root.artPath) : ""
                    fillMode: Image.PreserveAspectCrop
                    smooth: true
                    visible: status === Image.Ready
                }

                Text {
                    anchors.centerIn: parent
                    visible: coverImg.status !== Image.Ready
                    text: "󰎈"
                    color: root.theme.accentBright
                    font.family: root.theme.fontMono
                    font.pixelSize: Math.round(root.artSize * 0.5)
                }
            }

            // Track Title - Artist with marquee scroll + compact clickable second-by-second progress bar
            Column {
                anchors.verticalCenter: parent.verticalCenter
                spacing: Math.max(3, root.theme.px(4, root.screenH))
                width: Math.max(marqueeClip.width, Math.round(root.titleClipW * 0.88))

                Item {
                    id: marqueeClip
                    width: Math.min(titleMeasure.implicitWidth, root.titleClipW)
                    height: titleMeasure.implicitHeight + 2
                    clip: true

                    readonly property bool overflow: titleMeasure.implicitWidth > root.titleClipW

                    Text {
                        id: titleMeasure
                        visible: false
                        text: root.fullLabel
                        font.family: root.theme.fontSans
                        font.pixelSize: Math.max(12, Math.round(root.screenH * 0.0135))
                        font.weight: Font.Medium
                    }

                    Text {
                        id: scrollText
                        text: root.fullLabel
                        color: root.theme.text
                        font.family: root.theme.fontSans
                        font.pixelSize: titleMeasure.font.pixelSize
                        font.weight: Font.Medium
                        anchors.verticalCenter: parent.verticalCenter
                        x: 0

                        SequentialAnimation on x {
                            running: marqueeClip.overflow && root.visible
                            loops: Animation.Infinite
                            PauseAnimation { duration: 1400 }
                            NumberAnimation {
                                to: -(titleMeasure.implicitWidth - marqueeClip.width + 10)
                                duration: Math.max(1800, (titleMeasure.implicitWidth - marqueeClip.width) * 28)
                                easing.type: Easing.InOutQuad
                            }
                            PauseAnimation { duration: 1200 }
                            NumberAnimation {
                                to: 0
                                duration: Math.max(1200, (titleMeasure.implicitWidth - marqueeClip.width) * 20)
                                easing.type: Easing.InOutQuad
                            }
                        }
                    }

                    // Soft gradient fade over the trailing edge when scrolling
                    Rectangle {
                        visible: marqueeClip.overflow
                        width: Math.round(marqueeClip.width * 0.14)
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        anchors.right: parent.right
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0.0; color: root.theme.transparent }
                            GradientStop { position: 1.0; color: root.theme.surface }
                        }
                    }
                }

                // Second-by-second progress bar & timestamp row
                Row {
                    width: parent.width
                    spacing: root.theme.grid(0.75, root.screenH)
                    visible: root.trackDur > 0 || root.posStr !== "0:00"

                    Text {
                        text: root.posStr
                        color: root.theme.textMuted
                        font.family: root.theme.fontSans
                        font.pixelSize: Math.max(9, Math.round(root.screenH * 0.010))
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Item {
                        width: Math.max(54, parent.width - timePosW - timeDurW - root.theme.grid(1.5, root.screenH))
                        height: Math.max(10, Math.round(root.pillH * 0.22))
                        anchors.verticalCenter: parent.verticalCenter

                        property real timePosW: posMetric.implicitWidth
                        property real timeDurW: durMetric.implicitWidth

                        Text { id: posMetric; visible: false; text: root.posStr; font.family: root.theme.fontSans; font.pixelSize: Math.max(9, Math.round(root.screenH * 0.010)) }
                        Text { id: durMetric; visible: false; text: root.durStr; font.family: root.theme.fontSans; font.pixelSize: Math.max(9, Math.round(root.screenH * 0.010)) }

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width
                            height: Math.max(3, root.theme.px(3, root.screenH))
                            radius: height / 2
                            color: root.theme.surfaceLight

                            Rectangle {
                                width: Math.round(parent.width * root.progress)
                                height: parent.height
                                radius: height / 2
                                color: root.theme.accentBright
                                Behavior on width { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: mouse => {
                                const pct = Math.round(Math.min(100, Math.max(0, (mouse.x / width) * 100)));
                                root.progress = pct / 100.0;
                                Quickshell.execDetached([root.theme.lockDir + "/scripts/media", "--seek", String(pct)]);
                            }
                        }
                    }

                    Text {
                        text: root.durStr
                        color: root.theme.textMuted
                        font.family: root.theme.fontSans
                        font.pixelSize: Math.max(9, Math.round(root.screenH * 0.010))
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }
            }

            // Animated cava audio bars beside controls while playing
            Row {
                visible: root.playing
                spacing: Math.max(2, root.theme.px(3, root.screenH))
                height: Math.round(root.pillH * 0.44)
                anchors.verticalCenter: parent.verticalCenter

                Repeater {
                    model: 6
                    delegate: Rectangle {
                        required property int index
                        width: Math.max(2, root.theme.px(3, root.screenH))
                        radius: width / 2
                        anchors.bottom: parent.bottom
                        height: Math.max(4, Math.round(parent.height * (root.cavaLevels[index] || 0.25)))
                        color: index % 2 === 0 ? root.theme.accent : root.theme.accent2
                        Behavior on height { NumberAnimation { duration: 75; easing.type: Easing.OutQuad } }
                    }
                }
            }

            // Clickable Prev / Play-Pause / Next buttons
            Row {
                spacing: root.theme.grid(1, root.screenH)
                anchors.verticalCenter: parent.verticalCenter

                // Previous
                Item {
                    width: Math.round(root.pillH * 0.56)
                    height: width
                    anchors.verticalCenter: parent.verticalCenter
                    scale: prevMa.pressed ? 0.96 : (prevMa.containsMouse ? 1.05 : 1.0)
                    Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

                    Rectangle {
                        anchors.fill: parent
                        radius: width / 2
                        color: prevMa.containsMouse ? root.theme.surfaceLight : root.theme.transparent
                        Behavior on color { ColorAnimation { duration: 120 } }
                    }
                    Text {
                        anchors.centerIn: parent
                        text: "󰒮"
                        color: prevMa.containsMouse ? root.theme.text : root.theme.textDim
                        font.family: root.theme.fontMono
                        font.pixelSize: Math.max(14, Math.round(root.pillH * 0.30))
                    }
                    MouseArea {
                        id: prevMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Quickshell.execDetached([root.theme.lockDir + "/scripts/media", "--prev"])
                    }
                }

                // Play/Pause filled accent circle
                Item {
                    width: Math.round(root.pillH * 0.68)
                    height: width
                    anchors.verticalCenter: parent.verticalCenter
                    scale: playMa.pressed ? 0.96 : (playMa.containsMouse ? 1.05 : 1.0)
                    Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

                    Rectangle {
                        anchors.fill: parent
                        radius: width / 2
                        color: playMa.containsMouse ? root.theme.accentBright : root.theme.accent
                        Behavior on color { ColorAnimation { duration: 120 } }
                    }
                    Text {
                        anchors.centerIn: parent
                        text: root.playing ? "󰏤" : "󰐊"
                        color: root.theme.onAccent
                        font.family: root.theme.fontMono
                        font.pixelSize: Math.max(15, Math.round(root.pillH * 0.34))
                    }
                    MouseArea {
                        id: playMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Quickshell.execDetached([root.theme.lockDir + "/scripts/media", "--toggle"])
                    }
                }

                // Next
                Item {
                    width: Math.round(root.pillH * 0.56)
                    height: width
                    anchors.verticalCenter: parent.verticalCenter
                    scale: nextMa.pressed ? 0.96 : (nextMa.containsMouse ? 1.05 : 1.0)
                    Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

                    Rectangle {
                        anchors.fill: parent
                        radius: width / 2
                        color: nextMa.containsMouse ? root.theme.surfaceLight : root.theme.transparent
                        Behavior on color { ColorAnimation { duration: 120 } }
                    }
                    Text {
                        anchors.centerIn: parent
                        text: "󰒭"
                        color: nextMa.containsMouse ? root.theme.text : root.theme.textDim
                        font.family: root.theme.fontMono
                        font.pixelSize: Math.max(14, Math.round(root.pillH * 0.30))
                    }
                    MouseArea {
                        id: nextMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Quickshell.execDetached([root.theme.lockDir + "/scripts/media", "--next"])
                    }
                }
            }
        }
    }
}
