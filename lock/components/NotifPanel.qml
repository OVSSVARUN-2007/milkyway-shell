// NotifPanel.qml — Top-left interactive Notification Center drawer with DND toggle, item dismiss, and Clear All.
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
    signal notificationsUpdated()

    property bool dnd: false
    property bool privacy: root.theme.notifPrivacy
    property int totalCount: 0
    property var items: []

    readonly property real panelW: Math.max(310, Math.round(root.screenW * 0.25))
    readonly property real edgeMargin: Math.round(root.screenH * 0.03)
    readonly property real pillH: Math.max(32, Math.round(root.screenH * 0.038))
    readonly property real cornerR: root.theme.isWaybar ? Math.max(0, root.theme.px(root.theme.cardRadiusPx, root.screenH)) : (root.theme.isBlue ? Math.max(10, root.theme.px(12, root.screenH)) : Math.max(14, root.theme.px(18, root.screenH)))
    readonly property real fontPx: Math.max(12, Math.round(root.screenH * 0.0135))
    readonly property real smallPx: Math.max(10, Math.round(root.screenH * 0.0115))
    readonly property real listH: Math.min(Math.round(root.screenH * 0.36), Math.max(76, root.items.length * Math.round(root.screenH * 0.072)))

    anchors.top: parent.top
    anchors.left: parent.left
    anchors.topMargin: root.edgeMargin + root.pillH + root.theme.grid(1.5, root.screenH)
    anchors.leftMargin: root.edgeMargin
    width: panelW
    height: visible ? panelCard.implicitHeight : 0
    visible: opacity > 0.01
    opacity: root.open ? 1.0 : 0.0
    scale: root.open ? 1.0 : 0.96
    transformOrigin: Item.TopLeft

    Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
    Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

    onOpenChanged: {
        if (root.open) {
            runCtl(["--list"]);
        }
    }

    function runCtl(args) {
        if (ctlProc.running) return;
        ctlProc.command = [root.theme.lockDir + "/scripts/notifs-ctl"].concat(args);
        ctlProc.running = true;
    }

    Process {
        id: ctlProc
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                try {
                    const obj = JSON.parse(this.text.trim());
                    root.totalCount = obj.count || 0;
                    root.dnd = !!obj.dnd;
                    if (obj.privacy !== undefined) root.privacy = !!obj.privacy;
                    root.items = obj.items || [];
                } catch (e) {}
                root.notificationsUpdated();
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        onClicked: {}
    }

    MultiEffect {
        source: panelCard
        anchors.fill: panelCard
        visible: root.theme.isPurple
        shadowEnabled: true
        shadowColor: root.theme.glow
        shadowBlur: 0.95
    }

    Rectangle {
        id: panelCard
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
            spacing: root.theme.grid(1.25, root.screenH)

            // Header bar: title, DND switch, Clear All, Close
            Item {
                width: parent.width
                height: Math.max(28, Math.round(root.screenH * 0.03))

                Row {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: root.theme.grid(1, root.screenH)

                    Text {
                        text: root.dnd ? "󰂛" : (root.totalCount > 0 ? "󱅫" : "󰂚")
                        color: root.dnd ? root.theme.textMuted : root.theme.accentBright
                        font.family: root.theme.fontMono
                        font.pixelSize: Math.max(14, Math.round(root.screenH * 0.017))
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Text {
                        text: "Notifications"
                        color: root.theme.text
                        font.family: root.theme.fontSans
                        font.pixelSize: root.fontPx
                        font.weight: Font.DemiBold
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }

                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: root.theme.grid(0.75, root.screenH)

                    // Privacy hide/show toggle
                    Rectangle {
                        width: privLbl.implicitWidth + root.theme.grid(1.8, root.screenH)
                        height: Math.max(24, Math.round(root.screenH * 0.025))
                        radius: height / 2
                        anchors.verticalCenter: parent.verticalCenter
                        color: root.privacy ? root.theme.accent : (privMa.containsMouse ? root.theme.surfaceHover : root.theme.surfaceLight)
                        border.width: 1
                        border.color: root.privacy ? root.theme.accentBright : root.theme.border
                        Behavior on color { ColorAnimation { duration: 120 } }

                        Text {
                            id: privLbl
                            anchors.centerIn: parent
                            text: root.privacy ? "Private" : "Preview"
                            color: root.privacy ? root.theme.onAccent : root.theme.textDim
                            font.family: root.theme.fontSans
                            font.pixelSize: Math.max(10, root.smallPx - 1)
                            font.weight: Font.Medium
                        }
                        MouseArea {
                            id: privMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.runCtl(["--privacy-toggle"])
                        }
                    }

                    // DND quick toggle
                    Rectangle {
                        width: dndLbl.implicitWidth + root.theme.grid(2, root.screenH)
                        height: Math.max(24, Math.round(root.screenH * 0.025))
                        radius: height / 2
                        anchors.verticalCenter: parent.verticalCenter
                        color: root.dnd ? root.theme.accent : (dndMa.containsMouse ? root.theme.surfaceHover : root.theme.surfaceLight)
                        border.width: 1
                        border.color: root.dnd ? root.theme.accentBright : root.theme.border
                        Behavior on color { ColorAnimation { duration: 120 } }

                        Text {
                            id: dndLbl
                            anchors.centerIn: parent
                            text: root.dnd ? "DND On" : "DND"
                            color: root.dnd ? root.theme.onAccent : root.theme.textDim
                            font.family: root.theme.fontSans
                            font.pixelSize: Math.max(10, root.smallPx - 1)
                            font.weight: Font.Medium
                        }
                        MouseArea {
                            id: dndMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.runCtl(["--dnd-toggle"])
                        }
                    }

                    // Clear all button
                    Rectangle {
                        visible: root.items.length > 0 || root.totalCount > 0
                        width: clrLbl.implicitWidth + root.theme.grid(2, root.screenH)
                        height: Math.max(24, Math.round(root.screenH * 0.025))
                        radius: height / 2
                        anchors.verticalCenter: parent.verticalCenter
                        color: clrMa.containsMouse ? root.theme.surfaceHover : root.theme.surfaceLight
                        border.width: 1
                        border.color: clrMa.containsMouse ? root.theme.error : root.theme.border
                        Behavior on color { ColorAnimation { duration: 120 } }

                        Text {
                            id: clrLbl
                            anchors.centerIn: parent
                            text: "Clear"
                            color: clrMa.containsMouse ? root.theme.error : root.theme.textDim
                            font.family: root.theme.fontSans
                            font.pixelSize: Math.max(10, root.smallPx - 1)
                            font.weight: Font.Medium
                        }
                        MouseArea {
                            id: clrMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.runCtl(["--clear"])
                        }
                    }

                    // Close button
                    Rectangle {
                        width: Math.max(26, Math.round(root.screenH * 0.026))
                        height: width
                        radius: width / 2
                        color: closeMa.containsMouse ? root.theme.surfaceLight : root.theme.transparent
                        Text {
                            anchors.centerIn: parent
                            text: "󰅖"
                            color: closeMa.containsMouse ? root.theme.text : root.theme.textDim
                            font.family: root.theme.fontMono
                            font.pixelSize: Math.max(12, Math.round(root.screenH * 0.013))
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
            }

            // Empty state
            Item {
                visible: root.items.length === 0
                width: parent.width
                height: Math.max(64, Math.round(root.screenH * 0.075))

                Column {
                    anchors.centerIn: parent
                    spacing: 4
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: root.totalCount > 0 ? (root.totalCount + " unread notification" + (root.totalCount === 1 ? "" : "s")) : "No notifications"
                        color: root.theme.textDim
                        font.family: root.theme.fontSans
                        font.pixelSize: root.fontPx
                        font.weight: Font.Medium
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        visible: root.dnd
                        text: "Do Not Disturb is active"
                        color: root.theme.textMuted
                        font.family: root.theme.fontSans
                        font.pixelSize: root.smallPx
                    }
                }
            }

            // Notification list
            ListView {
                id: notifList
                visible: root.items.length > 0
                width: parent.width
                height: root.listH
                clip: true
                spacing: Math.max(6, root.theme.px(6, root.screenH))
                model: root.items

                delegate: Rectangle {
                    required property var modelData
                    width: notifList.width
                    implicitHeight: cardInner.implicitHeight + root.theme.grid(1.6, root.screenH)
                    height: implicitHeight
                    radius: Math.max(8, root.cornerR * 0.55)
                    color: root.theme.surfaceLight
                    border.width: 1
                    border.color: (!root.privacy && modelData.urgency === "critical") ? root.theme.error : root.theme.border

                    Column {
                        id: cardInner
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: root.theme.grid(1.1, root.screenH)
                        spacing: 3

                        Item {
                            width: parent.width
                            height: appLbl.implicitHeight

                            Text {
                                id: appLbl
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                text: (!root.privacy && modelData.urgency === "critical" ? "󰀦 " : "") + (modelData.app || "Notification")
                                color: (!root.privacy && modelData.urgency === "critical") ? root.theme.error : root.theme.accentBright
                                font.family: root.theme.fontSans
                                font.pixelSize: Math.max(10, root.smallPx - 1)
                                font.weight: Font.DemiBold
                            }

                            Row {
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: root.theme.grid(0.75, root.screenH)

                                Text {
                                    visible: !!modelData.time
                                    text: modelData.time || ""
                                    color: root.theme.textMuted
                                    font.family: root.theme.fontSans
                                    font.pixelSize: Math.max(9, root.smallPx - 1)
                                    anchors.verticalCenter: parent.verticalCenter
                                }

                                Text {
                                    text: "󰅖"
                                    color: dismissMa.containsMouse ? root.theme.error : root.theme.textMuted
                                    font.family: root.theme.fontMono
                                    font.pixelSize: Math.max(10, root.smallPx)
                                    anchors.verticalCenter: parent.verticalCenter

                                    MouseArea {
                                        id: dismissMa
                                        anchors.fill: parent
                                        anchors.margins: -4
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.runCtl(["--dismiss", modelData.id])
                                    }
                                }
                            }
                        }

                        Text {
                            visible: root.privacy || (!!modelData.summary && modelData.summary !== modelData.app)
                            width: parent.width
                            text: root.privacy ? "Hidden content" : (modelData.summary || "")
                            color: root.privacy ? root.theme.textMuted : root.theme.text
                            font.family: root.theme.fontSans
                            font.pixelSize: root.fontPx
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }

                        Text {
                            visible: !root.privacy && !!modelData.body
                            width: parent.width
                            text: modelData.body || ""
                            color: root.theme.textDim
                            font.family: root.theme.fontSans
                            font.pixelSize: root.smallPx
                            wrapMode: Text.Wrap
                            maximumLineCount: 2
                            elide: Text.ElideRight
                        }
                    }
                }
            }
        }
    }
}
