// Milkyway Meridian v8.0.5 — Quickshell Meridian Bluetooth Radio, Codec, Profile & Device Manager
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "design-system" as DS
import "components" as MW

ShellRoot {
    id: root

    readonly property string repoDir: {
        const p = String(Qt.resolvedUrl(".")).replace(/^file:\/\//, "");
        return p.replace(/\/ui\/quickshell\/bluetooth\/?$/, "");
    }
    readonly property string btScript: repoDir + "/eww/scripts/bluetooth.sh"
    readonly property string popupToggle: repoDir + "/eww/scripts/popup-toggle.sh"
    readonly property string stateDir: (Quickshell.env("XDG_CACHE_HOME") || (Quickshell.env("HOME") + "/.cache")) + "/waybar-shell"
    readonly property string ctlFile: stateDir + "/qs-bluetooth.json"
    readonly property string btStateFile: stateDir + "/bt-state.json"
    readonly property string barPos: DS.Tokens.tok.bar_position === "bottom" ? "bottom" : "top"

    property bool panelOpen: false
    property bool busy: false
    property string filterText: ""
    property string confirmForgetMac: ""

    property var bt: ({
        has_adapter: true,
        powered: false,
        discoverable: false,
        pairable: false,
        scanning: false,
        adapter_name: "Bluetooth",
        adapter_address: "",
        connected_count: 0,
        paired_count: 0,
        nearby_count: 0,
        busy_mac: "",
        busy_action: "",
        status_msg: "",
        error_msg: "",
        devices: []
    })

    readonly property var allDevs: Array.isArray(bt.devices) ? bt.devices : []
    readonly property var filteredDevs: {
        const q = filterText.trim().toLowerCase();
        if (!q) return allDevs;
        return allDevs.filter(d =>
            String(d.name || "").toLowerCase().indexOf(q) !== -1
            || String(d.mac || "").toLowerCase().indexOf(q) !== -1
            || String(d.type || "").toLowerCase().indexOf(q) !== -1
        );
    }
    readonly property var connectedDevs: filteredDevs.filter(d => !!d.connected)
    readonly property var pairedOtherDevs: filteredDevs.filter(d => !d.connected && !!d.paired)
    readonly property var nearbyDevs: filteredDevs.filter(d => !d.connected && !d.paired)

    function readCtl() {
        try {
            const raw = ctlView.text();
            if (!raw) return;
            const obj = JSON.parse(raw);
            if (!obj || typeof obj !== "object") return;
            const wantOpen = !!obj.open;
            const becameOpen = wantOpen && !panelOpen;
            panelOpen = wantOpen;
            if (becameOpen) {
                confirmForgetMac = "";
                btStateView.reload();
                readBtState();
                refreshBt();
            }
        } catch (e) {}
    }

    function readBtState() {
        try {
            const raw = btStateView.text();
            if (!raw) return;
            const obj = JSON.parse(raw);
            if (obj && typeof obj === "object" && Array.isArray(obj.devices)) {
                bt = obj;
            }
        } catch (e) {}
    }

    function openBluetooth() {
        confirmForgetMac = "";
        panelOpen = true;
        btStateView.reload();
        readBtState();
        refreshBt();
    }

    function hideBluetooth() {
        confirmForgetMac = "";
        filterText = "";
        panelOpen = false;
    }

    property var cmdQueue: []
    function runBt(args) {
        if (!args || args.length === 0) return;
        const cmd = ["bash", btScript].concat(args);
        if (btProc.running) {
            cmdQueue = cmdQueue.concat([cmd]);
            return;
        }
        busy = true;
        btProc.command = cmd;
        btProc.running = true;
    }

    function refreshBt() {
        if (!pollProc.running) {
            pollProc.running = true;
        }
    }

    function batteryColor(num) {
        const n = Number(num);
        if (n < 0) return DS.Tokens.textMuted;
        if (n <= 20) return DS.Tokens.danger;
        if (n <= 45) return DS.Tokens.warning;
        return DS.Tokens.green;
    }

    function signalColor(pct) {
        const p = Number(pct || 0);
        if (p >= 65) return DS.Tokens.green;
        if (p >= 40) return DS.Tokens.warning;
        return DS.Tokens.textMuted;
    }

    IpcHandler {
        target: "bluetooth"
        function toggle(): void {
            if (root.panelOpen) root.hideBluetooth();
            else root.openBluetooth();
        }
        function open(): void {
            root.openBluetooth();
        }
        function close(): void {
            root.hideBluetooth();
        }
        function scan(): void {
            root.openBluetooth();
            root.runBt(["--scan"]);
        }
        function isOpen(): bool {
            return root.panelOpen;
        }
    }

    FileView {
        id: ctlView
        path: root.ctlFile
        blockLoading: true
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.readCtl()
    }

    FileView {
        id: btStateView
        path: root.btStateFile
        blockLoading: true
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.readBtState()
    }

    Process {
        id: btProc
        onExited: {
            root.busy = false;
            btStateView.reload();
            if (root.cmdQueue.length > 0) {
                const nextCmd = root.cmdQueue[0];
                root.cmdQueue = root.cmdQueue.slice(1);
                btProc.command = nextCmd;
                btProc.running = true;
            }
        }
    }

    Process {
        id: pollProc
        command: ["bash", root.btScript, "--dump-json"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const obj = JSON.parse(text);
                    if (obj && typeof obj === "object" && Array.isArray(obj.devices)) {
                        root.bt = obj;
                    }
                } catch (e) {}
            }
        }
    }

    Timer {
        interval: root.bt.scanning ? 1200 : 2500
        running: root.panelOpen
        repeat: true
        onTriggered: root.refreshBt()
    }

    Component.onCompleted: {
        readBtState();
        readCtl();
        refreshBt();
    }

    PanelWindow {
        id: win
        visible: root.panelOpen
        anchors {
            top: root.barPos !== "bottom"
            bottom: root.barPos === "bottom"
            right: true
        }
        margins {
            top: root.barPos !== "bottom" ? 42 : 0
            bottom: root.barPos === "bottom" ? 42 : 0
            right: 10
        }
        implicitWidth: 448
        implicitHeight: Math.min(620, Math.max(250, mainCol.implicitHeight + 28))
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "quickshell-control-center"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
        color: "transparent"

        FocusScope {
            id: keyScope
            anchors.fill: parent
            focus: root.panelOpen
            Keys.onEscapePressed: root.hideBluetooth()

            MW.MWSurface {
                id: panelSurface
                anchors.fill: parent
                open: root.panelOpen
                cornerRadius: DS.Tokens.radiusPanel

                ColumnLayout {
                    id: mainCol
                    anchors.fill: parent
                    anchors.margins: 14
                    spacing: 10

                    // 1. Top Header Strip
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        Rectangle {
                            width: 34
                            height: 34
                            radius: DS.Tokens.radiusSub
                            color: root.bt.connected_count > 0 || root.bt.scanning ? DS.Tokens.accentSoft : DS.Tokens.bgControl
                            border.width: 1
                            border.color: root.bt.connected_count > 0 ? DS.Tokens.accent : (root.bt.scanning ? DS.Tokens.warning : DS.Tokens.borderHairline)

                            Text {
                                anchors.centerIn: parent
                                text: !root.bt.powered ? "󰂲" : (root.bt.scanning ? "󰂰" : (root.bt.connected_count > 0 ? "󰂱" : "󰂯"))
                                font.family: DS.Tokens.fontMono
                                font.pixelSize: 16
                                color: !root.bt.powered ? DS.Tokens.textMuted : (root.bt.scanning ? DS.Tokens.warning : DS.Tokens.accent)
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1
                            Text {
                                text: "Bluetooth"
                                font.family: DS.Tokens.fontSans
                                font.pixelSize: DS.Tokens.typeLg
                                font.weight: Font.Bold
                                color: DS.Tokens.textPrimary
                            }
                            Text {
                                Layout.fillWidth: true
                                text: {
                                    if (!root.bt.has_adapter) return "No Bluetooth controller detected";
                                    if (!root.bt.powered) return "Radio powered off";
                                    if (root.bt.scanning) return "Scanning nearby devices…";
                                    if (root.bt.connected_count > 0) return root.bt.connected_count + " connected · " + root.bt.adapter_name;
                                    if (root.bt.discoverable) return "Visible to nearby devices (180s)";
                                    return root.bt.paired_count + " paired · Ready";
                                }
                                font.family: DS.Tokens.fontSans
                                font.pixelSize: DS.Tokens.typeXs
                                color: DS.Tokens.textMuted
                                elide: Text.ElideRight
                            }
                        }

                        MW.MWButton {
                            visible: !!root.bt.powered
                            iconGlyph: "󰂰"
                            selected: !!root.bt.discoverable
                            heightPx: 28
                            horizontalPad: 8
                            onClicked: root.runBt(["--discoverable"])
                        }

                        MW.MWButton {
                            visible: !!root.bt.powered
                            iconGlyph: root.bt.scanning ? "󰓛" : "󰑐"
                            text: root.bt.scanning ? "Stop" : "Scan"
                            selected: !!root.bt.scanning
                            heightPx: 28
                            horizontalPad: 9
                            onClicked: root.runBt(["--scan"])
                        }

                        MW.MWSwitch {
                            checked: !!root.bt.powered
                            disabled: !root.bt.has_adapter
                            onToggled: root.runBt(["--toggle"])
                        }

                        MW.MWButton {
                            iconGlyph: "󰅖"
                            variant: "ghost"
                            heightPx: 28
                            horizontalPad: 7
                            onClicked: root.hideBluetooth()
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        height: 1
                        color: DS.Tokens.borderHairline
                    }

                    // 2. Live Status / Error Feedback Banner
                    MW.MWCard {
                        visible: String(root.bt.error_msg || "") !== "" || String(root.bt.status_msg || "") !== "" || String(root.bt.busy_mac || "") !== ""
                        Layout.fillWidth: true
                        implicitHeight: Math.max(34, statusRow.implicitHeight + 10)
                        errorState: String(root.bt.error_msg || "") !== ""
                        selected: String(root.bt.error_msg || "") === ""
                        accentStripe: true

                        RowLayout {
                            id: statusRow
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 8
                            spacing: 8

                            Text {
                                text: String(root.bt.error_msg || "") !== "" ? "󰀨" : (String(root.bt.busy_mac || "") !== "" ? "󰦖" : "󰋼")
                                font.family: DS.Tokens.fontMono
                                font.pixelSize: 13
                                color: String(root.bt.error_msg || "") !== "" ? DS.Tokens.danger : DS.Tokens.accent
                            }
                            Text {
                                Layout.fillWidth: true
                                text: String(root.bt.error_msg || root.bt.status_msg || ("Working on " + root.bt.busy_mac + "…"))
                                font.family: DS.Tokens.fontSans
                                font.pixelSize: DS.Tokens.typeXs
                                font.weight: Font.Medium
                                color: String(root.bt.error_msg || "") !== "" ? DS.Tokens.danger : DS.Tokens.textPrimary
                                wrapMode: Text.Wrap
                            }
                            MW.MWButton {
                                iconGlyph: "󰅖"
                                variant: "ghost"
                                heightPx: 22
                                horizontalPad: 5
                                onClicked: root.runBt(["--clear-msg"])
                            }
                        }
                    }

                    // 3. Radio Off Empty State
                    MW.MWCard {
                        visible: !root.bt.powered
                        Layout.fillWidth: true
                        level: 0
                        implicitHeight: 118

                        ColumnLayout {
                            anchors.centerIn: parent
                            spacing: 8
                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: "󰂲  Bluetooth is turned off"
                                font.family: DS.Tokens.fontSans
                                font.pixelSize: DS.Tokens.typeMd
                                font.weight: Font.Bold
                                color: DS.Tokens.textPrimary
                            }
                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: "Enable Bluetooth to connect audio & peripherals."
                                font.family: DS.Tokens.fontSans
                                font.pixelSize: DS.Tokens.typeXs
                                color: DS.Tokens.textMuted
                            }
                            MW.MWButton {
                                Layout.alignment: Qt.AlignHCenter
                                text: "Turn On Bluetooth"
                                iconGlyph: "󰂯"
                                variant: "primary"
                                heightPx: 30
                                disabled: !root.bt.has_adapter
                                onClicked: root.runBt(["--toggle"])
                            }
                        }
                    }

                    // Search Bar when > 4 devices
                    MW.MWTextField {
                        visible: !!root.bt.powered && root.allDevs.length > 4
                        Layout.fillWidth: true
                        implicitHeight: 30
                        placeholder: "Filter devices by name, type, or MAC…"
                        onTextEdited: v => root.filterText = v
                    }

                    // 4. Main Powered Device List
                    Flickable {
                        visible: !!root.bt.powered
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.minimumHeight: Math.min(390, Math.max(76, devListCol.implicitHeight))
                        contentHeight: devListCol.implicitHeight
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds

                        ColumnLayout {
                            id: devListCol
                            width: parent.width
                            spacing: 8

                            // A. Connected Hero Cards
                            MW.MWSectionHeader {
                                visible: root.connectedDevs.length > 0
                                title: "Connected"
                                subtitle: root.connectedDevs.length + " active"
                            }

                            Repeater {
                                model: root.connectedDevs
                                delegate: MW.MWCard {
                                    id: cCard
                                    required property var modelData
                                    readonly property bool isBusy: String(root.bt.busy_mac || "") === String(modelData.mac || "")
                                    Layout.fillWidth: true
                                    implicitHeight: cCardCol.implicitHeight + 16
                                    selected: true
                                    accentStripe: true

                                    ColumnLayout {
                                        id: cCardCol
                                        anchors.fill: parent
                                        anchors.margins: 8
                                        anchors.leftMargin: 12
                                        spacing: 8

                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 8

                                            Rectangle {
                                                width: 30
                                                height: 30
                                                radius: DS.Tokens.radiusControl + 2
                                                color: DS.Tokens.bgElevated
                                                border.width: 1
                                                border.color: DS.Tokens.accent
                                                Text {
                                                    anchors.centerIn: parent
                                                    text: String(cCard.modelData.icon || "󰂱")
                                                    font.family: DS.Tokens.fontMono
                                                    font.pixelSize: 15
                                                    color: DS.Tokens.accent
                                                }
                                            }

                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: 1
                                                Text {
                                                    Layout.fillWidth: true
                                                    text: String(cCard.modelData.name || cCard.modelData.mac || "")
                                                    font.family: DS.Tokens.fontSans
                                                    font.pixelSize: DS.Tokens.typeSm
                                                    font.weight: Font.Bold
                                                    color: DS.Tokens.textPrimary
                                                    elide: Text.ElideRight
                                                }
                                                RowLayout {
                                                    spacing: 6
                                                    Text {
                                                        text: String(cCard.modelData.type || "Device")
                                                        font.family: DS.Tokens.fontMono
                                                        font.pixelSize: 10
                                                        color: DS.Tokens.textMuted
                                                    }
                                                    Text {
                                                        visible: String(cCard.modelData.battery || "") !== ""
                                                        text: "󰥈 " + String(cCard.modelData.battery || "")
                                                        font.family: DS.Tokens.fontMono
                                                        font.pixelSize: 10
                                                        font.weight: Font.Bold
                                                        color: root.batteryColor(cCard.modelData.battery_num)
                                                    }
                                                    MW.MWBadge {
                                                        visible: String(cCard.modelData.codec || "") !== ""
                                                        text: String(cCard.modelData.codec || "")
                                                        tone: "accent"
                                                        monospace: true
                                                    }
                                                }
                                            }

                                            MW.MWButton {
                                                text: cCard.isBusy ? "…" : "Disconnect"
                                                heightPx: 26
                                                horizontalPad: 9
                                                disabled: cCard.isBusy
                                                onClicked: root.runBt(["--disconnect", String(cCard.modelData.mac || "")])
                                            }
                                        }

                                        // Inline Audio Profile Switcher (A2DP HiFi <-> HFP Mic)
                                        RowLayout {
                                            visible: !!cCard.modelData.can_switch
                                            Layout.fillWidth: true
                                            spacing: 6

                                            Text {
                                                text: "AUDIO PROFILE"
                                                font.family: DS.Tokens.fontMono
                                                font.pixelSize: 9
                                                font.weight: Font.Bold
                                                color: DS.Tokens.textMuted
                                            }

                                            Item { Layout.fillWidth: true }

                                            MW.MWButton {
                                                text: "HiFi (A2DP)"
                                                iconGlyph: "󰋋"
                                                selected: String(cCard.modelData.mode || "") === "HiFi"
                                                heightPx: 24
                                                horizontalPad: 8
                                                onClicked: {
                                                    if (String(cCard.modelData.mode || "") !== "HiFi") {
                                                        root.runBt(["--toggle-profile", String(cCard.modelData.mac || "")]);
                                                    }
                                                }
                                            }

                                            MW.MWButton {
                                                text: "Call Mic (HFP)"
                                                iconGlyph: "󰋎"
                                                selected: String(cCard.modelData.mode || "") === "Mic"
                                                heightPx: 24
                                                horizontalPad: 8
                                                onClicked: {
                                                    if (String(cCard.modelData.mode || "") !== "Mic") {
                                                        root.runBt(["--toggle-profile", String(cCard.modelData.mac || "")]);
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            // B. Paired Devices
                            MW.MWSectionHeader {
                                visible: root.pairedOtherDevs.length > 0
                                title: "Paired Devices"
                                subtitle: root.pairedOtherDevs.length + " saved"
                            }

                            Repeater {
                                model: root.pairedOtherDevs
                                delegate: MW.MWCard {
                                    id: pCard
                                    required property var modelData
                                    readonly property bool isBusy: String(root.bt.busy_mac || "") === String(modelData.mac || "")
                                    readonly property bool confirmForget: root.confirmForgetMac === String(modelData.mac || "")
                                    Layout.fillWidth: true
                                    implicitHeight: 48

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 10
                                        anchors.rightMargin: 8
                                        spacing: 8

                                        Text {
                                            text: String(pCard.modelData.icon || "󰂯")
                                            font.family: DS.Tokens.fontMono
                                            font.pixelSize: 15
                                            color: DS.Tokens.textSecondary
                                        }

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 1
                                            Text {
                                                Layout.fillWidth: true
                                                text: String(pCard.modelData.name || pCard.modelData.mac || "")
                                                font.family: DS.Tokens.fontSans
                                                font.pixelSize: DS.Tokens.typeSm
                                                font.weight: Font.Medium
                                                color: DS.Tokens.textPrimary
                                                elide: Text.ElideRight
                                            }
                                            RowLayout {
                                                spacing: 6
                                                Text {
                                                    text: String(pCard.modelData.type || "Device")
                                                    font.family: DS.Tokens.fontMono
                                                    font.pixelSize: 10
                                                    color: DS.Tokens.textMuted
                                                }
                                                Text {
                                                    visible: !!pCard.modelData.trusted
                                                    text: "· Trusted"
                                                    font.family: DS.Tokens.fontMono
                                                    font.pixelSize: 10
                                                    color: DS.Tokens.accent
                                                }
                                                Text {
                                                    visible: String(pCard.modelData.battery || "") !== ""
                                                    text: "· " + String(pCard.modelData.battery || "")
                                                    font.family: DS.Tokens.fontMono
                                                    font.pixelSize: 10
                                                    color: root.batteryColor(pCard.modelData.battery_num)
                                                }
                                            }
                                        }

                                        MW.MWButton {
                                            iconGlyph: !!pCard.modelData.trusted ? "󰒃" : "󰒄"
                                            selected: !!pCard.modelData.trusted
                                            variant: "ghost"
                                            heightPx: 26
                                            horizontalPad: 6
                                            onClicked: root.runBt(["--trust", String(pCard.modelData.mac || "")])
                                        }

                                        MW.MWButton {
                                            text: pCard.confirmForget ? "Forget?" : ""
                                            iconGlyph: pCard.confirmForget ? "" : "󰆴"
                                            variant: "danger"
                                            heightPx: 26
                                            horizontalPad: 6
                                            onClicked: {
                                                const mac = String(pCard.modelData.mac || "");
                                                if (pCard.confirmForget) {
                                                    root.confirmForgetMac = "";
                                                    root.runBt(["--forget", mac]);
                                                } else {
                                                    root.confirmForgetMac = mac;
                                                }
                                            }
                                        }

                                        MW.MWButton {
                                            text: pCard.isBusy ? "Connecting…" : "Connect"
                                            variant: "primary"
                                            heightPx: 26
                                            horizontalPad: 10
                                            disabled: pCard.isBusy
                                            onClicked: {
                                                root.confirmForgetMac = "";
                                                root.runBt(["--connect", String(pCard.modelData.mac || "")]);
                                            }
                                        }
                                    }
                                }
                            }

                            // C. Nearby Unpaired Devices
                            MW.MWSectionHeader {
                                visible: root.nearbyDevs.length > 0 || !!root.bt.scanning
                                title: "Nearby Devices"
                                subtitle: root.bt.scanning ? "Scanning…" : (root.nearbyDevs.length + " discovered")
                            }

                            MW.MWCard {
                                visible: !!root.bt.scanning && root.nearbyDevs.length === 0
                                Layout.fillWidth: true
                                level: 0
                                implicitHeight: 42
                                Text {
                                    anchors.centerIn: parent
                                    text: "Searching nearby devices in pairing mode…"
                                    font.family: DS.Tokens.fontSans
                                    font.pixelSize: DS.Tokens.typeXs
                                    color: DS.Tokens.textMuted
                                }
                            }

                            Repeater {
                                model: root.nearbyDevs
                                delegate: MW.MWCard {
                                    id: nCard
                                    required property var modelData
                                    readonly property bool isBusy: String(root.bt.busy_mac || "") === String(modelData.mac || "")
                                    Layout.fillWidth: true
                                    level: 0
                                    implicitHeight: 44

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 10
                                        anchors.rightMargin: 8
                                        spacing: 8

                                        Text {
                                            text: String(nCard.modelData.icon || "󰂯")
                                            font.family: DS.Tokens.fontMono
                                            font.pixelSize: 15
                                            color: DS.Tokens.textMuted
                                        }

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 1
                                            Text {
                                                Layout.fillWidth: true
                                                text: String(nCard.modelData.name || nCard.modelData.mac || "")
                                                font.family: DS.Tokens.fontSans
                                                font.pixelSize: DS.Tokens.typeSm
                                                font.weight: Font.Medium
                                                color: DS.Tokens.textPrimary
                                                elide: Text.ElideRight
                                            }
                                            RowLayout {
                                                spacing: 6
                                                Text {
                                                    text: String(nCard.modelData.mac || "")
                                                    font.family: DS.Tokens.fontMono
                                                    font.pixelSize: 10
                                                    color: DS.Tokens.textMuted
                                                }
                                                Text {
                                                    visible: String(nCard.modelData.signal_label || "") !== ""
                                                    text: "· " + String(nCard.modelData.signal_label || "") + (nCard.modelData.rssi !== null && nCard.modelData.rssi !== undefined ? " (" + nCard.modelData.rssi + " dBm)" : "")
                                                    font.family: DS.Tokens.fontMono
                                                    font.pixelSize: 10
                                                    color: root.signalColor(nCard.modelData.signal_pct)
                                                }
                                            }
                                        }

                                        MW.MWButton {
                                            text: nCard.isBusy ? "Pairing…" : "Pair"
                                            heightPx: 26
                                            horizontalPad: 10
                                            disabled: nCard.isBusy
                                            onClicked: root.runBt(["--connect", String(nCard.modelData.mac || "")])
                                        }
                                    }
                                }
                            }

                            // Empty powered state (0 paired + 0 nearby)
                            MW.MWCard {
                                visible: root.allDevs.length === 0 && !root.bt.scanning
                                Layout.fillWidth: true
                                level: 0
                                implicitHeight: 62
                                Row {
                                    anchors.centerIn: parent
                                    spacing: 8
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "󰂯"
                                        font.family: DS.Tokens.fontMono
                                        font.pixelSize: 15
                                        color: DS.Tokens.textMuted
                                    }
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "No paired devices yet — click Scan to pair a device."
                                        font.family: DS.Tokens.fontSans
                                        font.pixelSize: DS.Tokens.typeXs
                                        color: DS.Tokens.textMuted
                                    }
                                }
                            }
                        }
                    }

                    // 5. Footer Strip
                    Rectangle {
                        Layout.fillWidth: true
                        height: 1
                        color: DS.Tokens.borderHairline
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        Text {
                            Layout.fillWidth: true
                            text: root.bt.adapter_address ? ("Adapter · " + root.bt.adapter_address) : "BlueZ 5 · PipeWire"
                            font.family: DS.Tokens.fontMono
                            font.pixelSize: 10
                            color: DS.Tokens.textMuted
                            elide: Text.ElideRight
                        }
                        MW.MWButton {
                            text: "Audio Deck"
                            iconGlyph: "󰕾"
                            heightPx: 24
                            horizontalPad: 8
                            onClicked: {
                                root.hideBluetooth();
                                Quickshell.execDetached(["bash", root.popupToggle, "volume"]);
                            }
                        }
                    }
                }
            }
        }
    }
}
