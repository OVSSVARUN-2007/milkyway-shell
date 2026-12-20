// QuickControlsPanel.qml — Bottom-right lockscreen controls for Volume, Brightness, Bluetooth, and Do Not Disturb.
import QtQuick
import QtQuick.Effects
import Quickshell.Io

Item {
    id: root
    required property var theme
    required property real screenH
    required property real screenW
    required property bool open

    signal closeRequested()
    signal controlsUpdated()

    property int volPct: 50
    property bool muted: false
    property bool micMuted: false
    property int brightPct: 50
    property bool btPowered: false
    property string btDevice: ""
    property bool dnd: false
    property string powerProfile: "balanced"
    property bool caffeine: false
    property string activeInhibitors: ""

    readonly property real panelW: Math.max(296, Math.round(root.screenW * 0.23))
    readonly property real edgeMargin: Math.round(root.screenH * 0.03)
    readonly property real btnSize: Math.max(34, Math.round(root.screenH * 0.040))
    readonly property real cornerR: root.theme.isWaybar ? Math.max(0, root.theme.px(root.theme.cardRadiusPx, root.screenH)) : (root.theme.isBlue ? Math.max(10, root.theme.px(12, root.screenH)) : Math.max(14, root.theme.px(18, root.screenH)))
    readonly property real fontPx: Math.max(12, Math.round(root.screenH * 0.0135))
    readonly property real smallPx: Math.max(10, Math.round(root.screenH * 0.0115))

    anchors.bottom: parent.bottom
    anchors.right: parent.right
    anchors.bottomMargin: root.edgeMargin + root.btnSize + root.theme.grid(1.5, root.screenH)
    anchors.rightMargin: root.edgeMargin
    width: panelW
    height: visible ? cardRect.implicitHeight : 0
    visible: opacity > 0.01
    opacity: root.open ? 1.0 : 0.0
    scale: root.open ? 1.0 : 0.96
    transformOrigin: Item.BottomRight

    Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
    Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

    onOpenChanged: {
        if (root.open) {
            runCtl(["--status"]);
        }
    }

    function runCtl(args) {
        if (ctlProc.running) return;
        ctlProc.command = [root.theme.lockDir + "/scripts/quick-ctl"].concat(args);
        ctlProc.running = true;
    }

    Process {
        id: ctlProc
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                try {
                    const obj = JSON.parse(this.text.trim());
                    if (obj.vol !== undefined) root.volPct = obj.vol;
                    if (obj.muted !== undefined) root.muted = !!obj.muted;
                    if (obj.micMuted !== undefined) root.micMuted = !!obj.micMuted;
                    if (obj.brightness !== undefined) root.brightPct = obj.brightness;
                    if (obj.btPowered !== undefined) root.btPowered = !!obj.btPowered;
                    root.btDevice = obj.btDevice || "";
                    if (obj.dnd !== undefined) root.dnd = !!obj.dnd;
                    if (obj.powerProfile) root.powerProfile = obj.powerProfile;
                    if (obj.caffeine !== undefined) root.caffeine = !!obj.caffeine;
                    root.activeInhibitors = obj.inhibitors || "";
                } catch (e) {}
                root.controlsUpdated();
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        onClicked: {}
    }

    MultiEffect {
        source: cardRect
        anchors.fill: cardRect
        visible: root.theme.isPurple
        shadowEnabled: true
        shadowColor: root.theme.glow
        shadowBlur: 0.95
    }

    Rectangle {
        id: cardRect
        width: root.panelW
        implicitHeight: col.implicitHeight + root.theme.grid(3, root.screenH)
        radius: root.cornerR
        color: root.theme.panelBg
        border.width: root.theme.isWaybar ? Math.max(0, root.theme.borderWidthPx) : 1
        border.color: root.theme.border

        Column {
            id: col
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: root.theme.grid(1.5, root.screenH)
            spacing: root.theme.grid(1.5, root.screenH)

            // Header
            Item {
                width: parent.width
                height: Math.max(24, Math.round(root.screenH * 0.026))

                Row {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: root.theme.grid(1, root.screenH)
                    Text {
                        text: "󰒓"
                        color: root.theme.accentBright
                        font.family: root.theme.fontMono
                        font.pixelSize: Math.max(14, Math.round(root.screenH * 0.016))
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Text {
                        text: "Quick Controls"
                        color: root.theme.text
                        font.family: root.theme.fontSans
                        font.pixelSize: root.fontPx
                        font.weight: Font.DemiBold
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }

                Rectangle {
                    width: Math.max(24, Math.round(root.screenH * 0.025))
                    height: width
                    radius: width / 2
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    color: closeMa.containsMouse ? root.theme.surfaceLight : root.theme.transparent
                    Text {
                        anchors.centerIn: parent
                        text: "󰅖"
                        color: closeMa.containsMouse ? root.theme.text : root.theme.textDim
                        font.family: root.theme.fontMono
                        font.pixelSize: Math.max(11, Math.round(root.screenH * 0.013))
                    }
                    MouseArea {
                        id: closeMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.closeRequested()
                    }
                }
            }

            // Volume slider row
            Row {
                width: parent.width
                spacing: root.theme.grid(1.2, root.screenH)

                Rectangle {
                    width: Math.max(30, Math.round(root.screenH * 0.03))
                    height: width
                    radius: width / 2
                    color: muteMa.containsMouse ? root.theme.surfaceHover : root.theme.surfaceLight
                    anchors.verticalCenter: parent.verticalCenter

                    Text {
                        anchors.centerIn: parent
                        text: root.muted || root.volPct === 0 ? "󰖁" : "󰕾"
                        color: root.muted ? root.theme.error : root.theme.accentBright
                        font.family: root.theme.fontMono
                        font.pixelSize: Math.max(13, Math.round(root.screenH * 0.015))
                    }
                    MouseArea {
                        id: muteMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.runCtl(["--mute-toggle"])
                    }
                }

                Item {
                    id: volTrackWrap
                    width: parent.width - Math.max(30, Math.round(root.screenH * 0.03)) - volValLbl.width - root.theme.grid(2.4, root.screenH)
                    height: Math.max(26, Math.round(root.screenH * 0.026))
                    anchors.verticalCenter: parent.verticalCenter

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width
                        height: Math.max(6, root.theme.px(6, root.screenH))
                        radius: height / 2
                        color: root.theme.surfaceLight

                        Rectangle {
                            width: Math.max(height, Math.round(parent.width * Math.min(100, Math.max(0, root.volPct)) / 100.0))
                            height: parent.height
                            radius: height / 2
                            color: root.muted ? root.theme.textMuted : root.theme.accent
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        function updateFromMouse(mx) {
                            const pct = Math.round(Math.min(100, Math.max(0, (mx / width) * 100)));
                            root.volPct = pct;
                            root.runCtl(["--vol", String(pct)]);
                        }
                        onPressed: mouse => updateFromMouse(mouse.x)
                        onPositionChanged: mouse => { if (pressed) updateFromMouse(mouse.x); }
                    }
                }

                Text {
                    id: volValLbl
                    width: Math.max(34, Math.round(root.screenH * 0.034))
                    horizontalAlignment: Text.AlignRight
                    text: root.volPct + "%"
                    color: root.theme.textDim
                    font.family: root.theme.fontSans
                    font.pixelSize: root.smallPx
                    anchors.verticalCenter: parent.verticalCenter
                }
            }

            // Brightness slider row
            Row {
                width: parent.width
                spacing: root.theme.grid(1.2, root.screenH)

                Rectangle {
                    width: Math.max(30, Math.round(root.screenH * 0.03))
                    height: width
                    radius: width / 2
                    color: root.theme.surfaceLight
                    anchors.verticalCenter: parent.verticalCenter

                    Text {
                        anchors.centerIn: parent
                        text: "󰃟"
                        color: root.theme.accentBright
                        font.family: root.theme.fontMono
                        font.pixelSize: Math.max(13, Math.round(root.screenH * 0.015))
                    }
                }

                Item {
                    width: volTrackWrap.width
                    height: volTrackWrap.height
                    anchors.verticalCenter: parent.verticalCenter

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width
                        height: Math.max(6, root.theme.px(6, root.screenH))
                        radius: height / 2
                        color: root.theme.surfaceLight

                        Rectangle {
                            width: Math.max(height, Math.round(parent.width * Math.min(100, Math.max(5, root.brightPct)) / 100.0))
                            height: parent.height
                            radius: height / 2
                            color: root.theme.accentBright
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        function updateFromMouse(mx) {
                            const pct = Math.round(Math.min(100, Math.max(5, (mx / width) * 100)));
                            root.brightPct = pct;
                            root.runCtl(["--brightness", String(pct)]);
                        }
                        onPressed: mouse => updateFromMouse(mouse.x)
                        onPositionChanged: mouse => { if (pressed) updateFromMouse(mouse.x); }
                    }
                }

                Text {
                    width: volValLbl.width
                    horizontalAlignment: Text.AlignRight
                    text: root.brightPct + "%"
                    color: root.theme.textDim
                    font.family: root.theme.fontSans
                    font.pixelSize: root.smallPx
                    anchors.verticalCenter: parent.verticalCenter
                }
            }

            // Bluetooth & Do Not Disturb toggles
            Row {
                width: parent.width
                spacing: root.theme.grid(1, root.screenH)

                // Bluetooth tile
                Rectangle {
                    width: (parent.width - parent.spacing) / 2
                    height: Math.max(44, Math.round(root.screenH * 0.046))
                    radius: Math.max(10, root.cornerR * 0.65)
                    color: root.btPowered ? root.theme.accent : (btMa.containsMouse ? root.theme.surfaceHover : root.theme.surfaceLight)
                    border.width: 1
                    border.color: root.btPowered ? root.theme.accentBright : root.theme.border
                    Behavior on color { ColorAnimation { duration: 120 } }

                    Row {
                        anchors.fill: parent
                        anchors.margins: root.theme.grid(1, root.screenH)
                        spacing: root.theme.grid(0.8, root.screenH)

                        Text {
                            text: root.btPowered ? "󰂯" : "󰂲"
                            color: root.btPowered ? root.theme.onAccent : root.theme.textDim
                            font.family: root.theme.fontMono
                            font.pixelSize: Math.max(14, Math.round(root.screenH * 0.016))
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - Math.round(root.screenH * 0.028)
                            Text {
                                text: "Bluetooth"
                                color: root.btPowered ? root.theme.onAccent : root.theme.text
                                font.family: root.theme.fontSans
                                font.pixelSize: root.smallPx
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                                width: parent.width
                            }
                            Text {
                                text: root.btPowered ? (root.btDevice !== "" ? root.btDevice : "On") : "Off"
                                color: root.btPowered ? root.theme.onAccent : root.theme.textMuted
                                font.family: root.theme.fontSans
                                font.pixelSize: Math.max(9, root.smallPx - 1)
                                elide: Text.ElideRight
                                width: parent.width
                            }
                        }
                    }

                    MouseArea {
                        id: btMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.runCtl(["--bt-toggle"])
                    }
                }

                // Do Not Disturb tile
                Rectangle {
                    width: (parent.width - parent.spacing) / 2
                    height: Math.max(44, Math.round(root.screenH * 0.046))
                    radius: Math.max(10, root.cornerR * 0.65)
                    color: root.dnd ? root.theme.accent : (dndMa.containsMouse ? root.theme.surfaceHover : root.theme.surfaceLight)
                    border.width: 1
                    border.color: root.dnd ? root.theme.accentBright : root.theme.border
                    Behavior on color { ColorAnimation { duration: 120 } }

                    Row {
                        anchors.fill: parent
                        anchors.margins: root.theme.grid(1, root.screenH)
                        spacing: root.theme.grid(0.8, root.screenH)

                        Text {
                            text: root.dnd ? "󰂛" : "󰂚"
                            color: root.dnd ? root.theme.onAccent : root.theme.textDim
                            font.family: root.theme.fontMono
                            font.pixelSize: Math.max(14, Math.round(root.screenH * 0.016))
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - Math.round(root.screenH * 0.028)
                            Text {
                                text: "DND"
                                color: root.dnd ? root.theme.onAccent : root.theme.text
                                font.family: root.theme.fontSans
                                font.pixelSize: root.smallPx
                                font.weight: Font.DemiBold
                            }
                            Text {
                                text: root.dnd ? "On" : "Off"
                                color: root.dnd ? root.theme.onAccent : root.theme.textMuted
                                font.family: root.theme.fontSans
                                font.pixelSize: Math.max(9, root.smallPx - 1)
                            }
                        }
                    }

                    MouseArea {
                        id: dndMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.runCtl(["--dnd-toggle"])
                    }
                }
            }

            // Power Profile & Always-On Caffeine row
            Row {
                width: parent.width
                spacing: root.theme.grid(1, root.screenH)

                Rectangle {
                    width: (parent.width - parent.spacing) / 2
                    height: Math.max(44, Math.round(root.screenH * 0.046))
                    radius: Math.max(10, root.cornerR * 0.65)
                    color: root.powerProfile === "performance" ? root.theme.accent : (pwrMa.containsMouse ? root.theme.surfaceHover : root.theme.surfaceLight)
                    border.width: 1
                    border.color: root.powerProfile === "performance" ? root.theme.accentBright : root.theme.border
                    Behavior on color { ColorAnimation { duration: 120 } }

                    Row {
                        anchors.fill: parent
                        anchors.margins: root.theme.grid(1, root.screenH)
                        spacing: root.theme.grid(0.8, root.screenH)

                        Text {
                            text: root.powerProfile === "performance" ? "󰓅" : (root.powerProfile === "power-saver" ? "󰌪" : "󰾅")
                            color: root.powerProfile === "performance" ? root.theme.onAccent : root.theme.accentBright
                            font.family: root.theme.fontMono
                            font.pixelSize: Math.max(14, Math.round(root.screenH * 0.016))
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - Math.round(root.screenH * 0.028)
                            Text {
                                text: "Power"
                                color: root.powerProfile === "performance" ? root.theme.onAccent : root.theme.text
                                font.family: root.theme.fontSans
                                font.pixelSize: root.smallPx
                                font.weight: Font.DemiBold
                            }
                            Text {
                                text: root.powerProfile === "power-saver" ? "Saver" : (root.powerProfile === "performance" ? "Perf" : "Balanced")
                                color: root.powerProfile === "performance" ? root.theme.onAccent : root.theme.textMuted
                                font.family: root.theme.fontSans
                                font.pixelSize: Math.max(9, root.smallPx - 1)
                            }
                        }
                    }

                    MouseArea {
                        id: pwrMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.runCtl(["--power-cycle"])
                    }
                }

                Rectangle {
                    width: (parent.width - parent.spacing) / 2
                    height: Math.max(44, Math.round(root.screenH * 0.046))
                    radius: Math.max(10, root.cornerR * 0.65)
                    color: root.caffeine ? root.theme.accent : (cafMa.containsMouse ? root.theme.surfaceHover : root.theme.surfaceLight)
                    border.width: 1
                    border.color: root.caffeine ? root.theme.accentBright : root.theme.border
                    Behavior on color { ColorAnimation { duration: 120 } }

                    Row {
                        anchors.fill: parent
                        anchors.margins: root.theme.grid(1, root.screenH)
                        spacing: root.theme.grid(0.8, root.screenH)

                        Text {
                            text: root.caffeine ? "󰅶" : "󰾪"
                            color: root.caffeine ? root.theme.onAccent : root.theme.textDim
                            font.family: root.theme.fontMono
                            font.pixelSize: Math.max(14, Math.round(root.screenH * 0.016))
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - Math.round(root.screenH * 0.028)
                            Text {
                                text: "Awake"
                                color: root.caffeine ? root.theme.onAccent : root.theme.text
                                font.family: root.theme.fontSans
                                font.pixelSize: root.smallPx
                                font.weight: Font.DemiBold
                            }
                            Text {
                                text: root.caffeine ? "On" : "Off"
                                color: root.caffeine ? root.theme.onAccent : root.theme.textMuted
                                font.family: root.theme.fontSans
                                font.pixelSize: Math.max(9, root.smallPx - 1)
                            }
                        }
                    }

                    MouseArea {
                        id: cafMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.runCtl(["--caffeine-toggle"])
                    }
                }
            }

            // Call Microphone Mute Quick Toggle
            Rectangle {
                width: parent.width
                height: Math.max(38, Math.round(root.screenH * 0.040))
                radius: Math.max(10, root.cornerR * 0.65)
                color: root.micMuted ? root.theme.surfaceHover : root.theme.surfaceLight
                border.width: 1
                border.color: root.micMuted ? root.theme.error : root.theme.border
                Behavior on color { ColorAnimation { duration: 120 } }

                Row {
                    anchors.fill: parent
                    anchors.margins: root.theme.grid(1, root.screenH)
                    spacing: root.theme.grid(0.9, root.screenH)

                    Text {
                        text: root.micMuted ? "󰍭" : "󰍬"
                        color: root.micMuted ? root.theme.error : root.theme.accentBright
                        font.family: root.theme.fontMono
                        font.pixelSize: Math.max(14, Math.round(root.screenH * 0.016))
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Text {
                        text: root.micMuted ? "Microphone Muted" : "Microphone Live"
                        color: root.theme.text
                        font.family: root.theme.fontSans
                        font.pixelSize: root.smallPx
                        font.weight: Font.DemiBold
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Text {
                        text: root.micMuted ? "Tap to Unmute" : "Tap to Mute"
                        color: root.theme.textMuted
                        font.family: root.theme.fontSans
                        font.pixelSize: Math.max(9, root.smallPx - 1)
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.runCtl(["--mic-toggle"])
                }
            }

            // Active idle inhibitor status banner
            Rectangle {
                visible: root.activeInhibitors !== ""
                width: parent.width
                height: Math.max(28, Math.round(root.screenH * 0.030))
                radius: Math.max(0, root.cornerR * 0.55)
                color: root.theme.surfaceLight
                border.width: 1
                border.color: root.theme.border

                Row {
                    anchors.fill: parent
                    anchors.leftMargin: root.theme.grid(1, root.screenH)
                    anchors.rightMargin: root.theme.grid(1, root.screenH)
                    spacing: root.theme.grid(0.8, root.screenH)

                    Text {
                        text: "󰅶"
                        color: root.theme.accentBright
                        font.family: root.theme.fontMono
                        font.pixelSize: root.smallPx
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Text {
                        width: parent.width - 28
                        text: "Idle inhibited: " + root.activeInhibitors
                        color: root.theme.textDim
                        font.family: root.theme.fontSans
                        font.pixelSize: Math.max(9, root.smallPx - 1)
                        elide: Text.ElideRight
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }
            }
        }
    }
}
