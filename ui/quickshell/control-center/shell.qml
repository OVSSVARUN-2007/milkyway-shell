// Unified Quickshell Control Center, Notification Center & Media Pill (Milkyway v8.0.0).
// Consumes Milkyway.DesignSystem tokens and delegates all mutations to system adapters via cc-backend.py.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "../../design-system" as DS

ShellRoot {
    id: root

    DS.DesignTokens {
        id: ds
    }

    readonly property string repoDir: {
        const p = String(Qt.resolvedUrl(".")).replace(/^file:\/\//, "");
        return p.replace(/\/ui\/quickshell\/control-center\/?$/, "");
    }
    readonly property string backendPy: repoDir + "/ui/quickshell/control-center/cc-backend.py"
    readonly property string popoverStateFile: (Quickshell.env("XDG_CACHE_HOME") || (Quickshell.env("HOME") + "/.cache")) + "/waybar-shell/qs-popover.json"

    property bool panelOpen: false
    property string activeTab: "control" // control | notifications | media
    property string notifSearch: ""
    property var snap: ({
        connectivity: { wifiEnabled: false, ssid: "", btEnabled: false, btDevice: "" },
        audio: { volume: 50, muted: false, micMuted: false, sinkDesc: "Default Output", apps: [] },
        display: { brightness: 70, monitorLabel: "Display", nightLight: false },
        performance: { cpu_pct: 0, ram_pct: 0, ram_used_mb: 0, ram_total_mb: 0, temp_c: null, gpu_pct: null },
        power: { present: false, capacity_pct: 100, status: "AC", profile: "balanced", power_watts: null, health_pct: null },
        focus: { dnd: false, caffeine: false, recording: false, privacy: false },
        notifications: { count: 0, dnd: false, items: [] },
        media: { active: false, title: "Nothing Playing", artist: "", playing: false, position: 0, duration: 1, artUrl: "" }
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
        execAction("noop", "");
        Quickshell.execDetached(["python3", "-c",
            "import json,os,pathlib; p=pathlib.Path(os.environ.get('XDG_CACHE_HOME', os.path.expanduser('~/.cache')))/'waybar-shell'/'qs-popover.json'; p.parent.mkdir(parents=True,exist_ok=True); p.write_text(json.dumps({'open':False,'tab':'" + activeTab + "'}))"
        ]);
    }

    function refreshSnapshot() {
        if (!snapProc.running) snapProc.running = true;
    }

    function execAction(act, val) {
        if (!act || act === "noop") return;
        const cmd = val !== undefined && val !== "" ? ["python3", backendPy, "--action", act, String(val)] : ["python3", backendPy, "--action", act];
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
        interval: root.panelOpen ? 1800 : 12000
        running: root.panelOpen
        repeat: true
        onTriggered: root.refreshSnapshot()
    }

    Process {
        id: snapProc
        command: ["python3", root.backendPy, "--snapshot"]
        stdout: StdioCollector {
            onStreamFinished: {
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
            top: true
            right: true
        }
        margins {
            top: 44
            right: 14
        }
        implicitWidth: 420
        implicitHeight: Math.min(720, Math.max(400, contentCol.implicitHeight + 28))
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
        color: "transparent"

        Rectangle {
            id: surface
            anchors.fill: parent
            radius: ds.radiusCard
            color: ds.bgSurface
            opacity: root.panelOpen ? ds.surfaceOpacity : 0.0
            border.width: ds.borderWidth
            border.color: ds.borderColor

            Behavior on opacity { NumberAnimation { duration: root.panelOpen ? ds.animOpenMs : ds.animCloseMs; easing.type: Easing.OutCubic } }

            focus: true
            Keys.onEscapePressed: root.hidePopover()

            ColumnLayout {
                id: contentCol
                anchors.fill: parent
                anchors.margins: ds.spaceLg
                spacing: ds.spaceMd

                // Header Switcher Pill (Control Center | Notifications | Media)
                RowLayout {
                    Layout.fillWidth: true
                    spacing: ds.spaceSm

                    Rectangle {
                        Layout.fillWidth: true
                        height: 36
                        radius: ds.radiusPill
                        color: ds.bgElevated
                        border.width: 1
                        border.color: ds.borderColor

                        RowLayout {
                            anchors.fill: parent
                            anchors.margins: 3
                            spacing: 4

                            Repeater {
                                model: [
                                    { id: "control", label: "Control Center" },
                                    { id: "notifications", label: "Notifications (" + (root.snap.notifications ? root.snap.notifications.count : 0) + ")" },
                                    { id: "media", label: "Media" }
                                ]
                                delegate: Rectangle {
                                    required property var modelData
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    radius: Math.max(4, ds.radiusPill - 3)
                                    color: root.activeTab === modelData.id ? ds.accent : (tabMa.containsMouse ? ds.bgHover : "transparent")
                                    Behavior on color { ColorAnimation { duration: ds.animHoverMs } }

                                    Text {
                                        anchors.centerIn: parent
                                        text: modelData.label
                                        font.family: ds.fontSans
                                        font.pixelSize: ds.typeSm
                                        font.weight: root.activeTab === modelData.id ? Font.DemiBold : Font.Medium
                                        color: root.activeTab === modelData.id ? ds.onAccent : ds.textSecondary
                                    }

                                    MouseArea {
                                        id: tabMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.activeTab = modelData.id
                                    }
                                }
                            }
                        }
                    }

                    Rectangle {
                        width: 32
                        height: 32
                        radius: ds.radiusPill
                        color: closeMa.containsMouse ? ds.bgHover : ds.bgElevated
                        Text {
                            anchors.centerIn: parent
                            text: "󰅖"
                            font.family: ds.fontMono
                            font.pixelSize: 13
                            color: ds.textSecondary
                        }
                        MouseArea {
                            id: closeMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.hidePopover()
                        }
                    }
                }

                // VIEW 1: 6-Section Unified Control Center
                Flickable {
                    visible: root.activeTab === "control"
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    implicitHeight: 540
                    contentHeight: ccGrid.implicitHeight
                    clip: true

                    ColumnLayout {
                        id: ccGrid
                        width: parent.width
                        spacing: ds.spaceSm

                        // 1. Connectivity
                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: connCol.implicitHeight + 20
                            radius: ds.radiusSub
                            color: ds.bgElevated
                            border.width: 1
                            border.color: ds.borderColor

                            ColumnLayout {
                                id: connCol
                                anchors.fill: parent
                                anchors.margins: 10
                                spacing: 8

                                Text { text: "CONNECTIVITY"; font.family: ds.fontSans; font.pixelSize: ds.typeXs; font.weight: Font.Bold; color: ds.textMuted }

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8

                                    Rectangle {
                                        Layout.fillWidth: true
                                        height: 44
                                        radius: ds.radiusPill
                                        color: root.snap.connectivity.wifiEnabled ? ds.accentSoft : ds.bgPrimary
                                        border.width: 1
                                        border.color: root.snap.connectivity.wifiEnabled ? ds.accent : ds.borderColor
                                        RowLayout {
                                            anchors.fill: parent; anchors.margins: 10; spacing: 8
                                            Text { text: root.snap.connectivity.wifiEnabled ? "󰤨" : "󰤭"; font.family: ds.fontMono; font.pixelSize: 15; color: root.snap.connectivity.wifiEnabled ? ds.accent : ds.textMuted }
                                            ColumnLayout {
                                                spacing: 1
                                                Text { text: "Wi-Fi"; font.family: ds.fontSans; font.pixelSize: ds.typeSm; font.weight: Font.DemiBold; color: ds.textPrimary }
                                                Text { text: root.snap.connectivity.ssid || (root.snap.connectivity.wifiEnabled ? "On" : "Off"); font.family: ds.fontSans; font.pixelSize: ds.typeXs; color: ds.textMuted; elide: Text.ElideRight; Layout.maximumWidth: 110 }
                                            }
                                        }
                                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.execAction("toggle-wifi", "") }
                                    }

                                    Rectangle {
                                        Layout.fillWidth: true
                                        height: 44
                                        radius: ds.radiusPill
                                        color: root.snap.connectivity.btEnabled ? ds.accentSoft : ds.bgPrimary
                                        border.width: 1
                                        border.color: root.snap.connectivity.btEnabled ? ds.accent : ds.borderColor
                                        RowLayout {
                                            anchors.fill: parent; anchors.margins: 10; spacing: 8
                                            Text { text: root.snap.connectivity.btEnabled ? "󰂯" : "󰂲"; font.family: ds.fontMono; font.pixelSize: 15; color: root.snap.connectivity.btEnabled ? ds.accent : ds.textMuted }
                                            ColumnLayout {
                                                spacing: 1
                                                Text { text: "Bluetooth"; font.family: ds.fontSans; font.pixelSize: ds.typeSm; font.weight: Font.DemiBold; color: ds.textPrimary }
                                                Text { text: root.snap.connectivity.btDevice || (root.snap.connectivity.btEnabled ? "On" : "Off"); font.family: ds.fontSans; font.pixelSize: ds.typeXs; color: ds.textMuted; elide: Text.ElideRight; Layout.maximumWidth: 110 }
                                            }
                                        }
                                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.execAction("toggle-bt", "") }
                                    }
                                }
                            }
                        }

                        // 2. Audio (PipeWire-confirmed state)
                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: audioCol.implicitHeight + 20
                            radius: ds.radiusSub
                            color: ds.bgElevated
                            border.width: 1
                            border.color: ds.borderColor

                            ColumnLayout {
                                id: audioCol
                                anchors.fill: parent; anchors.margins: 10; spacing: 8
                                RowLayout {
                                    Layout.fillWidth: true
                                    Text { text: "AUDIO · " + (root.snap.audio.sinkDesc || "Output"); font.family: ds.fontSans; font.pixelSize: ds.typeXs; font.weight: Font.Bold; color: ds.textMuted; elide: Text.ElideRight; Layout.fillWidth: true }
                                    Text { text: root.snap.audio.muted ? "MUTED" : (root.snap.audio.volume + "%"); font.family: ds.fontMono; font.pixelSize: ds.typeXs; color: ds.accent }
                                }
                                RowLayout {
                                    Layout.fillWidth: true; spacing: 8
                                    Rectangle {
                                        width: 30; height: 30; radius: 8; color: ds.bgPrimary
                                        Text { anchors.centerIn: parent; text: root.snap.audio.muted ? "󰝟" : "󰕾"; font.family: ds.fontMono; font.pixelSize: 14; color: root.snap.audio.muted ? ds.danger : ds.textPrimary }
                                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.execAction("toggle-mute", "") }
                                    }
                                    Rectangle {
                                        id: volTrack
                                        Layout.fillWidth: true; height: 10; radius: 5; color: ds.bgPrimary
                                        Rectangle {
                                            width: Math.max(8, Math.min(parent.width, parent.width * Math.min(100, root.snap.audio.volume) / 100.0))
                                            height: parent.height; radius: 5
                                            color: root.snap.audio.muted ? ds.textMuted : ds.accent
                                        }
                                        MouseArea {
                                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                            onClicked: (m) => {
                                                const pct = Math.round(Math.max(0, Math.min(100, (m.x / width) * 100)));
                                                root.execAction("set-volume", pct);
                                            }
                                        }
                                    }
                                    Rectangle {
                                        width: 30; height: 30; radius: 8; color: root.snap.audio.micMuted ? ds.danger : ds.bgPrimary
                                        Text { anchors.centerIn: parent; text: root.snap.audio.micMuted ? "󰍭" : "󰍬"; font.family: ds.fontMono; font.pixelSize: 14; color: root.snap.audio.micMuted ? ds.onAccent : ds.textPrimary }
                                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.execAction("toggle-mic-mute", "") }
                                    }
                                }
                            }
                        }

                        // 3. Display
                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: dispCol.implicitHeight + 20
                            radius: ds.radiusSub
                            color: ds.bgElevated
                            border.width: 1
                            border.color: ds.borderColor

                            ColumnLayout {
                                id: dispCol
                                anchors.fill: parent; anchors.margins: 10; spacing: 8
                                RowLayout {
                                    Layout.fillWidth: true
                                    Text { text: "DISPLAY · " + (root.snap.display.monitorLabel || "Display"); font.family: ds.fontSans; font.pixelSize: ds.typeXs; font.weight: Font.Bold; color: ds.textMuted; elide: Text.ElideRight; Layout.fillWidth: true }
                                    Text { text: root.snap.display.brightness + "%"; font.family: ds.fontMono; font.pixelSize: ds.typeXs; color: ds.accent }
                                }
                                RowLayout {
                                    Layout.fillWidth: true; spacing: 8
                                    Text { text: "󰃠"; font.family: ds.fontMono; font.pixelSize: 14; color: ds.warning }
                                    Rectangle {
                                        Layout.fillWidth: true; height: 10; radius: 5; color: ds.bgPrimary
                                        Rectangle {
                                            width: Math.max(8, Math.min(parent.width, parent.width * root.snap.display.brightness / 100.0))
                                            height: parent.height; radius: 5; color: ds.warning
                                        }
                                        MouseArea {
                                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                            onClicked: (m) => {
                                                const pct = Math.round(Math.max(5, Math.min(100, (m.x / width) * 100)));
                                                root.execAction("set-brightness", pct);
                                            }
                                        }
                                    }
                                    Rectangle {
                                        height: 26; width: nlTxt.implicitWidth + 16; radius: 8
                                        color: root.snap.display.nightLight ? ds.warning : ds.bgPrimary
                                        Text { id: nlTxt; anchors.centerIn: parent; text: "Night Light"; font.family: ds.fontSans; font.pixelSize: ds.typeXs; color: root.snap.display.nightLight ? ds.onAccent : ds.textSecondary }
                                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.execAction("toggle-night-light", "") }
                                    }
                                }
                            }
                        }

                        // 4. Performance + 5. Power
                        RowLayout {
                            Layout.fillWidth: true; spacing: ds.spaceSm

                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: 88
                                radius: ds.radiusSub
                                color: ds.bgElevated
                                border.width: 1
                                border.color: ds.borderColor
                                ColumnLayout {
                                    anchors.fill: parent; anchors.margins: 10; spacing: 4
                                    Text { text: "PERFORMANCE"; font.family: ds.fontSans; font.pixelSize: ds.typeXs; font.weight: Font.Bold; color: ds.textMuted }
                                    Text { text: "CPU " + Math.round(root.snap.performance.cpu_pct || 0) + "%  ·  RAM " + Math.round(root.snap.performance.ram_pct || 0) + "%"; font.family: ds.fontMono; font.pixelSize: ds.typeSm; color: ds.textPrimary }
                                    Text {
                                        text: (root.snap.performance.temp_c !== null && root.snap.performance.temp_c !== undefined ? ("Temp " + root.snap.performance.temp_c + "°C") : "Temp N/A") +
                                              (root.snap.performance.gpu_pct !== null && root.snap.performance.gpu_pct !== undefined ? (" · GPU " + root.snap.performance.gpu_pct + "%") : "")
                                        font.family: ds.fontMono; font.pixelSize: ds.typeXs; color: ds.textSecondary
                                    }
                                }
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: 88
                                radius: ds.radiusSub
                                color: ds.bgElevated
                                border.width: 1
                                border.color: ds.borderColor
                                ColumnLayout {
                                    anchors.fill: parent; anchors.margins: 10; spacing: 4
                                    Text { text: "POWER"; font.family: ds.fontSans; font.pixelSize: ds.typeXs; font.weight: Font.Bold; color: ds.textMuted }
                                    Text { text: root.snap.power.present ? ("Battery " + root.snap.power.capacity_pct + "% (" + (root.snap.power.status || "") + ")") : "AC Power"; font.family: ds.fontMono; font.pixelSize: ds.typeXs; color: ds.textPrimary }
                                    RowLayout {
                                        spacing: 4
                                        Repeater {
                                            model: ["power-saver", "balanced", "performance"]
                                            delegate: Rectangle {
                                                required property string modelData
                                                height: 22; width: pTxt.implicitWidth + 10; radius: 6
                                                color: (root.snap.power.profile || "balanced") === modelData ? ds.accent : ds.bgPrimary
                                                Text { id: pTxt; anchors.centerIn: parent; text: modelData === "power-saver" ? "Saver" : (modelData === "balanced" ? "Bal" : "Perf"); font.family: ds.fontSans; font.pixelSize: 10; color: (root.snap.power.profile || "balanced") === modelData ? ds.onAccent : ds.textSecondary }
                                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.execAction("set-power-profile", modelData) }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // 6. Focus
                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: focusCol.implicitHeight + 20
                            radius: ds.radiusSub
                            color: ds.bgElevated
                            border.width: 1
                            border.color: ds.borderColor

                            ColumnLayout {
                                id: focusCol
                                anchors.fill: parent; anchors.margins: 10; spacing: 8
                                Text { text: "FOCUS & PRIVACY"; font.family: ds.fontSans; font.pixelSize: ds.typeXs; font.weight: Font.Bold; color: ds.textMuted }
                                RowLayout {
                                    Layout.fillWidth: true; spacing: 6
                                    Repeater {
                                        model: [
                                            { act: "toggle-dnd", label: "DND", active: root.snap.focus.dnd, glyph: "󰂛" },
                                            { act: "toggle-caffeine", label: "Awake", active: root.snap.focus.caffeine, glyph: "󰅶" },
                                            { act: "toggle-record", label: "Record", active: root.snap.focus.recording, glyph: "󰑊" },
                                            { act: "toggle-privacy", label: "Privacy", active: root.snap.focus.privacy, glyph: "󰒃" }
                                        ]
                                        delegate: Rectangle {
                                            required property var modelData
                                            Layout.fillWidth: true; height: 34; radius: ds.radiusPill
                                            color: modelData.active ? ds.accentSoft : ds.bgPrimary
                                            border.width: 1; border.color: modelData.active ? ds.accent : ds.borderColor
                                            Text { anchors.centerIn: parent; text: modelData.glyph + " " + modelData.label; font.family: ds.fontSans; font.pixelSize: ds.typeXs; font.weight: Font.Medium; color: modelData.active ? ds.accent : ds.textSecondary }
                                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.execAction(modelData.act, "") }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // VIEW 2: Notification Center
                ColumnLayout {
                    visible: root.activeTab === "notifications"
                    Layout.fillWidth: true
                    spacing: ds.spaceSm

                    RowLayout {
                        Layout.fillWidth: true; spacing: 8
                        Rectangle {
                            Layout.fillWidth: true; height: 32; radius: 8; color: ds.bgElevated; border.width: 1; border.color: ds.borderColor
                            TextInput {
                                anchors.fill: parent; anchors.margins: 8
                                color: ds.textPrimary; font.family: ds.fontSans; font.pixelSize: ds.typeSm
                                onTextChanged: root.notifSearch = text.toLowerCase()
                                Text { visible: parent.text.length === 0; text: "Filter notifications..."; color: ds.textMuted; font.family: ds.fontSans; font.pixelSize: ds.typeSm }
                            }
                        }
                        Rectangle {
                            height: 32; width: dndBtn.implicitWidth + 14; radius: 8
                            color: root.snap.notifications.dnd ? ds.warning : ds.bgElevated
                            Text { id: dndBtn; anchors.centerIn: parent; text: root.snap.notifications.dnd ? "DND On" : "DND"; font.family: ds.fontSans; font.pixelSize: ds.typeXs; color: root.snap.notifications.dnd ? ds.onAccent : ds.textPrimary }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.execAction("toggle-dnd", "") }
                        }
                        Rectangle {
                            height: 32; width: clrBtn.implicitWidth + 14; radius: 8; color: ds.bgElevated
                            Text { id: clrBtn; anchors.centerIn: parent; text: "Clear"; font.family: ds.fontSans; font.pixelSize: ds.typeXs; color: ds.danger }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.execAction("clear-notifs", "") }
                        }
                    }

                    ListView {
                        Layout.fillWidth: true; Layout.preferredHeight: 420; clip: true; spacing: 8
                        model: (root.snap.notifications.items || []).filter(n => !root.notifSearch || (n.app + " " + n.summary + " " + n.body).toLowerCase().includes(root.notifSearch))
                        delegate: Rectangle {
                            required property var modelData
                            width: ListView.view.width; implicitHeight: nCol.implicitHeight + 16; radius: ds.radiusSub
                            color: ds.bgElevated; border.width: 1; border.color: modelData.urgency === "critical" ? ds.danger : ds.borderColor
                            ColumnLayout {
                                id: nCol; anchors.fill: parent; anchors.margins: 8; spacing: 4
                                RowLayout {
                                    Layout.fillWidth: true
                                    Text { text: modelData.app + (modelData.time ? " · " + modelData.time : ""); font.family: ds.fontSans; font.pixelSize: ds.typeXs; font.weight: Font.Bold; color: ds.accent; Layout.fillWidth: true }
                                    Text { text: "󰅖"; font.family: ds.fontMono; font.pixelSize: 11; color: ds.textMuted; MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.execAction("dismiss-notif", modelData.id) } }
                                }
                                Text { text: modelData.summary; font.family: ds.fontSans; font.pixelSize: ds.typeSm; font.weight: Font.DemiBold; color: ds.textPrimary; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                                Text { visible: !!modelData.body; text: modelData.body; font.family: ds.fontSans; font.pixelSize: ds.typeXs; color: ds.textSecondary; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                                RowLayout {
                                    visible: !!modelData.otp || !!modelData.url; spacing: 6
                                    Rectangle {
                                        visible: !!modelData.otp; height: 22; width: otpTxt.implicitWidth + 12; radius: 6; color: ds.accentSoft
                                        Text { id: otpTxt; anchors.centerIn: parent; text: "Copy OTP " + modelData.otp; font.family: ds.fontMono; font.pixelSize: 10; color: ds.accent }
                                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.execAction("copy", modelData.otp) }
                                    }
                                    Rectangle {
                                        visible: !!modelData.url; height: 22; width: urlTxt.implicitWidth + 12; radius: 6; color: ds.bgPrimary
                                        Text { id: urlTxt; anchors.centerIn: parent; text: "Open Link"; font.family: ds.fontSans; font.pixelSize: 10; color: ds.textPrimary }
                                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.execAction("open-url", modelData.url) }
                                    }
                                }
                            }
                        }
                    }
                }

                // VIEW 3: Media Pill
                ColumnLayout {
                    visible: root.activeTab === "media"
                    Layout.fillWidth: true
                    spacing: ds.spaceMd

                    Rectangle {
                        Layout.fillWidth: true; implicitHeight: mCol.implicitHeight + 24; radius: ds.radiusSub
                        color: ds.bgElevated; border.width: 1; border.color: ds.borderColor
                        ColumnLayout {
                            id: mCol; anchors.fill: parent; anchors.margins: 12; spacing: 10
                            RowLayout {
                                Layout.fillWidth: true; spacing: 12
                                Rectangle {
                                    width: 64; height: 64; radius: ds.radiusSub; color: ds.bgPrimary; clip: true
                                    Image { anchors.fill: parent; source: root.snap.media.artUrl || ""; fillMode: Image.PreserveAspectCrop; visible: !!root.snap.media.artUrl }
                                    Text { anchors.centerIn: parent; text: "󰎈"; font.family: ds.fontMono; font.pixelSize: 22; color: ds.textMuted; visible: !root.snap.media.artUrl }
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 3
                                    Text { text: root.snap.media.title || "Nothing Playing"; font.family: ds.fontSans; font.pixelSize: ds.typeMd; font.weight: Font.DemiBold; color: ds.textPrimary; elide: Text.ElideRight; Layout.fillWidth: true }
                                    Text { text: root.snap.media.artist || "No active MPRIS player"; font.family: ds.fontSans; font.pixelSize: ds.typeSm; color: ds.textSecondary; elide: Text.ElideRight; Layout.fillWidth: true }
                                }
                            }

                            Rectangle {
                                Layout.fillWidth: true; height: 8; radius: 4; color: ds.bgPrimary
                                Rectangle {
                                    width: Math.max(0, Math.min(parent.width, parent.width * ((root.snap.media.position || 0) / Math.max(1, root.snap.media.duration || 1))))
                                    height: parent.height; radius: 4; color: ds.accent
                                }
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: (m) => {
                                        const target = Math.round((m.x / width) * (root.snap.media.duration || 1));
                                        root.execAction("media-seek", target);
                                    }
                                }
                            }

                            RowLayout {
                                Layout.alignment: Qt.AlignHCenter; spacing: 18
                                Rectangle {
                                    width: 36; height: 36; radius: 18; color: ds.bgPrimary
                                    Text { anchors.centerIn: parent; text: "󰒮"; font.family: ds.fontMono; font.pixelSize: 16; color: ds.textPrimary }
                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.execAction("media-prev", "") }
                                }
                                Rectangle {
                                    width: 44; height: 44; radius: 22; color: ds.accent
                                    Text { anchors.centerIn: parent; text: root.snap.media.playing ? "󰏤" : "󰐊"; font.family: ds.fontMono; font.pixelSize: 20; color: ds.onAccent }
                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.execAction("media-play-pause", "") }
                                }
                                Rectangle {
                                    width: 36; height: 36; radius: 18; color: ds.bgPrimary
                                    Text { anchors.centerIn: parent; text: "󰒭"; font.family: ds.fontMono; font.pixelSize: 16; color: ds.textPrimary }
                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.execAction("media-next", "") }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
