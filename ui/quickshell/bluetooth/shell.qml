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
    property string pendingMac: ""
    property string pendingAction: ""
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
        failed_mac: "",
        err_kind: "",
        show_unnamed: false,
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

    readonly property string activeBusyMac: String(bt.busy_mac || pendingMac || "").toUpperCase()
    readonly property string activeBusyAction: String(bt.busy_action || pendingAction || "")

    function busyLabelFor(mac, fallback) {
        if (String(mac || "").toUpperCase() !== activeBusyMac) return fallback;
        if (activeBusyAction === "pairing") return "Pairing…";
        if (activeBusyAction === "repairing") return "Resetting…";
        if (activeBusyAction === "scanning") return "Finding…";
        if (activeBusyAction === "disconnecting") return "Disconnecting…";
        if (activeBusyAction === "removing") return "Removing…";
        return "Connecting…";
    }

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
                if (!devProc.running && String(obj.busy_mac || "") === "") {
                    pendingMac = "";
                    pendingAction = "";
                }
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

    function runCtrl(args) {
        if (!args || args.length === 0) return;
        ctrlProc.running = false;
        ctrlProc.command = ["bash", btScript].concat(args);
        ctrlProc.running = true;
    }

    function runDev(args, mac, actionLabel) {
        if (!args || args.length === 0) return;
        if (mac) {
            pendingMac = String(mac).toUpperCase();
            pendingAction = String(actionLabel || "connecting");
        }
        const cmd = ["bash", btScript].concat(args);
        if (devProc.running) {
            devQueue = devQueue.concat([cmd]);
            return;
        }
        busy = true;
        devProc.command = cmd;
        devProc.running = true;
    }

    property var devQueue: []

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
            root.runCtrl(["--scan"]);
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
        id: ctrlProc
        onExited: {
            btStateView.reload();
            refreshBt();
        }
    }

    Process {
        id: devProc
        onExited: {
            root.busy = false;
            root.pendingMac = "";
            root.pendingAction = "";
            btStateView.reload();
            refreshBt();
            if (root.devQueue.length > 0) {
                const nextCmd = root.devQueue[0];
                root.devQueue = root.devQueue.slice(1);
                devProc.command = nextCmd;
                devProc.running = true;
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
        interval: (root.bt.scanning || root.activeBusyMac !== "") ? 650 : 2500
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
        implicitWidth: 468
        implicitHeight: Math.min(640, Math.max(250, mainCol.implicitHeight + 28))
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
                                    if (root.activeBusyMac !== "") return root.busyLabelFor(root.activeBusyMac, "Working…") + " (" + root.activeBusyMac + ")";
                                    if (root.bt.scanning) return "Scanning nearby devices… (" + root.nearbyDevs.length + " found)";
                                    if (root.bt.connected_count > 0) return root.bt.connected_count + " connected · " + root.bt.adapter_name;
                                    if (root.bt.discoverable) return "Visible to nearby devices (180s)";
                                    return root.bt.paired_count + " paired · Ready";
                                }
                                font.family: DS.Tokens.fontSans
                                font.pixelSize: DS.Tokens.typeXs
                                color: root.bt.scanning ? DS.Tokens.warning : DS.Tokens.textMuted
                                elide: Text.ElideRight
                            }
                        }

                        MW.MWButton {
                            visible: !!root.bt.powered
                            iconGlyph: "󰂰"
                            text: root.bt.discoverable ? "Visible" : ""
                            selected: !!root.bt.discoverable
                            heightPx: 28
                            horizontalPad: 8
                            onClicked: root.runCtrl(["--discoverable"])
                        }

                        MW.MWButton {
                            visible: !!root.bt.powered
                            iconGlyph: root.bt.scanning ? "󰓛" : "󰑐"
                            text: root.bt.scanning ? "Stop" : "Scan"
                            selected: !!root.bt.scanning
                            heightPx: 28
                            horizontalPad: 9
                            onClicked: root.runCtrl([root.bt.scanning ? "--scan-stop" : "--scan"])
                        }

                        MW.MWSwitch {
                            checked: !!root.bt.powered
                            disabled: !root.bt.has_adapter
                            onToggled: root.runCtrl(["--toggle"])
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
                        visible: String(root.bt.error_msg || "") !== "" || String(root.bt.status_msg || "") !== "" || root.activeBusyMac !== ""
                        Layout.fillWidth: true
                        implicitHeight: Math.max(36, statusRow.implicitHeight + 12)
                        errorState: String(root.bt.error_msg || "") !== ""
                        selected: String(root.bt.error_msg || "") === ""
                        accentStripe: true

                        RowLayout {
                            id: statusRow
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 8
                            spacing: 8

                            Text {
                                text: String(root.bt.error_msg || "") !== "" ? "󰀨" : (root.activeBusyMac !== "" ? "󰦖" : "󰋼")
                                font.family: DS.Tokens.fontMono
                                font.pixelSize: 13
                                color: String(root.bt.error_msg || "") !== "" ? DS.Tokens.danger : DS.Tokens.accent
                            }
                            Text {
                                Layout.fillWidth: true
                                text: {
                                    if (String(root.bt.error_msg || "") !== "") return String(root.bt.error_msg);
                                    if (String(root.bt.status_msg || "") !== "") return String(root.bt.status_msg);
                                    return root.busyLabelFor(root.activeBusyMac, "Working…") + " " + root.activeBusyMac;
                                }
                                font.family: DS.Tokens.fontSans
                                font.pixelSize: DS.Tokens.typeXs
                                font.weight: Font.Medium
                                color: String(root.bt.error_msg || "") !== "" ? DS.Tokens.danger : DS.Tokens.textPrimary
                                wrapMode: Text.Wrap
                            }
                            MW.MWButton {
                                visible: String(root.bt.error_msg || "") !== "" && String(root.bt.failed_mac || "") !== "" && String(root.bt.err_kind || "") === "auth_key"
                                text: "Re-pair"
                                iconGlyph: "󰑓"
                                variant: "primary"
                                heightPx: 24
                                horizontalPad: 8
                                onClicked: {
                                    const fm = String(root.bt.failed_mac || "");
                                    root.runDev(["--re-pair", fm], fm, "repairing");
                                }
                            }
                            MW.MWButton {
                                iconGlyph: "󰅖"
                                variant: "ghost"
                                heightPx: 22
                                horizontalPad: 5
                                onClicked: root.runCtrl(["--clear-msg"])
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
                                text: "Enable Bluetooth to connect headphones, speakers & peripherals."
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
                                onClicked: root.runCtrl(["--toggle"])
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
                        Layout.minimumHeight: Math.min(410, Math.max(82, devListCol.implicitHeight))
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
                                    readonly property string devMac: String(modelData.mac || "").toUpperCase()
                                    readonly property bool isBusy: root.activeBusyMac === devMac
                                    readonly property var profItems: Array.isArray(modelData.profile_items) ? modelData.profile_items : []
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
                                                    text: String(cCard.modelData.name || cCard.devMac)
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
                                                    MW.MWBadge {
                                                        visible: !!cCard.modelData.is_default_sink
                                                        text: "Active Output"
                                                        tone: "green"
                                                    }
                                                }
                                            }

                                            MW.MWButton {
                                                visible: String(cCard.modelData.sink_name || "") !== "" && !cCard.modelData.is_default_sink
                                                text: "Use Audio"
                                                iconGlyph: "󰕾"
                                                heightPx: 26
                                                horizontalPad: 8
                                                onClicked: root.runCtrl(["--set-default-audio", cCard.devMac])
                                            }

                                            MW.MWButton {
                                                text: cCard.isBusy ? root.busyLabelFor(cCard.devMac, "…") : "Disconnect"
                                                heightPx: 26
                                                horizontalPad: 9
                                                disabled: cCard.isBusy
                                                onClicked: root.runDev(["--disconnect", cCard.devMac], cCard.devMac, "disconnecting")
                                            }
                                        }

                                        // Granular Codec / Audio Profile Selector (PipeWire)
                                        Flow {
                                            visible: cCard.profItems.length > 1 || !!cCard.modelData.can_switch
                                            Layout.fillWidth: true
                                            spacing: 5

                                            Repeater {
                                                model: cCard.profItems
                                                delegate: MW.MWButton {
                                                    required property var modelData
                                                    text: String(modelData.label || modelData.id || "")
                                                    iconGlyph: String(modelData.kind || "") === "hfp" ? "󰋎" : "󰋋"
                                                    selected: !!modelData.active
                                                    heightPx: 23
                                                    horizontalPad: 7
                                                    onClicked: {
                                                        if (!modelData.active) {
                                                            root.runCtrl(["--set-profile", cCard.devMac, String(modelData.id || "")]);
                                                        }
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
                                    readonly property string devMac: String(modelData.mac || "").toUpperCase()
                                    readonly property bool isBusy: root.activeBusyMac === devMac
                                    readonly property bool confirmForget: root.confirmForgetMac === devMac
                                    Layout.fillWidth: true
                                    implicitHeight: 50
                                    errorState: String(root.bt.failed_mac || "") === devMac && String(root.bt.error_msg || "") !== ""

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 10
                                        anchors.rightMargin: 8
                                        spacing: 6

                                        Text {
                                            text: String(pCard.modelData.icon || "󰂯")
                                            font.family: DS.Tokens.fontMono
                                            font.pixelSize: 15
                                            color: pCard.isBusy ? DS.Tokens.accent : DS.Tokens.textSecondary
                                        }

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 1
                                            Text {
                                                Layout.fillWidth: true
                                                text: String(pCard.modelData.name || pCard.devMac)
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
                                                    visible: String(pCard.modelData.signal_label || "") !== ""
                                                    text: "· " + String(pCard.modelData.signal_label || "")
                                                    font.family: DS.Tokens.fontMono
                                                    font.pixelSize: 10
                                                    color: root.signalColor(pCard.modelData.signal_pct)
                                                }
                                            }
                                        }

                                        MW.MWButton {
                                            iconGlyph: !!pCard.modelData.trusted ? "󰒃" : "󰒄"
                                            selected: !!pCard.modelData.trusted
                                            variant: "ghost"
                                            heightPx: 26
                                            horizontalPad: 5
                                            onClicked: root.runCtrl(["--trust", pCard.devMac])
                                        }

                                        MW.MWButton {
                                            iconGlyph: "󰑓"
                                            variant: "ghost"
                                            heightPx: 26
                                            horizontalPad: 5
                                            disabled: pCard.isBusy
                                            onClicked: {
                                                root.confirmForgetMac = "";
                                                root.runDev(["--re-pair", pCard.devMac], pCard.devMac, "repairing");
                                            }
                                        }

                                        MW.MWButton {
                                            text: pCard.confirmForget ? "Forget?" : ""
                                            iconGlyph: pCard.confirmForget ? "" : "󰆴"
                                            variant: "danger"
                                            heightPx: 26
                                            horizontalPad: 5
                                            disabled: pCard.isBusy
                                            onClicked: {
                                                if (pCard.confirmForget) {
                                                    root.confirmForgetMac = "";
                                                    root.runDev(["--forget", pCard.devMac], pCard.devMac, "removing");
                                                } else {
                                                    root.confirmForgetMac = pCard.devMac;
                                                }
                                            }
                                        }

                                        MW.MWButton {
                                            text: pCard.isBusy ? root.busyLabelFor(pCard.devMac, "Connecting…") : "Connect"
                                            variant: "primary"
                                            heightPx: 26
                                            horizontalPad: 10
                                            disabled: pCard.isBusy
                                            onClicked: {
                                                root.confirmForgetMac = "";
                                                root.runDev(["--connect", pCard.devMac], pCard.devMac, "connecting");
                                            }
                                        }
                                    }
                                }
                            }

                            // C. Nearby Unpaired Devices
                            RowLayout {
                                visible: root.nearbyDevs.length > 0 || !!root.bt.scanning
                                Layout.fillWidth: true
                                spacing: 6

                                MW.MWSectionHeader {
                                    Layout.fillWidth: true
                                    title: "Nearby Devices"
                                    subtitle: root.bt.scanning ? "Scanning…" : (root.nearbyDevs.length + " discovered")
                                }

                                MW.MWButton {
                                    text: root.bt.show_unnamed ? "Named Only" : "All BLE"
                                    variant: "ghost"
                                    selected: !!root.bt.show_unnamed
                                    heightPx: 22
                                    horizontalPad: 7
                                    onClicked: root.runCtrl(["--toggle-unnamed"])
                                }
                            }

                            MW.MWCard {
                                visible: !!root.bt.scanning && root.nearbyDevs.length === 0
                                Layout.fillWidth: true
                                level: 0
                                implicitHeight: 44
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
                                    readonly property string devMac: String(modelData.mac || "").toUpperCase()
                                    readonly property bool isBusy: root.activeBusyMac === devMac
                                    Layout.fillWidth: true
                                    level: 0
                                    implicitHeight: 46

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 10
                                        anchors.rightMargin: 8
                                        spacing: 8

                                        Text {
                                            text: String(nCard.modelData.icon || "󰂯")
                                            font.family: DS.Tokens.fontMono
                                            font.pixelSize: 15
                                            color: nCard.isBusy ? DS.Tokens.accent : DS.Tokens.textMuted
                                        }

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 1
                                            Text {
                                                Layout.fillWidth: true
                                                text: String(nCard.modelData.name || nCard.devMac)
                                                font.family: DS.Tokens.fontSans
                                                font.pixelSize: DS.Tokens.typeSm
                                                font.weight: Font.Medium
                                                color: DS.Tokens.textPrimary
                                                elide: Text.ElideRight
                                            }
                                            RowLayout {
                                                spacing: 6
                                                Text {
                                                    text: String(nCard.modelData.type || "Device") + " · " + nCard.devMac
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
                                            text: nCard.isBusy ? root.busyLabelFor(nCard.devMac, "Pairing…") : "Pair & Connect"
                                            heightPx: 26
                                            horizontalPad: 10
                                            disabled: nCard.isBusy
                                            onClicked: root.runDev(["--connect", nCard.devMac], nCard.devMac, "pairing")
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
