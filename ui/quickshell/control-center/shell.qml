// Milkyway Meridian v8.0.1 — Master-Detail Console Control Center, Inbox & Media Deck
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
        return p.replace(/\/ui\/quickshell\/control-center\/?$/, "");
    }
    readonly property string backendPy: repoDir + "/ui/quickshell/control-center/cc-backend.py"
    readonly property string popoverStateFile: (Quickshell.env("XDG_CACHE_HOME") || (Quickshell.env("HOME") + "/.cache")) + "/waybar-shell/qs-popover.json"
    readonly property string barPos: DS.Tokens.tok.bar_position === "bottom" ? "bottom" : "top"

    property bool panelOpen: false
    property string activeTab: "control" // control | notifications | media
    property string notifSearch: ""
    property string notifMode: "grouped" // grouped | all
    property string expandedGroupApp: ""
    property bool connExpanded: false
    property bool mediaDrawerOpen: false
    property bool loadingSnap: false

    property var snap: ({
        connectivity: { wifiEnabled: false, ssid: "", vpnActive: false, vpnName: "", wifiNetworks: [], btEnabled: false, btDevice: "", btDevices: [] },
        audio: { volume: 50, muted: false, micMuted: false, sinkDesc: "Default Output", codec: "", sinks: [], sources: [], apps: [] },
        display: { brightness: 70, monitorLabel: "Display", nightLight: false, monitors: [] },
        performance: { cpu_pct: 0, ram_pct: 0, ram_used_mb: 0, ram_total_mb: 0, temp_c: null, gpu_pct: null },
        power: { present: false, capacity_pct: 100, status: "AC", profile: "balanced", power_watts: null, health_pct: null },
        focus: { dnd: false, dndSnooze: "", caffeine: false, recording: false, privacy: false, cameraActive: false },
        notifications: { count: 0, dnd: false, dndSnooze: "", shielded: false, mutedApps: [], groups: [], items: [] },
        media: { active: false, title: "Nothing Playing", artist: "", album: "", playerName: "Media", playing: false, position: 0, duration: 1, positionStr: "0:00", durationStr: "0:00", artUrl: "", shuffle: false, loop: "None", liked: false, lyricsLine: "", appVolume: 100 }
    })

    function readPopoverControl() {
        try {
            const raw = popoverView.text();
            if (!raw) return;
            const obj = JSON.parse(raw);
            if (!obj || typeof obj !== "object") return;
            const wantOpen = !!obj.open;
            if (obj.tab) activeTab = String(obj.tab);
            panelOpen = wantOpen;
            if (wantOpen) refreshSnapshot();
        } catch (e) {}
    }

    function hidePopover() {
        panelOpen = false;
        Quickshell.execDetached(["python3", "-c",
            "import json,os,pathlib; p=pathlib.Path(os.environ.get('XDG_CACHE_HOME', os.path.expanduser('~/.cache')))/'waybar-shell'/'qs-popover.json'; p.parent.mkdir(parents=True,exist_ok=True); p.write_text(json.dumps({'open':False,'tab':'" + activeTab + "'}))"
        ]);
    }

    function refreshSnapshot() {
        if (!snapProc.running) {
            loadingSnap = true;
            snapProc.running = true;
        }
    }

    function execAction(act, val, extra) {
        if (!act || act === "noop") return;
        let cmd = ["python3", backendPy, "--action", act];
        if (val !== undefined && val !== "") cmd.push(String(val));
        if (extra !== undefined && extra !== "") cmd.push(String(extra));
        Quickshell.execDetached(cmd);
        refreshTimer.restart();
    }

    FileView {
        id: popoverView
        path: root.popoverStateFile
        blockLoading: true
        watchChanges: true
        onFileChanged: {
            reload();
            root.readPopoverControl();
        }
    }

    Component.onCompleted: {
        readPopoverControl();
        refreshSnapshot();
    }

    Timer {
        id: refreshTimer
        interval: 220
        repeat: false
        onTriggered: root.refreshSnapshot()
    }

    Timer {
        interval: 2200
        running: root.panelOpen
        repeat: true
        onTriggered: root.refreshSnapshot()
    }

    Process {
        id: snapProc
        command: ["python3", root.backendPy, "--snapshot"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.loadingSnap = false;
                try {
                    const obj = JSON.parse(text);
                    if (obj && typeof obj === "object") root.snap = obj;
                } catch (e) {}
            }
        }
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
            right: 8
        }
        implicitWidth: 520
        implicitHeight: Math.min(720, Math.max(410, contentCol.implicitHeight + 28))
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "quickshell-control-center"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
        color: "transparent"

        MW.MWSurface {
            id: surface
            anchors.fill: parent
            open: root.panelOpen
            elevation: 1

            focus: true
            Keys.onEscapePressed: root.hidePopover()

            ColumnLayout {
                id: contentCol
                anchors.fill: parent
                anchors.margins: 14
                spacing: 10

                // Top Console Navigation Ribbon
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    MW.MWBadge {
                        text: "CONSOLE"
                        monospace: true
                        tone: "accent"
                    }

                    MW.MWSegmentedControl {
                        Layout.fillWidth: true
                        implicitHeight: 30
                        currentId: root.activeTab
                        items: [
                            { id: "control", label: "System" },
                            { id: "notifications", label: "Inbox (" + (root.snap.notifications ? root.snap.notifications.count : 0) + ")" },
                            { id: "media", label: "Audio Deck" }
                        ]
                        onSelected: id => root.activeTab = id
                    }

                    MW.MWButton {
                        iconGlyph: "󰒓"
                        variant: "secondary"
                        heightPx: 30
                        horizontalPad: 8
                        onClicked: {
                            root.execAction("open-settings", root.activeTab === "notifications" ? "notifications" : (root.activeTab === "media" ? "media" : "appearance"));
                            root.hidePopover();
                        }
                    }

                    MW.MWButton {
                        iconGlyph: "󰅖"
                        variant: "secondary"
                        heightPx: 30
                        horizontalPad: 8
                        onClicked: root.hidePopover()
                    }
                }

                // =============================================================
                // TAB 1: SYSTEM CONSOLE (3-Col Radios + Split Audio/Meter + Full Power Bar)
                // =============================================================
                Flickable {
                    visible: root.activeTab === "control"
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    implicitHeight: Math.min(590, ccBody.implicitHeight)
                    contentHeight: ccBody.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    ColumnLayout {
                        id: ccBody
                        width: parent.width
                        spacing: 10
                        readonly property int col3W: Math.floor((width - 16) / 3)
                        readonly property int leftDeckW: Math.floor(width * 0.58)
                        readonly property int rightMeterW: width - leftDeckW - 10

                        // Row 1: 3-Column Equal Radio & Switch Strip
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            // Card 1: Wi-Fi Radio
                            MW.MWCard {
                                Layout.preferredWidth: ccBody.col3W
                                Layout.minimumWidth: ccBody.col3W
                                Layout.maximumWidth: ccBody.col3W
                                implicitHeight: 68
                                selected: !!root.snap.connectivity.wifiEnabled
                                accentStripe: true
                                ColumnLayout {
                                    anchors.fill: parent; anchors.margins: 9; spacing: 4
                                    RowLayout {
                                        Layout.fillWidth: true; spacing: 6
                                        Text { text: root.snap.connectivity.wifiEnabled ? "󰤨" : "󰤭"; font.family: DS.Tokens.fontMono; font.pixelSize: 15; color: root.snap.connectivity.wifiEnabled ? DS.Tokens.accent : DS.Tokens.textMuted }
                                        Text { text: "Wi-Fi"; font.family: DS.Tokens.fontSans; font.pixelSize: 12; font.weight: Font.Bold; color: DS.Tokens.textPrimary; Layout.fillWidth: true }
                                        MW.MWButton { iconGlyph: root.connExpanded ? "󰅃" : "󰅀"; variant: "ghost"; heightPx: 20; horizontalPad: 4; onClicked: root.connExpanded = !root.connExpanded }
                                    }
                                    Text {
                                        text: root.snap.connectivity.ssid || (root.snap.connectivity.wifiEnabled ? "Ready" : "Off")
                                        font.family: DS.Tokens.fontMono; font.pixelSize: 10; color: DS.Tokens.textSecondary; elide: Text.ElideRight; Layout.fillWidth: true
                                    }
                                }
                                MouseArea {
                                    anchors.fill: parent; anchors.rightMargin: 28; cursorShape: Qt.PointingHandCursor
                                    onClicked: root.execAction("toggle-wifi", "")
                                }
                            }

                            // Card 2: Bluetooth Radio
                            MW.MWCard {
                                Layout.preferredWidth: ccBody.col3W
                                Layout.minimumWidth: ccBody.col3W
                                Layout.maximumWidth: ccBody.col3W
                                implicitHeight: 68
                                selected: !!root.snap.connectivity.btEnabled
                                accentStripe: true
                                ColumnLayout {
                                    anchors.fill: parent; anchors.margins: 9; spacing: 4
                                    RowLayout {
                                        Layout.fillWidth: true; spacing: 6
                                        Text { text: root.snap.connectivity.btEnabled ? "󰂯" : "󰂲"; font.family: DS.Tokens.fontMono; font.pixelSize: 15; color: root.snap.connectivity.btEnabled ? DS.Tokens.accent : DS.Tokens.textMuted }
                                        Text { text: "Bluetooth"; font.family: DS.Tokens.fontSans; font.pixelSize: 12; font.weight: Font.Bold; color: DS.Tokens.textPrimary; Layout.fillWidth: true }
                                        MW.MWButton { iconGlyph: root.connExpanded ? "󰅃" : "󰅀"; variant: "ghost"; heightPx: 20; horizontalPad: 4; onClicked: root.connExpanded = !root.connExpanded }
                                    }
                                    Text {
                                        text: root.snap.connectivity.btDevice || (root.snap.connectivity.btEnabled ? "Discoverable" : "Off")
                                        font.family: DS.Tokens.fontMono; font.pixelSize: 10; color: DS.Tokens.textSecondary; elide: Text.ElideRight; Layout.fillWidth: true
                                    }
                                }
                                MouseArea {
                                    anchors.fill: parent; anchors.rightMargin: 28; cursorShape: Qt.PointingHandCursor
                                    onClicked: root.execAction("toggle-bt", "")
                                }
                            }

                            // Card 3: Focus / Awake / Privacy Compact Switch Triad
                            MW.MWCard {
                                Layout.preferredWidth: ccBody.col3W
                                Layout.minimumWidth: ccBody.col3W
                                Layout.maximumWidth: ccBody.col3W
                                implicitHeight: 68
                                level: 0
                                RowLayout {
                                    anchors.fill: parent; anchors.margins: 6; spacing: 4
                                    MW.MWButton {
                                        Layout.fillWidth: true; Layout.fillHeight: true
                                        iconGlyph: "󰂛"
                                        text: "DND"
                                        selected: !!root.snap.focus.dnd
                                        onClicked: root.execAction("toggle-dnd", "")
                                    }
                                    MW.MWButton {
                                        Layout.fillWidth: true; Layout.fillHeight: true
                                        iconGlyph: "󰅶"
                                        selected: !!root.snap.focus.caffeine
                                        onClicked: root.execAction("toggle-caffeine", "")
                                    }
                                    MW.MWButton {
                                        Layout.fillWidth: true; Layout.fillHeight: true
                                        iconGlyph: root.snap.focus.recording ? "󰑊" : (root.snap.focus.cameraActive ? "󰄀" : "󰒃")
                                        selected: !!root.snap.focus.privacy
                                        errorState: !!root.snap.focus.recording
                                        onClicked: root.execAction(root.snap.focus.recording ? "toggle-record" : "toggle-privacy", "")
                                    }
                                }
                            }
                        }

                        // Expandable Wi-Fi Networks & Bluetooth Paired Drawer
                        MW.MWCard {
                            visible: root.connExpanded
                            Layout.fillWidth: true
                            implicitHeight: connListCol.implicitHeight + 16
                            level: 0
                            ColumnLayout {
                                id: connListCol
                                anchors.fill: parent; anchors.margins: 8; spacing: 4
                                Text {
                                    visible: (root.snap.connectivity.wifiNetworks || []).length > 0
                                    text: "WI-FI NETWORKS"
                                    font.family: DS.Tokens.fontMono; font.pixelSize: 10; font.weight: Font.Bold; color: DS.Tokens.accent
                                }
                                Repeater {
                                    model: root.snap.connectivity.wifiNetworks || []
                                    delegate: MW.MWButton {
                                        required property var modelData
                                        Layout.fillWidth: true; heightPx: 26
                                        iconGlyph: modelData.active ? "󰄬" : "󰤨"
                                        text: modelData.ssid + " (" + modelData.signal + "%)"
                                        selected: !!modelData.active; variant: "ghost"
                                        onClicked: root.execAction("connect-wifi", modelData.ssid)
                                    }
                                }
                                Text {
                                    visible: (root.snap.connectivity.btDevices || []).length > 0
                                    text: "BLUETOOTH DEVICES"
                                    font.family: DS.Tokens.fontMono; font.pixelSize: 10; font.weight: Font.Bold; color: DS.Tokens.accent
                                }
                                Repeater {
                                    model: root.snap.connectivity.btDevices || []
                                    delegate: MW.MWButton {
                                        required property var modelData
                                        Layout.fillWidth: true; heightPx: 26
                                        iconGlyph: modelData.connected ? "󰂱" : "󰂯"
                                        text: modelData.name
                                        selected: !!modelData.connected; variant: "ghost"
                                        onClicked: root.execAction("toggle-bt-device", modelData.mac)
                                    }
                                }
                            }
                        }

                        // Row 2: Split Asymmetric Workbench (Audio/Display Deck Left | Live Telemetry Right)
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10

                            // Left Column: Audio & Display Faders
                            ColumnLayout {
                                Layout.preferredWidth: ccBody.leftDeckW
                                Layout.minimumWidth: ccBody.leftDeckW
                                Layout.maximumWidth: ccBody.leftDeckW
                                spacing: 10

                                // Audio Fader Card
                                MW.MWCard {
                                    Layout.fillWidth: true
                                    implicitHeight: audioCol.implicitHeight + 20
                                    ColumnLayout {
                                        id: audioCol
                                        anchors.fill: parent; anchors.margins: 10; spacing: 8

                                        RowLayout {
                                            Layout.fillWidth: true; spacing: 6
                                            Text {
                                                text: "OUTPUT · " + (root.snap.audio.sinkDesc || "Default")
                                                font.family: DS.Tokens.fontMono; font.pixelSize: 10; font.weight: Font.Bold; color: DS.Tokens.textMuted
                                                elide: Text.ElideRight; Layout.fillWidth: true
                                            }
                                            MW.MWBadge { visible: !!(root.snap.audio.codec); text: root.snap.audio.codec; monospace: true; tone: "accent" }
                                            MW.MWBadge { text: root.snap.audio.muted ? "MUTE" : (root.snap.audio.volume + "%"); monospace: true; tone: root.snap.audio.muted ? "error" : "accent" }
                                        }

                                        RowLayout {
                                            Layout.fillWidth: true; spacing: 8
                                            MW.MWButton { iconGlyph: root.snap.audio.muted ? "󰝟" : "󰕾"; heightPx: 28; horizontalPad: 7; errorState: !!root.snap.audio.muted; onClicked: root.execAction("toggle-mute", "") }
                                            MW.MWSlider {
                                                Layout.fillWidth: true
                                                value: root.snap.audio.volume
                                                maximumValue: 100
                                                fillColor: root.snap.audio.muted ? DS.Tokens.textMuted : DS.Tokens.accent
                                                onCommitted: v => root.execAction("set-volume", v)
                                            }
                                            MW.MWButton { iconGlyph: root.snap.audio.micMuted ? "󰍭" : "󰍬"; heightPx: 28; horizontalPad: 7; errorState: !!root.snap.audio.micMuted; onClicked: root.execAction("toggle-mic-mute", "") }
                                        }

                                        Flow {
                                            visible: (root.snap.audio.sinks || []).length > 1
                                            Layout.fillWidth: true; spacing: 5
                                            Repeater {
                                                model: root.snap.audio.sinks || []
                                                delegate: MW.MWButton {
                                                    required property var modelData
                                                    heightPx: 22; horizontalPad: 7
                                                    text: modelData.desc.slice(0, 18)
                                                    selected: !!modelData.active
                                                    onClicked: root.execAction("set-sink", modelData.name)
                                                }
                                            }
                                        }

                                        ColumnLayout {
                                            visible: (root.snap.audio.apps || []).length > 0
                                            Layout.fillWidth: true; spacing: 4
                                            Repeater {
                                                model: root.snap.audio.apps || []
                                                delegate: RowLayout {
                                                    required property var modelData
                                                    Layout.fillWidth: true; spacing: 6
                                                    Text { text: modelData.name; font.family: DS.Tokens.fontSans; font.pixelSize: 11; color: DS.Tokens.textSecondary; elide: Text.ElideRight; Layout.preferredWidth: 74 }
                                                    MW.MWSlider { Layout.fillWidth: true; value: modelData.volume; maximumValue: 100; onCommitted: v => root.execAction("set-app-volume", modelData.index, v) }
                                                    Text { text: modelData.volume + "%"; font.family: DS.Tokens.fontMono; font.pixelSize: 10; color: DS.Tokens.textMuted; Layout.preferredWidth: 30; horizontalAlignment: Text.AlignRight }
                                                }
                                            }
                                        }
                                    }
                                }

                                // Display Calibration Card
                                MW.MWCard {
                                    Layout.fillWidth: true
                                    implicitHeight: dispCol.implicitHeight + 20
                                    ColumnLayout {
                                        id: dispCol
                                        anchors.fill: parent; anchors.margins: 10; spacing: 8
                                        RowLayout {
                                            Layout.fillWidth: true
                                            Text { text: "DISPLAY · " + (root.snap.display.monitorLabel || "Panel"); font.family: DS.Tokens.fontMono; font.pixelSize: 10; font.weight: Font.Bold; color: DS.Tokens.textMuted; elide: Text.ElideRight; Layout.fillWidth: true }
                                            MW.MWBadge { text: root.snap.display.brightness + "%"; monospace: true }
                                        }
                                        RowLayout {
                                            Layout.fillWidth: true; spacing: 8
                                            Text { text: "󰃠"; font.family: DS.Tokens.fontMono; font.pixelSize: 14; color: DS.Tokens.warning }
                                            MW.MWSlider {
                                                Layout.fillWidth: true
                                                value: root.snap.display.brightness; minimumValue: 1; maximumValue: 100
                                                fillColor: DS.Tokens.warning
                                                onCommitted: v => root.execAction("set-brightness", v)
                                            }
                                            MW.MWButton { text: "Night"; iconGlyph: "󰖔"; heightPx: 26; horizontalPad: 8; selected: !!root.snap.display.nightLight; onClicked: root.execAction("toggle-night-light", "") }
                                        }
                                    }
                                }
                            }

                            // Right Column: Live Telemetry Gauge Sheet
                            MW.MWCard {
                                Layout.preferredWidth: ccBody.rightMeterW
                                Layout.minimumWidth: ccBody.rightMeterW
                                Layout.maximumWidth: ccBody.rightMeterW
                                Layout.fillHeight: true
                                level: 0
                                ColumnLayout {
                                    anchors.fill: parent; anchors.margins: 10; spacing: 8
                                    Text { text: "TELEMETRY"; font.family: DS.Tokens.fontMono; font.pixelSize: 10; font.weight: Font.Bold; color: DS.Tokens.accent }

                                    // CPU Bar
                                    ColumnLayout {
                                        Layout.fillWidth: true; spacing: 3
                                        RowLayout {
                                            Layout.fillWidth: true
                                            Text { text: "CPU"; font.family: DS.Tokens.fontSans; font.pixelSize: 11; color: DS.Tokens.textSecondary; Layout.fillWidth: true }
                                            Text { text: Math.round(root.snap.performance.cpu_pct || 0) + "%"; font.family: DS.Tokens.fontMono; font.pixelSize: 11; font.weight: Font.Bold; color: DS.Tokens.textPrimary }
                                        }
                                        Rectangle {
                                            Layout.fillWidth: true; height: 4; radius: 2; color: DS.Tokens.bgControl
                                            Rectangle { width: Math.max(2, parent.width * Math.min(1, (root.snap.performance.cpu_pct || 0) / 100)); height: parent.height; radius: 2; color: DS.Tokens.accent }
                                        }
                                    }

                                    // RAM Bar
                                    ColumnLayout {
                                        Layout.fillWidth: true; spacing: 3
                                        RowLayout {
                                            Layout.fillWidth: true
                                            Text { text: "RAM"; font.family: DS.Tokens.fontSans; font.pixelSize: 11; color: DS.Tokens.textSecondary; Layout.fillWidth: true }
                                            Text { text: Math.round(root.snap.performance.ram_pct || 0) + "%"; font.family: DS.Tokens.fontMono; font.pixelSize: 11; font.weight: Font.Bold; color: DS.Tokens.textPrimary }
                                        }
                                        Rectangle {
                                            Layout.fillWidth: true; height: 4; radius: 2; color: DS.Tokens.bgControl
                                            Rectangle { width: Math.max(2, parent.width * Math.min(1, (root.snap.performance.ram_pct || 0) / 100)); height: parent.height; radius: 2; color: DS.Tokens.accentAlt }
                                        }
                                    }

                                    // Battery Bar
                                    ColumnLayout {
                                        Layout.fillWidth: true; spacing: 3
                                        RowLayout {
                                            Layout.fillWidth: true
                                            Text { text: "CELL"; font.family: DS.Tokens.fontSans; font.pixelSize: 11; color: DS.Tokens.textSecondary; Layout.fillWidth: true }
                                            Text { text: root.snap.power.present ? (root.snap.power.capacity_pct + "%") : "AC"; font.family: DS.Tokens.fontMono; font.pixelSize: 11; font.weight: Font.Bold; color: DS.Tokens.green }
                                        }
                                        Rectangle {
                                            Layout.fillWidth: true; height: 4; radius: 2; color: DS.Tokens.bgControl
                                            Rectangle { width: Math.max(2, parent.width * Math.min(1, (root.snap.power.capacity_pct || 100) / 100)); height: parent.height; radius: 2; color: DS.Tokens.green }
                                        }
                                    }

                                    Rectangle { Layout.fillWidth: true; height: 1; color: DS.Tokens.borderHairline }

                                    Text {
                                        text: ((root.snap.performance.temp_c !== null && root.snap.performance.temp_c !== undefined) ? ("Temp: " + root.snap.performance.temp_c + "°C") : "Temp: --")
                                        font.family: DS.Tokens.fontMono; font.pixelSize: 10; color: DS.Tokens.textSecondary
                                    }
                                    Text {
                                        text: "Mem: " + (Math.round((root.snap.performance.ram_used_mb || 0) / 1024 * 10) / 10) + "/" + (Math.round((root.snap.performance.ram_total_mb || 0) / 1024 * 10) / 10) + "G"
                                        font.family: DS.Tokens.fontMono; font.pixelSize: 10; color: DS.Tokens.textMuted
                                    }
                                    Text {
                                        visible: root.snap.connectivity.vpnActive
                                        text: "VPN: " + (root.snap.connectivity.vpnName || "On")
                                        font.family: DS.Tokens.fontMono; font.pixelSize: 10; color: DS.Tokens.green; elide: Text.ElideRight; Layout.fillWidth: true
                                    }
                                    Item { Layout.fillHeight: true }
                                }
                            }
                        }

                        // Row 3: Full-Width Power Profile & Cell Health Strip (Zero label truncation!)
                        MW.MWCard {
                            Layout.fillWidth: true
                            implicitHeight: 54
                            RowLayout {
                                anchors.fill: parent; anchors.margins: 10; spacing: 10
                                ColumnLayout {
                                    spacing: 1
                                    Text { text: "POWER PROFILE"; font.family: DS.Tokens.fontMono; font.pixelSize: 10; font.weight: Font.Bold; color: DS.Tokens.textMuted }
                                    Text {
                                        text: (root.snap.power.present ? (root.snap.power.capacity_pct + "% " + (root.snap.power.status || "")) : "AC Mains") +
                                              ((root.snap.power.health_pct !== null && root.snap.power.health_pct !== undefined) ? (" · " + Math.round(root.snap.power.health_pct) + "% Health") : "")
                                        font.family: DS.Tokens.fontMono; font.pixelSize: 10; color: DS.Tokens.textSecondary
                                    }
                                }
                                Item { Layout.fillWidth: true }
                                MW.MWSegmentedControl {
                                    implicitWidth: 264
                                    implicitHeight: 30
                                    currentId: root.snap.power.profile || "balanced"
                                    items: [
                                        { id: "power-saver", label: "Saver" },
                                        { id: "balanced", label: "Balanced" },
                                        { id: "performance", label: "Performance" }
                                    ]
                                    onSelected: id => root.execAction("set-power-profile", id)
                                }
                            }
                        }
                    }
                }

                // =============================================================
                // TAB 2: MERIDIAN NOTIFICATION INBOX
                // =============================================================
                ColumnLayout {
                    visible: root.activeTab === "notifications"
                    Layout.fillWidth: true
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true; spacing: 6
                        MW.MWTextField {
                            Layout.fillWidth: true
                            placeholder: "Filter notifications..."
                            onTextEdited: v => root.notifSearch = v.toLowerCase().trim()
                        }
                        MW.MWSegmentedControl {
                            implicitWidth: 132; implicitHeight: 34
                            currentId: root.notifMode
                            items: [ { id: "grouped", label: "Stacks" }, { id: "all", label: "All" } ]
                            onSelected: id => root.notifMode = id
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true; spacing: 6
                        MW.MWButton { text: root.snap.notifications.dnd ? (root.snap.notifications.dndSnooze ? ("DND " + root.snap.notifications.dndSnooze) : "DND On") : "DND"; iconGlyph: "󰂛"; selected: !!root.snap.notifications.dnd; heightPx: 26; onClicked: root.execAction("toggle-dnd", "") }
                        MW.MWButton { text: "15m"; heightPx: 26; onClicked: root.execAction("snooze-dnd", "15") }
                        MW.MWButton { text: "1h"; heightPx: 26; onClicked: root.execAction("snooze-dnd", "60") }
                        Item { Layout.fillWidth: true }
                        MW.MWButton { text: "Clear All"; variant: "danger"; heightPx: 26; disabled: (root.snap.notifications.count || 0) === 0; onClicked: root.execAction("clear-notifs", "") }
                    }

                    MW.MWCard {
                        visible: !!root.snap.notifications.shielded
                        Layout.fillWidth: true; implicitHeight: 34; level: 0; accentStripe: true; selected: true
                        RowLayout {
                            anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10; spacing: 8
                            Text { text: "󰒃"; font.family: DS.Tokens.fontMono; font.pixelSize: 13; color: DS.Tokens.accent }
                            Text { text: "Privacy Shield active — notification bodies redacted"; font.family: DS.Tokens.fontSans; font.pixelSize: 11; color: DS.Tokens.textSecondary; elide: Text.ElideRight; Layout.fillWidth: true }
                        }
                    }

                    ListView {
                        visible: root.notifMode === "grouped" && (root.snap.notifications.groups || []).length > 0
                        Layout.fillWidth: true; Layout.preferredHeight: 400; clip: true; spacing: 6
                        model: (root.snap.notifications.groups || []).filter(g => !root.notifSearch || g.app.toLowerCase().includes(root.notifSearch) || (g.items || []).some(n => (n.summary + " " + n.body).toLowerCase().includes(root.notifSearch)))
                        delegate: MW.MWCard {
                            id: grpCard
                            required property var modelData
                            readonly property bool isExp: root.expandedGroupApp === modelData.app || (root.snap.notifications.groups || []).length <= 2
                            width: ListView.view.width
                            implicitHeight: grpCol.implicitHeight + 16
                            accentStripe: true
                            selected: true
                            errorState: modelData.urgency === "critical"

                            ColumnLayout {
                                id: grpCol
                                anchors.fill: parent; anchors.margins: 9; spacing: 5
                                RowLayout {
                                    Layout.fillWidth: true; spacing: 6
                                    Text { text: grpCard.modelData.app.toUpperCase() + (grpCard.modelData.latestTime ? (" · " + grpCard.modelData.latestTime) : ""); font.family: DS.Tokens.fontMono; font.pixelSize: 10; font.weight: Font.Bold; color: DS.Tokens.accent; Layout.fillWidth: true; elide: Text.ElideRight }
                                    MW.MWBadge { text: String(grpCard.modelData.count); monospace: true }
                                    MW.MWButton { text: grpCard.modelData.muted ? "Unmute" : "Mute"; variant: "ghost"; heightPx: 22; horizontalPad: 6; onClicked: root.execAction(grpCard.modelData.muted ? "unmute-app" : "mute-app", grpCard.modelData.app) }
                                    MW.MWButton { iconGlyph: grpCard.isExp ? "󰅀" : "󰅂"; variant: "ghost"; heightPx: 22; horizontalPad: 6; onClicked: root.expandedGroupApp = (root.expandedGroupApp === grpCard.modelData.app ? "" : grpCard.modelData.app) }
                                    MW.MWButton { iconGlyph: "󰅖"; variant: "ghost"; heightPx: 22; horizontalPad: 6; onClicked: root.execAction("dismiss-app", grpCard.modelData.app) }
                                }
                                Repeater {
                                    model: grpCard.isExp ? (grpCard.modelData.items || []) : (grpCard.modelData.items || []).slice(0, 1)
                                    delegate: ColumnLayout {
                                        id: subItem
                                        required property var modelData
                                        Layout.fillWidth: true; spacing: 3
                                        Rectangle { Layout.fillWidth: true; height: 1; color: DS.Tokens.borderHairline }
                                        RowLayout {
                                            Layout.fillWidth: true
                                            Text { text: subItem.modelData.summary; font.family: DS.Tokens.fontSans; font.pixelSize: 12; font.weight: Font.DemiBold; color: DS.Tokens.textPrimary; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                                            MW.MWButton { iconGlyph: "󰅖"; variant: "ghost"; heightPx: 20; horizontalPad: 4; onClicked: root.execAction("dismiss-notif", subItem.modelData.id) }
                                        }
                                        Text { visible: !!subItem.modelData.body; text: subItem.modelData.body; font.family: DS.Tokens.fontSans; font.pixelSize: 11; color: DS.Tokens.textSecondary; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                                        RowLayout {
                                            visible: !!subItem.modelData.otp || !!subItem.modelData.url; spacing: 6
                                            MW.MWButton { visible: !!subItem.modelData.otp; text: "Copy " + subItem.modelData.otp; variant: "primary"; heightPx: 22; horizontalPad: 8; onClicked: root.execAction("copy", subItem.modelData.otp) }
                                            MW.MWButton { visible: !!subItem.modelData.url; text: "Open Link"; heightPx: 22; horizontalPad: 8; onClicked: root.execAction("open-url", subItem.modelData.url) }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    ListView {
                        visible: root.notifMode === "all" && (root.snap.notifications.items || []).length > 0
                        Layout.fillWidth: true; Layout.preferredHeight: 400; clip: true; spacing: 6
                        model: (root.snap.notifications.items || []).filter(n => !root.notifSearch || (n.app + " " + n.summary + " " + n.body).toLowerCase().includes(root.notifSearch))
                        delegate: MW.MWCard {
                            id: flatCard
                            required property var modelData
                            width: ListView.view.width
                            implicitHeight: nCol.implicitHeight + 16
                            accentStripe: true; selected: modelData.urgency !== "low"
                            errorState: modelData.urgency === "critical"
                            ColumnLayout {
                                id: nCol; anchors.fill: parent; anchors.margins: 9; spacing: 4
                                RowLayout {
                                    Layout.fillWidth: true
                                    Text { text: flatCard.modelData.app.toUpperCase() + (flatCard.modelData.time ? " · " + flatCard.modelData.time : ""); font.family: DS.Tokens.fontMono; font.pixelSize: 10; font.weight: Font.Bold; color: DS.Tokens.accent; Layout.fillWidth: true }
                                    MW.MWButton { iconGlyph: "󰅖"; variant: "ghost"; heightPx: 20; horizontalPad: 4; onClicked: root.execAction("dismiss-notif", flatCard.modelData.id) }
                                }
                                Text { text: flatCard.modelData.summary; font.family: DS.Tokens.fontSans; font.pixelSize: 12; font.weight: Font.DemiBold; color: DS.Tokens.textPrimary; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                                Text { visible: !!flatCard.modelData.body; text: flatCard.modelData.body; font.family: DS.Tokens.fontSans; font.pixelSize: 11; color: DS.Tokens.textSecondary; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                                RowLayout {
                                    visible: !!flatCard.modelData.otp || !!flatCard.modelData.url; spacing: 6
                                    MW.MWButton { visible: !!flatCard.modelData.otp; text: "Copy " + flatCard.modelData.otp; variant: "primary"; heightPx: 22; horizontalPad: 8; onClicked: root.execAction("copy", flatCard.modelData.otp) }
                                    MW.MWButton { visible: !!flatCard.modelData.url; text: "Open Link"; heightPx: 22; horizontalPad: 8; onClicked: root.execAction("open-url", flatCard.modelData.url) }
                                }
                            }
                        }
                    }

                    MW.MWCard {
                        visible: (root.snap.notifications.count || 0) === 0
                        Layout.fillWidth: true; implicitHeight: 130; level: 0
                        ColumnLayout {
                            anchors.centerIn: parent; spacing: 6
                            Text { Layout.alignment: Qt.AlignHCenter; text: "󰂜"; font.family: DS.Tokens.fontMono; font.pixelSize: 24; color: DS.Tokens.textMuted }
                            Text { Layout.alignment: Qt.AlignHCenter; text: "Inbox Clear"; font.family: DS.Tokens.fontSans; font.pixelSize: 13; font.weight: Font.DemiBold; color: DS.Tokens.textPrimary }
                        }
                    }
                }

                // =============================================================
                // TAB 3: WIDESCREEN AUDIO DECK
                // =============================================================
                ColumnLayout {
                    visible: root.activeTab === "media"
                    Layout.fillWidth: true
                    spacing: 10

                    MW.MWCard {
                        Layout.fillWidth: true
                        implicitHeight: mCol.implicitHeight + 24

                        ColumnLayout {
                            id: mCol; anchors.fill: parent; anchors.margins: 12; spacing: 12

                            RowLayout {
                                Layout.fillWidth: true; spacing: 14
                                Rectangle {
                                    width: 86; height: 86; radius: 6; color: DS.Tokens.bgSunken; clip: true
                                    border.width: 1; border.color: root.snap.media.playing ? DS.Tokens.accent : DS.Tokens.borderHairline
                                    Image { anchors.fill: parent; source: (root.snap.media.active && root.snap.media.artUrl) ? root.snap.media.artUrl : ""; fillMode: Image.PreserveAspectCrop; visible: !!root.snap.media.active && !!root.snap.media.artUrl }
                                    Text { anchors.centerIn: parent; text: "󰎈"; font.family: DS.Tokens.fontMono; font.pixelSize: 28; color: root.snap.media.playing ? DS.Tokens.accent : DS.Tokens.textMuted; visible: !root.snap.media.active || !root.snap.media.artUrl }
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 5
                                    RowLayout {
                                        Layout.fillWidth: true; spacing: 6
                                        MW.MWBadge { text: root.snap.media.playerName || "MPRIS"; monospace: true; tone: root.snap.media.playing ? "accent" : "neutral" }
                                        MW.MWBadge { visible: !!root.snap.media.playing; text: "PLAYING"; monospace: true; tone: "success" }
                                        Item { Layout.fillWidth: true }
                                        MW.MWButton { iconGlyph: root.snap.media.liked ? "󰋑" : "󰋕"; variant: "ghost"; heightPx: 24; horizontalPad: 6; selected: !!root.snap.media.liked; onClicked: root.execAction("media-like", "") }
                                    }
                                    Text { text: root.snap.media.title || "No Active Track"; font.family: DS.Tokens.fontSans; font.pixelSize: 15; font.weight: Font.Bold; color: DS.Tokens.textPrimary; elide: Text.ElideRight; Layout.fillWidth: true }
                                    Text { text: root.snap.media.artist || "Open any MPRIS player"; font.family: DS.Tokens.fontSans; font.pixelSize: 12; color: DS.Tokens.textSecondary; elide: Text.ElideRight; Layout.fillWidth: true }
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true; spacing: 4
                                MW.MWSlider { Layout.fillWidth: true; value: root.snap.media.position || 0; minimumValue: 0; maximumValue: Math.max(1, root.snap.media.duration || 1); stepSize: 5; onCommitted: v => root.execAction("media-seek", v) }
                                RowLayout {
                                    Layout.fillWidth: true
                                    Text { text: root.snap.media.positionStr || "0:00"; font.family: DS.Tokens.fontMono; font.pixelSize: 10; color: DS.Tokens.textMuted }
                                    Item { Layout.fillWidth: true }
                                    Text { text: root.snap.media.durationStr || "0:00"; font.family: DS.Tokens.fontMono; font.pixelSize: 10; color: DS.Tokens.textMuted }
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                MW.MWButton { iconGlyph: "󰒟"; variant: "ghost"; heightPx: 30; horizontalPad: 8; selected: !!root.snap.media.shuffle; onClicked: root.execAction("media-shuffle", "") }
                                Item { Layout.fillWidth: true }
                                MW.MWButton { iconGlyph: "󰒮"; heightPx: 34; horizontalPad: 12; onClicked: root.execAction("media-prev", "") }
                                MW.MWButton { iconGlyph: root.snap.media.playing ? "󰏤" : "󰐊"; variant: "primary"; heightPx: 38; horizontalPad: 18; onClicked: root.execAction("media-play-pause", "") }
                                MW.MWButton { iconGlyph: "󰒭"; heightPx: 34; horizontalPad: 12; onClicked: root.execAction("media-next", "") }
                                Item { Layout.fillWidth: true }
                                MW.MWButton { iconGlyph: "󰑖"; variant: "ghost"; heightPx: 30; horizontalPad: 8; selected: (root.snap.media.loop && root.snap.media.loop !== "None"); onClicked: root.execAction("media-loop", "") }
                            }

                            RowLayout {
                                Layout.fillWidth: true; spacing: 8
                                Text { text: "󰕾"; font.family: DS.Tokens.fontMono; font.pixelSize: 13; color: DS.Tokens.textMuted }
                                MW.MWSlider {
                                    Layout.fillWidth: true
                                    value: root.snap.media.appVolume !== undefined ? root.snap.media.appVolume : root.snap.audio.volume
                                    maximumValue: 100
                                    onCommitted: v => root.execAction("set-volume", v)
                                }
                                Text { text: Math.round(root.snap.media.appVolume !== undefined ? root.snap.media.appVolume : root.snap.audio.volume) + "%"; font.family: DS.Tokens.fontMono; font.pixelSize: 10; color: DS.Tokens.textMuted; Layout.preferredWidth: 32; horizontalAlignment: Text.AlignRight }
                            }

                            MW.MWButton {
                                Layout.fillWidth: true; heightPx: 26; variant: "ghost"
                                text: root.mediaDrawerOpen ? "Hide Lyrics & Album" : "Synced Lyrics & Details"
                                iconGlyph: root.mediaDrawerOpen ? "󰅃" : "󰅀"
                                onClicked: root.mediaDrawerOpen = !root.mediaDrawerOpen
                            }

                            MW.MWCard {
                                visible: root.mediaDrawerOpen
                                Layout.fillWidth: true; implicitHeight: drawerCol.implicitHeight + 16; level: 0
                                ColumnLayout {
                                    id: drawerCol
                                    anchors.fill: parent; anchors.margins: 8; spacing: 4
                                    Text { visible: !!(root.snap.media.lyricsLine && root.snap.media.lyricsLine !== ""); text: "“" + root.snap.media.lyricsLine + "”"; font.family: DS.Tokens.fontSans; font.pixelSize: 12; font.italic: true; color: DS.Tokens.textPrimary; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                                    Text { text: (root.snap.media.album ? ("Album: " + root.snap.media.album + " · ") : "") + "State: " + (root.snap.media.status || "Stopped"); font.family: DS.Tokens.fontSans; font.pixelSize: 11; color: DS.Tokens.textMuted; elide: Text.ElideRight; Layout.fillWidth: true }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
