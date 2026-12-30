// SystemButtons.qml — Bottom-right keyboard layout pill ("EN") and round Sleep / Restart / Power buttons with two-click confirm.
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io

Item {
    id: root
    required property var theme
    required property real screenH
    property string layoutCode: "EN"
    property bool previewMode: false
    property bool controlsOpen: false
    signal controlsClicked()

    // Pending confirmation ("reboot" | "poweroff" | "")
    property string confirmAction: ""

    readonly property real btnSize: Math.max(34, Math.round(root.screenH * 0.040))
    readonly property real edgeMargin: Math.round(root.screenH * 0.03)

    anchors.bottom: parent.bottom
    anchors.right: parent.right
    anchors.bottomMargin: edgeMargin
    anchors.rightMargin: edgeMargin

    width: dockRow.implicitWidth
    height: btnSize

    Timer {
        id: confirmResetTimer
        interval: 4000
        onTriggered: root.confirmAction = ""
    }

    Process {
        id: layoutSwitchProc
        command: ["hyprctl", "switchxkblayout", "all", "next"]
        onExited: layoutPollProc.running = true
    }

    Process {
        id: layoutPollProc
        command: [root.theme.lockDir + "/scripts/sys-status"]
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                try {
                    const obj = JSON.parse(this.text.trim());
                    if (obj.layout) root.layoutCode = obj.layout;
                } catch (e) {}
            }
        }
    }

    function requestPower(action) {
        if (root.confirmAction === action) {
            root.confirmAction = "";
            confirmResetTimer.stop();
            if (!root.previewMode) {
                Quickshell.execDetached(["systemctl", action]);
            }
        } else {
            root.confirmAction = action;
            confirmResetTimer.restart();
        }
    }

    Row {
        id: dockRow
        spacing: root.theme.grid(1, root.screenH)

        // Two-click confirmation badge when Restart or Power clicked once
        Rectangle {
            visible: root.confirmAction !== ""
            height: root.btnSize
            width: confirmTxt.implicitWidth + root.theme.grid(3, root.screenH)
            radius: Math.max(5, Math.round(root.theme.px(6, root.screenH)))
            color: root.theme.surfaceHover
            border.width: 1
            border.color: root.theme.error
            anchors.verticalCenter: parent.verticalCenter

            Text {
                id: confirmTxt
                anchors.centerIn: parent
                text: root.confirmAction === "poweroff" ? "Click Power again to shut down" : "Click Restart again to reboot"
                color: root.theme.error
                font.family: root.theme.fontSans
                font.pixelSize: Math.max(11, Math.round(root.screenH * 0.013))
                font.weight: Font.Medium
            }
        }

        // Quick Controls (Volume / Brightness / BT / DND) button
        Item {
            width: root.btnSize
            height: root.btnSize
            scale: ctlMa.pressed ? 0.96 : (ctlMa.containsMouse ? 1.05 : 1.0)
            Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

            MultiEffect {
                source: ctlPill
                anchors.fill: ctlPill
                visible: root.theme.isPurple
                shadowEnabled: true
                shadowColor: root.theme.glow
                shadowBlur: 0.80
            }

            Rectangle {
                id: ctlPill
                anchors.fill: parent
                radius: Math.max(5, Math.round(root.theme.px(6, root.screenH)))
                color: (root.controlsOpen || ctlMa.containsMouse) ? root.theme.surfaceHover : root.theme.surface
                border.width: 1
                border.color: (root.controlsOpen || ctlMa.containsMouse) ? root.theme.borderTyping : root.theme.border
                Behavior on color { ColorAnimation { duration: 120 } }

                Text {
                    anchors.centerIn: parent
                    text: "󰒓"
                    color: root.controlsOpen ? root.theme.accentBright : root.theme.text
                    font.family: root.theme.fontMono
                    font.pixelSize: Math.max(14, Math.round(root.btnSize * 0.42))
                }
            }

            MouseArea {
                id: ctlMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.controlsClicked()
            }
        }

        // Keyboard layout ("EN") pill
        Item {
            width: Math.round(root.btnSize * 1.28)
            height: root.btnSize
            scale: langMa.pressed ? 0.96 : (langMa.containsMouse ? 1.05 : 1.0)
            Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

            MultiEffect {
                source: langPill
                anchors.fill: langPill
                visible: root.theme.isPurple
                shadowEnabled: true
                shadowColor: root.theme.glow
                shadowBlur: 0.80
            }

            Rectangle {
                id: langPill
                anchors.fill: parent
                radius: Math.max(5, Math.round(root.theme.px(6, root.screenH)))
                color: langMa.containsMouse ? root.theme.surfaceHover : root.theme.surface
                border.width: 1
                border.color: langMa.containsMouse ? root.theme.borderTyping : root.theme.border
                Behavior on color { ColorAnimation { duration: 120 } }

                Text {
                    anchors.centerIn: parent
                    text: root.layoutCode
                    color: root.theme.text
                    font.family: root.theme.fontSans
                    font.pixelSize: Math.max(12, Math.round(root.screenH * 0.014))
                    font.weight: Font.DemiBold
                }
            }

            MouseArea {
                id: langMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: layoutSwitchProc.running = true
            }
        }

        // Display Screen Off (DPMS) button
        Item {
            width: root.btnSize
            height: root.btnSize
            scale: dpmsMa.pressed ? 0.96 : (dpmsMa.containsMouse ? 1.05 : 1.0)
            Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

            MultiEffect {
                source: dpmsPill
                anchors.fill: dpmsPill
                visible: root.theme.isPurple
                shadowEnabled: true
                shadowColor: root.theme.glow
                shadowBlur: 0.80
            }

            Rectangle {
                id: dpmsPill
                anchors.fill: parent
                radius: Math.max(5, Math.round(root.theme.px(6, root.screenH)))
                color: dpmsMa.containsMouse ? root.theme.surfaceHover : root.theme.surface
                border.width: 1
                border.color: dpmsMa.containsMouse ? root.theme.borderTyping : root.theme.border
                Behavior on color { ColorAnimation { duration: 120 } }

                Text {
                    anchors.centerIn: parent
                    text: "󰛩"
                    color: root.theme.text
                    font.family: root.theme.fontMono
                    font.pixelSize: Math.max(14, Math.round(root.btnSize * 0.42))
                }
            }

            MouseArea {
                id: dpmsMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: if (!root.previewMode) Quickshell.execDetached([root.theme.lockDir + "/scripts/dpms-ctl", "off"])
            }
        }

        // Sleep (moon) button
        Item {
            width: root.btnSize
            height: root.btnSize
            scale: sleepMa.pressed ? 0.96 : (sleepMa.containsMouse ? 1.05 : 1.0)
            Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

            MultiEffect {
                source: sleepPill
                anchors.fill: sleepPill
                visible: root.theme.isPurple
                shadowEnabled: true
                shadowColor: root.theme.glow
                shadowBlur: 0.80
            }

            Rectangle {
                id: sleepPill
                anchors.fill: parent
                radius: Math.max(5, Math.round(root.theme.px(6, root.screenH)))
                color: sleepMa.containsMouse ? root.theme.surfaceHover : root.theme.surface
                border.width: 1
                border.color: sleepMa.containsMouse ? root.theme.borderTyping : root.theme.border
                Behavior on color { ColorAnimation { duration: 120 } }

                Text {
                    anchors.centerIn: parent
                    text: "󰖔"
                    color: root.theme.text
                    font.family: root.theme.fontMono
                    font.pixelSize: Math.max(14, Math.round(root.btnSize * 0.42))
                }
            }

            MouseArea {
                id: sleepMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: if (!root.previewMode) Quickshell.execDetached(["systemctl", "suspend"])
            }
        }

        // Restart button (2-click confirm)
        Item {
            width: root.btnSize
            height: root.btnSize
            scale: rebootMa.pressed ? 0.96 : (rebootMa.containsMouse ? 1.05 : 1.0)
            Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

            MultiEffect {
                source: rebootPill
                anchors.fill: rebootPill
                visible: root.theme.isPurple
                shadowEnabled: true
                shadowColor: root.confirmAction === "reboot" ? root.theme.error : root.theme.glow
                shadowBlur: 0.80
            }

            Rectangle {
                id: rebootPill
                anchors.fill: parent
                radius: Math.max(5, Math.round(root.theme.px(6, root.screenH)))
                color: rebootMa.containsMouse ? root.theme.surfaceHover : root.theme.surface
                border.width: root.confirmAction === "reboot" ? 2 : 1
                border.color: root.confirmAction === "reboot" ? root.theme.error : (rebootMa.containsMouse ? root.theme.borderTyping : root.theme.border)
                Behavior on color { ColorAnimation { duration: 120 } }

                Text {
                    anchors.centerIn: parent
                    text: "󰜉"
                    color: root.confirmAction === "reboot" ? root.theme.error : root.theme.text
                    font.family: root.theme.fontMono
                    font.pixelSize: Math.max(14, Math.round(root.btnSize * 0.42))
                }
            }

            MouseArea {
                id: rebootMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.requestPower("reboot")
            }
        }

        // Power button (2-click confirm)
        Item {
            width: root.btnSize
            height: root.btnSize
            scale: powerMa.pressed ? 0.96 : (powerMa.containsMouse ? 1.05 : 1.0)
            Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

            MultiEffect {
                source: powerPill
                anchors.fill: powerPill
                visible: root.theme.isPurple
                shadowEnabled: true
                shadowColor: root.confirmAction === "poweroff" ? root.theme.error : root.theme.glow
                shadowBlur: 0.80
            }

            Rectangle {
                id: powerPill
                anchors.fill: parent
                radius: Math.max(5, Math.round(root.theme.px(6, root.screenH)))
                color: powerMa.containsMouse ? root.theme.surfaceHover : root.theme.surface
                border.width: root.confirmAction === "poweroff" ? 2 : 1
                border.color: root.confirmAction === "poweroff" ? root.theme.error : (powerMa.containsMouse ? root.theme.borderTyping : root.theme.border)
                Behavior on color { ColorAnimation { duration: 120 } }

                Text {
                    anchors.centerIn: parent
                    text: "⏻"
                    color: root.confirmAction === "poweroff" ? root.theme.error : root.theme.text
                    font.family: root.theme.fontMono
                    font.pixelSize: Math.max(14, Math.round(root.btnSize * 0.42))
                }
            }

            MouseArea {
                id: powerMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.requestPower("poweroff")
            }
        }
    }
}
