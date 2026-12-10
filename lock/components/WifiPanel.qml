// WifiPanel.qml — Interactive Wi-Fi scanner, passphrase prompt, and connect/disconnect popover anchored above bottom-left status pill.
import QtQuick
import QtQuick.Effects
import Quickshell.Io

FocusScope {
    id: root
    required property var theme
    required property real screenH
    required property real screenW
    required property bool open

    signal closeRequested()
    signal networkChanged()

    property bool radioEnabled: true
    property bool busy: false
    property string statusMsg: ""
    property bool statusError: false
    property var networks: []
    property string promptSsid: ""
    property bool showPassphrase: false

    readonly property bool passphraseOpen: root.open && root.promptSsid !== ""
    readonly property real panelW: Math.max(300, Math.round(root.screenW * 0.24))
    readonly property real edgeMargin: Math.round(root.screenH * 0.03)
    readonly property real pillH: Math.max(32, Math.round(root.screenH * 0.038))
    readonly property real cornerR: root.theme.isWaybar ? Math.max(8, root.theme.px(root.theme.cardRadiusPx, root.screenH)) : (root.theme.isBlue ? Math.max(10, root.theme.px(12, root.screenH)) : Math.max(14, root.theme.px(18, root.screenH)))
    readonly property real fontPx: Math.max(12, Math.round(root.screenH * 0.0135))
    readonly property real smallPx: Math.max(10, Math.round(root.screenH * 0.0115))
    readonly property real listH: Math.min(Math.round(root.screenH * 0.30), Math.max(88, root.networks.length * Math.round(root.screenH * 0.044)))

    anchors.bottom: parent.bottom
    anchors.left: parent.left
    anchors.bottomMargin: root.edgeMargin + root.pillH + root.theme.grid(1.5, root.screenH)
    anchors.leftMargin: root.edgeMargin
    width: panelW
    height: visible ? panelCard.implicitHeight : 0
    visible: opacity > 0.01
    opacity: root.open ? 1.0 : 0.0
    scale: root.open ? 1.0 : 0.96
    transformOrigin: Item.BottomLeft

    Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
    Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

    onOpenChanged: {
        if (root.open) {
            root.statusMsg = "";
            root.statusError = false;
            root.promptSsid = "";
            wifiPassInput.text = "";
            refreshList(false);
        } else {
            root.promptSsid = "";
            wifiPassInput.text = "";
        }
    }

    function refreshList(rescan) {
        if (listProc.running) return;
        root.busy = true;
        listProc.command = rescan
            ? [root.theme.lockDir + "/scripts/wifi-ctl", "--list", "--rescan"]
            : [root.theme.lockDir + "/scripts/wifi-ctl", "--list"];
        listProc.running = true;
    }

    function startConnect(ssid, passphrase) {
        if (actionProc.running || !ssid) return;
        root.busy = true;
        root.statusError = false;
        root.statusMsg = "Connecting to " + ssid + "...";
        actionProc.command = passphrase !== ""
            ? [root.theme.lockDir + "/scripts/wifi-ctl", "--connect", ssid, passphrase]
            : [root.theme.lockDir + "/scripts/wifi-ctl", "--connect", ssid];
        actionProc.running = true;
    }

    function startDisconnect(ssid) {
        if (actionProc.running || !ssid) return;
        root.busy = true;
        root.statusError = false;
        root.statusMsg = "Disconnecting...";
        actionProc.command = [root.theme.lockDir + "/scripts/wifi-ctl", "--disconnect", ssid];
        actionProc.running = true;
    }

    function toggleRadio() {
        if (actionProc.running) return;
        root.busy = true;
        root.statusError = false;
        root.promptSsid = "";
        const next = root.radioEnabled ? "off" : "on";
        actionProc.command = [root.theme.lockDir + "/scripts/wifi-ctl", "--radio", next];
        actionProc.running = true;
    }

    function focusPassphrase() {
        wifiPassInput.forceActiveFocus();
    }

    Process {
        id: listProc
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                root.busy = false;
                try {
                    const obj = JSON.parse(this.text.trim());
                    root.radioEnabled = !!obj.radio;
                    root.networks = obj.networks || [];
                } catch (e) {}
            }
        }
    }

    Process {
        id: actionProc
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                root.busy = false;
                try {
                    const res = JSON.parse(this.text.trim());
                    root.statusError = !res.ok;
                    root.statusMsg = res.message || "";
                    if (res.ok) {
                        root.promptSsid = "";
                        wifiPassInput.text = "";
                    }
                } catch (e) {
                    root.statusError = true;
                    root.statusMsg = "Network command failed";
                }
                root.refreshList(false);
                root.networkChanged();
            }
        }
    }

    // Consume panel clicks so background click-to-close never triggers inside the popover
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
        implicitHeight: cardCol.implicitHeight + root.theme.grid(3, root.screenH)
        radius: root.cornerR
        color: root.theme.panelBg
        border.width: 1
        border.color: root.theme.border

        Column {
            id: cardCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: root.theme.grid(1.5, root.screenH)
            spacing: root.theme.grid(1.25, root.screenH)

            // Header bar: Wi-Fi title, rescan, radio switch, close
            Item {
                width: parent.width
                height: Math.max(28, Math.round(root.screenH * 0.03))

                Row {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: root.theme.grid(1, root.screenH)

                    Text {
                        text: root.radioEnabled ? "󰤨" : "󰤭"
                        color: root.radioEnabled ? root.theme.accentBright : root.theme.textMuted
                        font.family: root.theme.fontMono
                        font.pixelSize: Math.max(14, Math.round(root.screenH * 0.017))
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Text {
                        text: "Wi-Fi Networks"
                        color: root.theme.text
                        font.family: root.theme.fontSans
                        font.pixelSize: root.fontPx
                        font.weight: Font.DemiBold
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Text {
                        visible: root.busy
                        text: "•••"
                        color: root.theme.accentBright
                        font.family: root.theme.fontSans
                        font.pixelSize: root.smallPx
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }

                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: root.theme.grid(0.75, root.screenH)

                    // Rescan button
                    Rectangle {
                        width: Math.max(26, Math.round(root.screenH * 0.026))
                        height: width
                        radius: width / 2
                        visible: root.radioEnabled
                        color: scanMa.containsMouse ? root.theme.surfaceLight : root.theme.transparent
                        scale: scanMa.pressed ? 0.94 : 1.0
                        Behavior on color { ColorAnimation { duration: 110 } }

                        Text {
                            anchors.centerIn: parent
                            text: "󰑐"
                            color: root.busy ? root.theme.accentBright : root.theme.textDim
                            font.family: root.theme.fontMono
                            font.pixelSize: Math.max(12, Math.round(root.screenH * 0.014))
                        }
                        MouseArea {
                            id: scanMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.refreshList(true)
                        }
                    }

                    // Radio toggle pill
                    Rectangle {
                        width: Math.max(40, Math.round(root.screenH * 0.038))
                        height: Math.max(22, Math.round(root.screenH * 0.021))
                        radius: height / 2
                        anchors.verticalCenter: parent.verticalCenter
                        color: root.radioEnabled ? root.theme.accent : root.theme.surfaceLight
                        border.width: 1
                        border.color: root.radioEnabled ? root.theme.accentBright : root.theme.border
                        Behavior on color { ColorAnimation { duration: 140 } }

                        Rectangle {
                            width: parent.height - 6
                            height: width
                            radius: width / 2
                            anchors.verticalCenter: parent.verticalCenter
                            x: root.radioEnabled ? parent.width - width - 3 : 3
                            color: root.theme.onAccent
                            Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.toggleRadio()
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

            // Status / error line
            Text {
                visible: root.statusMsg !== ""
                width: parent.width
                text: root.statusMsg
                color: root.statusError ? root.theme.error : root.theme.success
                font.family: root.theme.fontSans
                font.pixelSize: root.smallPx
                font.weight: Font.Medium
                wrapMode: Text.Wrap
            }

            // Inline passphrase drawer for secured unsaved Wi-Fi
            Rectangle {
                visible: root.passphraseOpen
                width: parent.width
                implicitHeight: passCol.implicitHeight + root.theme.grid(2, root.screenH)
                radius: Math.max(8, root.cornerR * 0.65)
                color: root.theme.surfaceHover
                border.width: 1
                border.color: root.theme.borderTyping

                Column {
                    id: passCol
                    anchors.fill: parent
                    anchors.margins: root.theme.grid(1, root.screenH)
                    spacing: root.theme.grid(1, root.screenH)

                    Text {
                        width: parent.width
                        elide: Text.ElideRight
                        text: "Connect to " + root.promptSsid
                        color: root.theme.text
                        font.family: root.theme.fontSans
                        font.pixelSize: root.smallPx
                        font.weight: Font.DemiBold
                    }

                    Rectangle {
                        width: parent.width
                        height: Math.max(32, Math.round(root.screenH * 0.034))
                        radius: root.theme.isBlue ? 8 : height / 2
                        color: root.theme.inputBg
                        border.width: 1
                        border.color: wifiPassInput.activeFocus ? root.theme.accentBright : root.theme.border

                        TextInput {
                            id: wifiPassInput
                            anchors.fill: parent
                            anchors.leftMargin: root.theme.grid(1.4, root.screenH)
                            anchors.rightMargin: eyeBtn.width + root.theme.grid(1, root.screenH)
                            verticalAlignment: TextInput.AlignVCenter
                            color: root.theme.text
                            font.family: root.theme.fontSans
                            font.pixelSize: root.fontPx
                            echoMode: root.showPassphrase ? TextInput.Normal : TextInput.Password
                            clip: true
                            onAccepted: {
                                if (text.length > 0) root.startConnect(root.promptSsid, text);
                            }
                            Keys.onEscapePressed: event => {
                                root.promptSsid = "";
                                wifiPassInput.text = "";
                                event.accepted = true;
                            }
                        }

                        Text {
                            visible: wifiPassInput.text.length === 0
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.left: parent.left
                            anchors.leftMargin: root.theme.grid(1.4, root.screenH)
                            text: "Wi-Fi password"
                            color: root.theme.textMuted
                            font.family: root.theme.fontSans
                            font.pixelSize: root.smallPx
                        }

                        Item {
                            id: eyeBtn
                            width: Math.max(26, Math.round(root.screenH * 0.026))
                            height: parent.height
                            anchors.right: parent.right
                            anchors.rightMargin: 4
                            Text {
                                anchors.centerIn: parent
                                text: root.showPassphrase ? "󰈉" : "󰈈"
                                color: root.theme.textDim
                                font.family: root.theme.fontMono
                                font.pixelSize: Math.max(12, Math.round(root.screenH * 0.014))
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.showPassphrase = !root.showPassphrase;
                                    wifiPassInput.forceActiveFocus();
                                }
                            }
                        }
                    }

                    Row {
                        anchors.right: parent.right
                        spacing: root.theme.grid(1, root.screenH)

                        Rectangle {
                            width: cancelLbl.implicitWidth + root.theme.grid(2.2, root.screenH)
                            height: Math.max(26, Math.round(root.screenH * 0.028))
                            radius: height / 2
                            color: root.theme.surfaceLight
                            Text {
                                id: cancelLbl
                                anchors.centerIn: parent
                                text: "Cancel"
                                color: root.theme.textDim
                                font.family: root.theme.fontSans
                                font.pixelSize: root.smallPx
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.promptSsid = "";
                                    wifiPassInput.text = "";
                                }
                            }
                        }

                        Rectangle {
                            width: connLbl.implicitWidth + root.theme.grid(2.5, root.screenH)
                            height: Math.max(26, Math.round(root.screenH * 0.028))
                            radius: height / 2
                            color: wifiPassInput.text.length > 0 ? root.theme.accent : root.theme.surfaceLight
                            Text {
                                id: connLbl
                                anchors.centerIn: parent
                                text: "Connect"
                                color: wifiPassInput.text.length > 0 ? root.theme.onAccent : root.theme.textMuted
                                font.family: root.theme.fontSans
                                font.pixelSize: root.smallPx
                                font.weight: Font.DemiBold
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (wifiPassInput.text.length > 0) {
                                        root.startConnect(root.promptSsid, wifiPassInput.text);
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Radio off empty state
            Item {
                visible: !root.radioEnabled
                width: parent.width
                height: Math.max(64, Math.round(root.screenH * 0.075))

                Row {
                    anchors.centerIn: parent
                    spacing: root.theme.grid(1.5, root.screenH)
                    Text {
                        text: "Wi-Fi is turned off"
                        color: root.theme.textDim
                        font.family: root.theme.fontSans
                        font.pixelSize: root.fontPx
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Rectangle {
                        width: onLbl.implicitWidth + root.theme.grid(2.5, root.screenH)
                        height: Math.max(26, Math.round(root.screenH * 0.028))
                        radius: height / 2
                        color: root.theme.accent
                        Text {
                            id: onLbl
                            anchors.centerIn: parent
                            text: "Turn On"
                            color: root.theme.onAccent
                            font.family: root.theme.fontSans
                            font.pixelSize: root.smallPx
                            font.weight: Font.DemiBold
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.toggleRadio()
                        }
                    }
                }
            }

            // Network list
            ListView {
                id: netList
                visible: root.radioEnabled
                width: parent.width
                height: root.listH
                clip: true
                spacing: Math.max(4, root.theme.px(4, root.screenH))
                model: root.networks

                delegate: Rectangle {
                    id: rowItem
                    required property var modelData
                    width: netList.width
                    height: Math.max(36, Math.round(root.screenH * 0.04))
                    radius: Math.max(8, root.cornerR * 0.55)
                    color: modelData.active
                        ? root.theme.surfaceHover
                        : (rowMa.containsMouse ? root.theme.surfaceLight : root.theme.transparent)
                    border.width: modelData.active ? 1 : 0
                    border.color: modelData.active ? root.theme.accentBright : root.theme.transparent
                    Behavior on color { ColorAnimation { duration: 100 } }

                    MouseArea {
                        id: rowMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (modelData.active) {
                                root.startDisconnect(modelData.ssid);
                            } else if (modelData.saved || !modelData.secured) {
                                root.promptSsid = "";
                                root.startConnect(modelData.ssid, "");
                            } else {
                                root.promptSsid = modelData.ssid;
                                wifiPassInput.text = "";
                                root.showPassphrase = false;
                                focusTimer.restart();
                            }
                        }
                    }

                    Timer {
                        id: focusTimer
                        interval: 20
                        onTriggered: root.focusPassphrase()
                    }

                    Row {
                        anchors.fill: parent
                        anchors.leftMargin: root.theme.grid(1.2, root.screenH)
                        anchors.rightMargin: root.theme.grid(1.2, root.screenH)
                        spacing: root.theme.grid(1, root.screenH)

                        Text {
                            text: modelData.icon || "󰤨"
                            color: modelData.active ? root.theme.success : root.theme.accentBright
                            font.family: root.theme.fontMono
                            font.pixelSize: Math.max(13, Math.round(root.screenH * 0.0155))
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Text {
                            width: Math.max(80, parent.width - badgeWrap.width - Math.round(root.screenH * 0.06))
                            text: modelData.ssid
                            color: root.theme.text
                            font.family: root.theme.fontSans
                            font.pixelSize: root.fontPx
                            font.weight: modelData.active ? Font.DemiBold : Font.Normal
                            elide: Text.ElideRight
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Row {
                            id: badgeWrap
                            spacing: root.theme.grid(0.6, root.screenH)
                            anchors.verticalCenter: parent.verticalCenter

                            Text {
                                visible: !!modelData.secured && !modelData.active
                                text: "󰌾"
                                color: root.theme.textMuted
                                font.family: root.theme.fontMono
                                font.pixelSize: root.smallPx
                                anchors.verticalCenter: parent.verticalCenter
                            }

                            Text {
                                visible: !!modelData.saved && !modelData.active
                                text: "Saved"
                                color: root.theme.accentBright
                                font.family: root.theme.fontSans
                                font.pixelSize: Math.max(9, root.smallPx - 1)
                                font.weight: Font.Medium
                                anchors.verticalCenter: parent.verticalCenter
                            }

                            Text {
                                visible: !!modelData.active
                                text: rowMa.containsMouse ? "Disconnect" : "Connected"
                                color: rowMa.containsMouse ? root.theme.error : root.theme.success
                                font.family: root.theme.fontSans
                                font.pixelSize: Math.max(9, root.smallPx - 1)
                                font.weight: Font.DemiBold
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }
                    }
                }
            }
        }
    }
}
