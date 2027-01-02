// Milkyway Meridian v8.0.5 — Master-Detail Console Control Center, Inbox & Media Deck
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
    readonly property string mediaStateFile: "/tmp/media-pill-state.json"
    readonly property string barPos: DS.Tokens.tok.bar_position === "bottom" ? "bottom" : "top"

    property bool panelOpen: false
    property string activeTab: "control" // control | notifications | media
    property string notifSearch: ""
    property string notifMode: "grouped" // grouped | all
    property string expandedGroupApp: ""
    property bool connExpanded: false
    property bool mediaDrawerOpen: false
    property bool mediaSinksExpanded: false
    property bool paletteExpanded: false
    property bool showRemainingTime: false
    property real liveMediaPos: 0
    property int vizPhase: 0
    property bool loadingSnap: false

    property var snap: ({
        connectivity: { wifiEnabled: false, ssid: "", vpnActive: false, vpnName: "", wifiNetworks: [], btEnabled: false, btScanning: false, btDiscoverable: false, btConnectedCount: 0, btStatusMsg: "", btErrorMsg: "", btBusyMac: "", btBusyAction: "", btFailedMac: "", btErrKind: "", btDevice: "", btDevices: [] },
        audio: { volume: 50, muted: false, micMuted: false, sinkDesc: "Default Output", codec: "", sinks: [], sources: [], apps: [] },
        display: { brightness: 70, monitorLabel: "Display", nightLight: false, monitors: [] },
        performance: { cpu_pct: 0, ram_pct: 0, ram_used_mb: 0, ram_total_mb: 0, temp_c: null, gpu_pct: null },
        power: { present: false, capacity_pct: 100, status: "AC", profile: "balanced", power_watts: null, health_pct: null },
        focus: { dnd: false, dndSnooze: "", caffeine: false, recording: false, privacy: false, cameraActive: false },
        notifications: { count: 0, dnd: false, dndSnooze: "", shielded: false, mutedApps: [], groups: [], items: [] },
        media: { active: false, title: "Nothing Playing", artist: "", album: "", playerName: "Media", playerInstance: "", players: [], status: "Stopped", playing: false, canSeek: false, position: 0, duration: 1, positionStr: "0:00", durationStr: "0:00", remainingStr: "-0:00", artUrl: "", shuffle: false, loop: "None", liked: false, lyricsMode: "none", lyricPrev1: "", lyricsLine: "", lyricNext1: "", accentColor: "", appVolume: 100, appMuted: false, appStreamMatched: false },
        appearance: { palette: "minimal-dark", paletteLabel: "Carbon", colorScheme: "dark", wallpaperMode: false, palettes: [] }
    })

    function fmtMediaTime(sec) {
        const s = Math.max(0, Math.round(sec || 0));
        if (s >= 3600) {
            const h = Math.floor(s / 3600);
            const m = Math.floor((s % 3600) / 60);
            const r = s % 60;
            return h + ":" + (m < 10 ? "0" : "") + m + ":" + (r < 10 ? "0" : "") + r;
        }
        const m = Math.floor(s / 60);
        const r = s % 60;
        return m + ":" + (r < 10 ? "0" : "") + r;
    }

    function readMediaLive() {
        try {
            const raw = mediaStateView.text();
            if (!raw) return;
            const st = JSON.parse(raw);
            if (!st || typeof st !== "object") return;
            const pos = Math.max(0, Number(st.position || 0));
            const dur = Math.max(1, Number(st.duration || 1));
            const title = String(st.title || "Nothing Playing");
            const status = String(st.status || "Stopped");
            const playing = status === "Playing";
            const active = st.active !== undefined ? !!st.active : ((status === "Playing" || status === "Paused") && title !== "Nothing Playing");
            root.liveMediaPos = Math.min(dur, pos);
            const copy = Object.assign({}, root.snap);
            copy.media = {
                active: active,
                title: title,
                artist: String(st.artist || ""),
                album: String(st.album || ""),
                playerName: String(st.player_name || st.player || "Media"),
                playerInstance: String(st.player_instance || st.player || ""),
                players: Array.isArray(st.players) ? st.players : [],
                status: status,
                playing: playing,
                canSeek: st.can_seek !== undefined ? !!st.can_seek : (dur > 1),
                position: Math.round(pos),
                duration: Math.round(dur),
                positionStr: String(st.position_str || root.fmtMediaTime(pos)),
                durationStr: String(st.duration_str || root.fmtMediaTime(dur)),
                remainingStr: String(st.remaining_str || ("-" + root.fmtMediaTime(Math.max(0, dur - pos)))),
                artUrl: (st.art && !String(st.art).endsWith("placeholder.png")) ? ("file://" + st.art) : String(st.artUrl || st.art_url || ""),
                shuffle: !!st.shuffle,
                loop: String(st.loop || "None"),
                liked: !!st.liked,
                lyricsMode: String(st.lyrics_mode || "none"),
                lyricPrev1: String(st.lyric_prev1 || ""),
                lyricsLine: String(st.lyric_curr || st.lyric_line || st.lyrics_current || ""),
                lyricNext1: String(st.lyric_next1 || ""),
                accentColor: String(st.media_accent_primary || ""),
                appVolume: st.app_volume !== undefined ? Number(st.app_volume) : (copy.media ? copy.media.appVolume : 100),
                appMuted: st.app_muted !== undefined ? !!st.app_muted : (copy.media ? copy.media.appMuted : false),
                appStreamMatched: copy.media ? !!copy.media.appStreamMatched : false
            };
            root.snap = copy;
        } catch (e) {}
    }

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

    FileView {
        id: mediaStateView
        path: root.mediaStateFile
        blockLoading: true
        watchChanges: true
        onFileChanged: {
            reload();
            root.readMediaLive();
        }
    }

    Component.onCompleted: {
        readPopoverControl();
        readMediaLive();
        refreshSnapshot();
    }

    Timer {
        id: refreshTimer
        interval: 220
        repeat: false
        onTriggered: root.refreshSnapshot()
    }

    Timer {
        interval: 1000
        running: root.panelOpen && root.activeTab === "media" && !!(root.snap.media && root.snap.media.playing)
        repeat: true
        onTriggered: {
            const d = Math.max(1, Number((root.snap.media && root.snap.media.duration) || 1));
            root.liveMediaPos = Math.min(d, root.liveMediaPos + 1);
        }
    }

    Timer {
        interval: 180
        running: root.panelOpen && root.activeTab === "media" && !!(root.snap.media && root.snap.media.playing) && !DS.Tokens.reducedMotion
        repeat: true
        onTriggered: root.vizPhase = (root.vizPhase + 1) % 60
    }

    Timer {
        interval: 2200
        running: root.panelOpen && root.activeTab !== "media"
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
                    if (obj && typeof obj === "object") {
                        root.snap = obj;
                        if (obj.media && obj.media.position !== undefined) {
                            root.liveMediaPos = Number(obj.media.position || 0);
                        }
                    }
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
            Keys.onSpacePressed: event => {
                if (root.activeTab === "media" && root.snap.media.active) {
                    event.accepted = true;
                    root.execAction("media-play-pause", "");
                }
            }
            Keys.onLeftPressed: event => {
                if (root.activeTab === "media" && root.snap.media.active) {
                    event.accepted = true;
                    root.liveMediaPos = Math.max(0, root.liveMediaPos - 5);
                    root.execAction("media-nudge", -5);
                }
            }
            Keys.onRightPressed: event => {
                if (root.activeTab === "media" && root.snap.media.active) {
                    event.accepted = true;
                    const dur = Math.max(1, Number(root.snap.media.duration || 1));
                    root.liveMediaPos = Math.min(dur, root.liveMediaPos + 5);
                    root.execAction("media-nudge", 5);
                }
            }
            Keys.onPressed: event => {
                if (root.activeTab !== "media") return;
                if (event.key === Qt.Key_M) {
                    event.accepted = true;
                    root.execAction("media-toggle-app-mute", "");
                } else if (event.key === Qt.Key_L) {
                    event.accepted = true;
                    root.mediaDrawerOpen = !root.mediaDrawerOpen;
                }
            }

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
                                        text: root.snap.connectivity.btDevice || (!root.snap.connectivity.btEnabled ? "Off" : (root.snap.connectivity.btScanning ? "Scanning…" : (root.snap.connectivity.btDiscoverable ? "Discoverable" : "Ready")))
                                        font.family: DS.Tokens.fontMono; font.pixelSize: 10; color: root.snap.connectivity.btScanning ? DS.Tokens.warning : DS.Tokens.textSecondary; elide: Text.ElideRight; Layout.fillWidth: true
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
                                RowLayout {
                                    Layout.fillWidth: true; spacing: 6
                                    visible: true
                                    Text {
                                        text: "BLUETOOTH DEVICES"
                                        font.family: DS.Tokens.fontMono; font.pixelSize: 10; font.weight: Font.Bold; color: DS.Tokens.accent
                                        Layout.fillWidth: true
                                    }
                                    MW.MWButton {
                                        visible: !!root.snap.connectivity.btEnabled
                                        text: root.snap.connectivity.btScanning ? "Stop" : "Scan"
                                        iconGlyph: root.snap.connectivity.btScanning ? "󰓛" : "󰑐"
                                        selected: !!root.snap.connectivity.btScanning
                                        heightPx: 22; horizontalPad: 8
                                        onClicked: root.execAction("scan-bt", "")
                                    }
                                    MW.MWButton {
                                        text: "Manager"
                                        iconGlyph: "󰂯"
                                        heightPx: 22; horizontalPad: 8
                                        onClicked: root.execAction("open-bt-manager", "")
                                    }
                                }
                                RowLayout {
                                    Layout.fillWidth: true; spacing: 6
                                    visible: String(root.snap.connectivity.btErrorMsg || "") !== "" || String(root.snap.connectivity.btStatusMsg || "") !== ""
                                    Text {
                                        Layout.fillWidth: true
                                        text: String(root.snap.connectivity.btErrorMsg || root.snap.connectivity.btStatusMsg || "")
                                        font.family: DS.Tokens.fontSans; font.pixelSize: 11
                                        color: String(root.snap.connectivity.btErrorMsg || "") !== "" ? DS.Tokens.danger : DS.Tokens.accent
                                        wrapMode: Text.Wrap
                                    }
                                    MW.MWButton {
                                        visible: String(root.snap.connectivity.btErrorMsg || "") !== "" && String(root.snap.connectivity.btFailedMac || "") !== "" && String(root.snap.connectivity.btErrKind || "") === "auth_key"
                                        text: "Re-pair"
                                        variant: "primary"
                                        heightPx: 22; horizontalPad: 8
                                        onClicked: root.execAction("re-pair-bt-device", String(root.snap.connectivity.btFailedMac || ""))
                                    }
                                }
                                Repeater {
                                    model: root.snap.connectivity.btDevices || []
                                    delegate: RowLayout {
                                        required property var modelData
                                        readonly property bool isBtBusy: String(root.snap.connectivity.btBusyMac || "").toUpperCase() === String(modelData.mac || "").toUpperCase() && String(root.snap.connectivity.btBusyMac || "") !== ""
                                        Layout.fillWidth: true; spacing: 4
                                        MW.MWButton {
                                            Layout.fillWidth: true; heightPx: 26
                                            iconGlyph: String(modelData.icon || (modelData.connected ? "󰂱" : "󰂯"))
                                            text: {
                                                let lbl = String(modelData.name || "");
                                                if (isBtBusy) return lbl + " · " + String(root.snap.connectivity.btBusyAction || "Working") + "…";
                                                if (modelData.battery) lbl += " · " + modelData.battery;
                                                if (modelData.codec) lbl += " [" + modelData.codec + "]";
                                                else if (!modelData.connected && !modelData.paired) lbl += " · Pair";
                                                return lbl;
                                            }
                                            selected: !!modelData.connected; variant: "ghost"
                                            disabled: isBtBusy
                                            onClicked: root.execAction("toggle-bt-device", modelData.mac)
                                        }
                                        MW.MWButton {
                                            visible: !!modelData.connected && !!modelData.canSwitch
                                            text: String(modelData.mode || "HiFi")
                                            heightPx: 24; horizontalPad: 7
                                            onClicked: root.execAction("toggle-bt-profile", modelData.mac)
                                        }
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

                        // Row 4: Palette & Scheme Quick Switcher Card
                        MW.MWCard {
                            Layout.fillWidth: true
                            implicitHeight: palQuickCol.implicitHeight + 18
                            ColumnLayout {
                                id: palQuickCol
                                anchors.fill: parent; anchors.margins: 9; spacing: 8

                                RowLayout {
                                    Layout.fillWidth: true; spacing: 8
                                    Row {
                                        spacing: 3
                                        Rectangle { width: 8; height: 14; radius: 2; color: DS.Tokens.bgCanvas; border.width: 1; border.color: DS.Tokens.borderHairline }
                                        Rectangle { width: 8; height: 14; radius: 2; color: DS.Tokens.accent }
                                        Rectangle { width: 8; height: 14; radius: 2; color: DS.Tokens.accentAlt }
                                    }
                                    ColumnLayout {
                                        Layout.fillWidth: true; spacing: 0
                                        Text { text: "PALETTE"; font.family: DS.Tokens.fontMono; font.pixelSize: 10; font.weight: Font.Bold; color: DS.Tokens.textMuted }
                                        Text {
                                            text: (root.snap.appearance && root.snap.appearance.wallpaperMode) ? "Wallpaper Auto" : ((root.snap.appearance && root.snap.appearance.paletteLabel) || "Carbon")
                                            font.family: DS.Tokens.fontSans; font.pixelSize: 12; font.weight: Font.DemiBold; color: DS.Tokens.textPrimary; elide: Text.ElideRight; Layout.fillWidth: true
                                        }
                                    }
                                    MW.MWSegmentedControl {
                                        implicitWidth: 152; implicitHeight: 26
                                        currentId: (root.snap.appearance && root.snap.appearance.colorScheme) || DS.Tokens.colorScheme
                                        items: [
                                            { id: "auto", label: "Auto" },
                                            { id: "light", label: "Light" },
                                            { id: "dark", label: "Dark" }
                                        ]
                                        onSelected: id => root.execAction("set-color-scheme", id)
                                    }
                                    MW.MWButton {
                                        iconGlyph: root.paletteExpanded ? "󰅃" : "󰅀"
                                        text: "Palettes"
                                        heightPx: 26; horizontalPad: 8
                                        selected: root.paletteExpanded
                                        onClicked: root.paletteExpanded = !root.paletteExpanded
                                    }
                                }

                                Flow {
                                    visible: root.paletteExpanded
                                    Layout.fillWidth: true
                                    spacing: 6
                                    readonly property int pCols: 3
                                    readonly property int pCardW: Math.floor((palQuickCol.width - (pCols - 1) * 6) / pCols)

                                    Repeater {
                                        model: (root.snap.appearance && root.snap.appearance.palettes) || []
                                        delegate: Rectangle {
                                            id: ccPalTile; required property var modelData
                                            readonly property bool isSel: root.snap.appearance && root.snap.appearance.palette === ccPalTile.modelData.id && !root.snap.appearance.wallpaperMode
                                            width: parent.pCardW; height: 34; radius: DS.Tokens.radiusSub
                                            color: isSel ? DS.Tokens.bgSelected : (ccPalMa.containsMouse ? DS.Tokens.bgHover : DS.Tokens.bgSunken)
                                            border.width: isSel ? 2 : 1
                                            border.color: isSel ? DS.Tokens.accent : DS.Tokens.borderHairline

                                            RowLayout {
                                                anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8; spacing: 6
                                                Row {
                                                    spacing: 2
                                                    Rectangle { width: 8; height: 14; radius: 2; color: Qt.color(ccPalTile.modelData.bg) }
                                                    Rectangle { width: 8; height: 14; radius: 2; color: Qt.color(ccPalTile.modelData.accent) }
                                                    Rectangle { width: 5; height: 14; radius: 2; color: Qt.color(ccPalTile.modelData.accent2) }
                                                }
                                                Text {
                                                    text: ccPalTile.modelData.label
                                                    font.family: DS.Tokens.fontSans; font.pixelSize: 11; font.weight: ccPalTile.isSel ? Font.DemiBold : Font.Medium
                                                    color: ccPalTile.isSel ? DS.Tokens.accent : DS.Tokens.textPrimary
                                                    elide: Text.ElideRight; Layout.fillWidth: true
                                                }
                                            }
                                            MouseArea {
                                                id: ccPalMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                onClicked: root.execAction("set-palette", ccPalTile.modelData.id)
                                            }
                                        }
                                    }
                                }

                                RowLayout {
                                    visible: root.paletteExpanded
                                    Layout.fillWidth: true; spacing: 6
                                    MW.MWButton {
                                        Layout.fillWidth: true; heightPx: 26; iconGlyph: "󰸉"
                                        text: (root.snap.appearance && root.snap.appearance.wallpaperMode) ? "Wallpaper Accents: On" : "Sync Accents from Wallpaper"
                                        selected: !!(root.snap.appearance && root.snap.appearance.wallpaperMode)
                                        onClicked: root.execAction("toggle-wallpaper-mode", "")
                                    }
                                    MW.MWButton {
                                        heightPx: 26; horizontalPad: 10; iconGlyph: "󰒓"; text: "Studio"
                                        onClicked: { root.execAction("open-settings", "appearance"); root.hidePopover(); }
                                    }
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
                    id: audioDeckCol
                    visible: root.activeTab === "media"
                    Layout.fillWidth: true
                    spacing: 10
                    readonly property color trackAccent: DS.Tokens.parseCol(root.snap.media.accentColor, DS.Tokens.accent)

                    // Multi-Player Switcher Strip (shown whenever 1+ MPRIS players exist)
                    RowLayout {
                        visible: (root.snap.media.players || []).length > 0
                        Layout.fillWidth: true
                        spacing: 6
                        Text { text: "PLAYER"; font.family: DS.Tokens.fontMono; font.pixelSize: 10; font.weight: Font.Bold; color: DS.Tokens.textMuted }
                        Flow {
                            Layout.fillWidth: true
                            spacing: 6
                            Repeater {
                                model: (root.snap.media.players || []).slice(0, 4)
                                delegate: MW.MWButton {
                                    required property var modelData
                                    text: String(modelData.name || "").split(".")[0]
                                    iconGlyph: modelData.icon || "󰎈"
                                    heightPx: 24
                                    horizontalPad: 8
                                    selected: !!modelData.active
                                    onClicked: if (!modelData.active) root.execAction("media-follow", modelData.name)
                                }
                            }
                        }
                    }

                    // Active Media Card
                    MW.MWCard {
                        visible: !!root.snap.media.active
                        Layout.fillWidth: true
                        implicitHeight: mCol.implicitHeight + 24

                        ColumnLayout {
                            id: mCol; anchors.fill: parent; anchors.margins: 12; spacing: 11

                            RowLayout {
                                Layout.fillWidth: true; spacing: 14
                                Rectangle {
                                    width: 88; height: 88; radius: 6; color: DS.Tokens.bgSunken; clip: true
                                    border.width: root.snap.media.playing ? 2 : 1
                                    border.color: root.snap.media.playing ? audioDeckCol.trackAccent : DS.Tokens.borderHairline
                                    Image { id: artImg; anchors.fill: parent; source: root.snap.media.artUrl || ""; fillMode: Image.PreserveAspectCrop; visible: status === Image.Ready }
                                    Text { anchors.centerIn: parent; text: "󰎈"; font.family: DS.Tokens.fontMono; font.pixelSize: 28; color: root.snap.media.playing ? audioDeckCol.trackAccent : DS.Tokens.textMuted; visible: artImg.status !== Image.Ready }
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 5
                                    RowLayout {
                                        Layout.fillWidth: true; spacing: 6
                                        MW.MWBadge { text: String(root.snap.media.playerName || "MPRIS").toUpperCase(); monospace: true; tone: root.snap.media.playing ? "accent" : "neutral" }
                                        MW.MWBadge { visible: root.snap.media.loop && root.snap.media.loop !== "None"; text: "LOOP " + String(root.snap.media.loop).toUpperCase(); monospace: true; tone: "neutral" }

                                        // Slim live equalizer indicator while Playing
                                        RowLayout {
                                            spacing: 2
                                            Layout.leftMargin: 2
                                            Layout.preferredHeight: 14
                                            Repeater {
                                                model: 5
                                                delegate: Rectangle {
                                                    required property int index
                                                    Layout.alignment: Qt.AlignBottom
                                                    width: 3
                                                    radius: 1
                                                    height: root.snap.media.playing
                                                        ? (4 + Math.round(8 * (0.5 + 0.5 * Math.sin(root.vizPhase * 0.45 + index * 1.35))))
                                                        : 3
                                                    color: root.snap.media.playing ? audioDeckCol.trackAccent : DS.Tokens.textMuted
                                                    opacity: root.snap.media.playing ? 0.92 : 0.35
                                                }
                                            }
                                        }

                                        Item { Layout.fillWidth: true }
                                        MW.MWButton {
                                            iconGlyph: "󰆏"; variant: "ghost"; heightPx: 24; horizontalPad: 6
                                            onClicked: root.execAction("copy", root.snap.media.artist ? (root.snap.media.title + " - " + root.snap.media.artist) : root.snap.media.title)
                                        }
                                        MW.MWButton {
                                            iconGlyph: root.snap.media.liked ? "󰋑" : "󰋕"; variant: "ghost"; heightPx: 24; horizontalPad: 6
                                            selected: !!root.snap.media.liked
                                            onClicked: root.execAction("media-like", "")
                                        }
                                    }
                                    Text { text: root.snap.media.title || "No Active Track"; font.family: DS.Tokens.fontSans; font.pixelSize: 15; font.weight: Font.Bold; color: DS.Tokens.textPrimary; elide: Text.ElideRight; Layout.fillWidth: true }
                                    Text {
                                        text: root.snap.media.artist
                                            ? (root.snap.media.album ? (root.snap.media.artist + " · " + root.snap.media.album) : root.snap.media.artist)
                                            : (root.snap.media.album || "MPRIS Stream")
                                        font.family: DS.Tokens.fontSans; font.pixelSize: 12; color: DS.Tokens.textSecondary; elide: Text.ElideRight; Layout.fillWidth: true
                                    }
                                }
                            }

                            // Scrub Timeline + Clickable Remaining Toggle
                            ColumnLayout {
                                Layout.fillWidth: true; spacing: 4
                                MW.MWSlider {
                                    Layout.fillWidth: true
                                    value: root.liveMediaPos
                                    minimumValue: 0
                                    maximumValue: Math.max(1, root.snap.media.duration || 1)
                                    stepSize: 5
                                    disabled: root.snap.media.canSeek === false
                                    fillColor: audioDeckCol.trackAccent
                                    onCommitted: v => {
                                        root.liveMediaPos = v;
                                        root.execAction("media-seek", v);
                                    }
                                }
                                RowLayout {
                                    Layout.fillWidth: true
                                    Text { text: root.fmtMediaTime(root.liveMediaPos); font.family: DS.Tokens.fontMono; font.pixelSize: 10; color: DS.Tokens.textSecondary }
                                    Item { Layout.fillWidth: true }
                                    Text {
                                        text: root.showRemainingTime
                                            ? ("-" + root.fmtMediaTime(Math.max(0, (root.snap.media.duration || 1) - root.liveMediaPos)))
                                            : (root.snap.media.durationStr || "0:00")
                                        font.family: DS.Tokens.fontMono; font.pixelSize: 10; color: DS.Tokens.textMuted
                                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.showRemainingTime = !root.showRemainingTime }
                                    }
                                }
                            }

                            // Transport Controls (-10s / Shuffle / Prev / Play / Next / Loop / +10s)
                            RowLayout {
                                Layout.fillWidth: true; spacing: 6
                                MW.MWButton { iconGlyph: "󰒟"; variant: "ghost"; heightPx: 30; horizontalPad: 7; selected: !!root.snap.media.shuffle; onClicked: root.execAction("media-shuffle", "") }
                                MW.MWButton {
                                    text: "-10s"; heightPx: 28; horizontalPad: 7
                                    disabled: root.snap.media.canSeek === false
                                    onClicked: {
                                        root.liveMediaPos = Math.max(0, root.liveMediaPos - 10);
                                        root.execAction("media-nudge", -10);
                                    }
                                }
                                Item { Layout.fillWidth: true }
                                MW.MWButton { iconGlyph: "󰒮"; heightPx: 34; horizontalPad: 11; onClicked: root.execAction("media-prev", "") }
                                MW.MWButton { iconGlyph: root.snap.media.playing ? "󰏤" : "󰐊"; variant: "primary"; heightPx: 38; horizontalPad: 18; onClicked: root.execAction("media-play-pause", "") }
                                MW.MWButton { iconGlyph: "󰒭"; heightPx: 34; horizontalPad: 11; onClicked: root.execAction("media-next", "") }
                                Item { Layout.fillWidth: true }
                                MW.MWButton {
                                    text: "+10s"; heightPx: 28; horizontalPad: 7
                                    disabled: root.snap.media.canSeek === false
                                    onClicked: {
                                        const dur = Math.max(1, Number(root.snap.media.duration || 1));
                                        root.liveMediaPos = Math.min(dur, root.liveMediaPos + 10);
                                        root.execAction("media-nudge", 10);
                                    }
                                }
                                MW.MWButton {
                                    iconGlyph: root.snap.media.loop === "Track" ? "󰑘" : "󰑖"
                                    variant: "ghost"; heightPx: 30; horizontalPad: 7
                                    selected: !!(root.snap.media.loop && root.snap.media.loop !== "None")
                                    onClicked: root.execAction("media-loop", "")
                                }
                            }

                            // Per-App Stream Volume + Mute + Output Routing Bar
                            RowLayout {
                                Layout.fillWidth: true; spacing: 8
                                MW.MWButton {
                                    iconGlyph: (root.snap.media.appMuted || (root.snap.media.appStreamMatched === false && root.snap.audio.muted)) ? "󰝟" : "󰕾"
                                    variant: "ghost"; heightPx: 26; horizontalPad: 6
                                    selected: !!(root.snap.media.appMuted)
                                    onClicked: root.execAction("media-toggle-app-mute", "")
                                }
                                MW.MWSlider {
                                    Layout.fillWidth: true
                                    value: root.snap.media.appStreamMatched ? (root.snap.media.appVolume || 100) : (root.snap.audio.volume || 50)
                                    maximumValue: 120
                                    fillColor: (root.snap.media.appMuted) ? DS.Tokens.textMuted : audioDeckCol.trackAccent
                                    onCommitted: v => root.execAction("media-set-app-volume", v)
                                }
                                MW.MWBadge {
                                    text: Math.round(root.snap.media.appStreamMatched ? (root.snap.media.appVolume || 100) : (root.snap.audio.volume || 50)) + "%"
                                    monospace: true
                                    tone: root.snap.media.appStreamMatched ? "accent" : "neutral"
                                }
                                MW.MWButton {
                                    iconGlyph: "󰓃"
                                    text: root.snap.audio.codec || "Out"
                                    heightPx: 24; horizontalPad: 7
                                    selected: root.mediaSinksExpanded
                                    onClicked: root.mediaSinksExpanded = !root.mediaSinksExpanded
                                }
                            }

                            // Expandable Quick Output Device Switcher
                            MW.MWCard {
                                visible: root.mediaSinksExpanded && (root.snap.audio.sinks || []).length > 0
                                Layout.fillWidth: true; implicitHeight: sinkQuickCol.implicitHeight + 14; level: 0
                                ColumnLayout {
                                    id: sinkQuickCol; anchors.fill: parent; anchors.margins: 7; spacing: 4
                                    Text { text: "AUDIO OUTPUT"; font.family: DS.Tokens.fontMono; font.pixelSize: 10; font.weight: Font.Bold; color: DS.Tokens.accent }
                                    Repeater {
                                        model: (root.snap.audio.sinks || []).slice(0, 4)
                                        delegate: MW.MWButton {
                                            required property var modelData
                                            Layout.fillWidth: true; heightPx: 26
                                            text: modelData.desc; iconGlyph: modelData.active ? "󰄬" : "󰓃"
                                            selected: !!modelData.active
                                            onClicked: root.execAction("set-sink", modelData.name)
                                        }
                                    }
                                }
                            }

                            MW.MWButton {
                                Layout.fillWidth: true; heightPx: 26; variant: "ghost"
                                text: root.mediaDrawerOpen ? "Hide Lyrics & Track Info" : "Synced Lyrics & Details"
                                iconGlyph: root.mediaDrawerOpen ? "󰅃" : "󰅀"
                                onClicked: root.mediaDrawerOpen = !root.mediaDrawerOpen
                            }

                            MW.MWCard {
                                visible: root.mediaDrawerOpen
                                Layout.fillWidth: true; implicitHeight: drawerCol.implicitHeight + 18; level: 0
                                ColumnLayout {
                                    id: drawerCol
                                    anchors.fill: parent; anchors.margins: 9; spacing: 5
                                    Text {
                                        visible: !!(root.snap.media.lyricPrev1 && root.snap.media.lyricsMode === "synced")
                                        text: root.snap.media.lyricPrev1
                                        font.family: DS.Tokens.fontSans; font.pixelSize: 11; color: DS.Tokens.textMuted; wrapMode: Text.WordWrap; Layout.fillWidth: true; opacity: 0.72
                                    }
                                    Text {
                                        visible: !!(root.snap.media.lyricsLine && root.snap.media.lyricsLine !== "")
                                        text: root.snap.media.lyricsLine
                                        font.family: DS.Tokens.fontSans; font.pixelSize: 13; font.weight: Font.DemiBold; color: DS.Tokens.textPrimary; wrapMode: Text.WordWrap; Layout.fillWidth: true
                                    }
                                    Text {
                                        visible: !!(root.snap.media.lyricNext1 && root.snap.media.lyricsMode === "synced")
                                        text: root.snap.media.lyricNext1
                                        font.family: DS.Tokens.fontSans; font.pixelSize: 11; color: DS.Tokens.textMuted; wrapMode: Text.WordWrap; Layout.fillWidth: true; opacity: 0.72
                                    }
                                    Text {
                                        visible: !(root.snap.media.lyricsLine && root.snap.media.lyricsLine !== "")
                                        text: "No synced lyrics for this track"
                                        font.family: DS.Tokens.fontSans; font.pixelSize: 11; color: DS.Tokens.textMuted; Layout.fillWidth: true
                                    }
                                    Rectangle { Layout.fillWidth: true; height: 1; color: DS.Tokens.borderHairline }
                                    Text {
                                        text: "Out: " + (root.snap.audio.sinkDesc || "Default") + (root.snap.media.album ? (" · Album: " + root.snap.media.album) : "")
                                        font.family: DS.Tokens.fontMono; font.pixelSize: 10; color: DS.Tokens.textMuted; elide: Text.ElideRight; Layout.fillWidth: true
                                    }
                                }
                            }
                        }
                    }

                    // Idle Console State (when no MPRIS playback is active)
                    MW.MWCard {
                        visible: !root.snap.media.active
                        Layout.fillWidth: true; implicitHeight: idleDeckCol.implicitHeight + 24
                        ColumnLayout {
                            id: idleDeckCol; anchors.fill: parent; anchors.margins: 12; spacing: 10
                            RowLayout {
                                Layout.fillWidth: true; spacing: 12
                                Rectangle {
                                    width: 52; height: 52; radius: 6; color: DS.Tokens.bgSunken; border.width: 1; border.color: DS.Tokens.borderHairline
                                    Text { anchors.centerIn: parent; text: "󰎈"; font.family: DS.Tokens.fontMono; font.pixelSize: 22; color: DS.Tokens.accent }
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 2
                                    Text { text: "Audio Console Idle"; font.family: DS.Tokens.fontSans; font.pixelSize: 14; font.weight: Font.Bold; color: DS.Tokens.textPrimary }
                                    Text { text: "Start any player or adjust your audio output below"; font.family: DS.Tokens.fontSans; font.pixelSize: 12; color: DS.Tokens.textSecondary; elide: Text.ElideRight; Layout.fillWidth: true }
                                }
                            }
                            RowLayout {
                                Layout.fillWidth: true; spacing: 8
                                MW.MWButton { Layout.fillWidth: true; heightPx: 30; iconGlyph: "󰓇"; text: "Spotify"; onClicked: root.execAction("media-launch", "spotify") }
                                MW.MWButton { Layout.fillWidth: true; heightPx: 30; iconGlyph: "󰈹"; text: "YT Music"; onClicked: root.execAction("media-launch", "firefox") }
                                MW.MWButton { Layout.fillWidth: true; heightPx: 30; iconGlyph: "󰕼"; text: "VLC"; onClicked: root.execAction("media-launch", "vlc") }
                            }
                            Rectangle { Layout.fillWidth: true; height: 1; color: DS.Tokens.borderHairline }
                            RowLayout {
                                Layout.fillWidth: true; spacing: 8
                                MW.MWButton { iconGlyph: root.snap.audio.muted ? "󰝟" : "󰕾"; variant: "ghost"; heightPx: 26; horizontalPad: 6; onClicked: root.execAction("toggle-mute", "") }
                                MW.MWSlider { Layout.fillWidth: true; value: root.snap.audio.volume; maximumValue: 120; onCommitted: v => root.execAction("set-volume", v) }
                                MW.MWBadge { text: root.snap.audio.volume + "%"; monospace: true }
                            }
                            Text {
                                text: "Output: " + (root.snap.audio.sinkDesc || "Default") + (root.snap.audio.codec ? (" · " + root.snap.audio.codec) : "")
                                font.family: DS.Tokens.fontMono; font.pixelSize: 10; color: DS.Tokens.textMuted; elide: Text.ElideRight; Layout.fillWidth: true
                            }
                        }
                    }
                }
            }
        }
    }
}
