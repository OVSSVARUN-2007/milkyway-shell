// MediaPill.qml — Lockscreen dynamic media pill with blurred cover backdrop, marquee scrolling, scrub tooltip, Cava waveform & expandable lyric/volume/like drawer.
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
    property bool strictPrivacy: false

    property bool active: false
    property bool playing: false
    property string title: ""
    property string artist: ""
    property string artPath: ""
    property string posStr: "0:00"
    property string durStr: "0:00"
    property real progress: 0.0
    property int trackDur: 0
    property bool scrubbing: false
    property bool showRemaining: false
    property bool shuffle: false
    property string loopMode: "None"
    property bool liked: false
    property string lyricCurr: ""
    property int appVolume: 100
    property bool appMuted: false
    property bool drawerOpen: false
    property color accentPrimary: Qt.color("#38bdf8")
    property color accentSecondary: Qt.color("#a855f7")
    property real scrubHoldUntil: 0
    property real volHoldUntil: 0
    property real hoverFrac: 0.0
    property var cavaLevels: [0.22, 0.48, 0.72, 0.42, 0.64, 0.30, 0.55, 0.36]

    Behavior on accentPrimary { ColorAnimation { duration: 350 } }
    Behavior on accentSecondary { ColorAnimation { duration: 350 } }

    function fmtClock(sec) {
        const s = Math.max(0, Math.round(sec));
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

    readonly property bool expanded: root.playing || pillHover.hovered || root.scrubbing || root.drawerOpen
    readonly property string fullLabel: title || "Media"
    readonly property string artistLabel: artist || ""
    readonly property real basePillH: expanded ? Math.max(62, Math.round(root.screenH * 0.068)) : Math.max(46, Math.round(root.screenH * 0.050))
    readonly property real pillH: root.drawerOpen ? Math.max(132, basePillH + 72) : basePillH
    readonly property real artSize: Math.round(basePillH * 0.72)
    readonly property real pillMaxW: Math.round(root.screenW * 0.48)
    readonly property real titleClipW: expanded ? Math.round(pillMaxW * 0.44) : Math.round(pillMaxW * 0.28)
    readonly property real cavaEnergy: {
        let sum = 0;
        for (let i = 0; i < cavaLevels.length; i++) sum += cavaLevels[i];
        return cavaLevels.length ? (sum / cavaLevels.length) : 0.25;
    }

    anchors.bottom: parent.bottom
    anchors.horizontalCenter: parent.horizontalCenter
    anchors.bottomMargin: Math.round(root.screenH * 0.03)

    visible: root.theme.showMedia && root.active
    width: pillBg.width
    height: pillH

    // Live cross-surface sync from /tmp/media-pill-state.json (Shuffle, Loop, Like, Accents, Lyrics, Per-App Volume)
    FileView {
        id: pillStateFile
        path: "/tmp/media-pill-state.json"
        watchChanges: true
        onFileChanged: {
            reload();
            syncFromPillJson();
        }
        function syncFromPillJson() {
            if (root.strictPrivacy || root.theme.strictPrivacy) {
                root.artPath = "";
                root.lyricCurr = "";
                if (root.active) {
                    root.title = "Media Hidden";
                    root.artist = "Strict Privacy Active";
                }
                return;
            }
            const raw = text();
            if (!raw) return;
            try {
                const d = JSON.parse(raw);
                root.shuffle = !!d.shuffle;
                root.loopMode = d.loop || "None";
                root.liked = !!d.liked;
                root.lyricCurr = d.lyric_curr || "";
                if (d.media_accent_primary) root.accentPrimary = Qt.color(d.media_accent_primary);
                if (d.media_accent_secondary) root.accentSecondary = Qt.color(d.media_accent_secondary);
                if (Date.now() > root.volHoldUntil) {
                    if (d.app_volume !== undefined) root.appVolume = Math.max(0, Math.min(120, parseInt(d.app_volume, 10) || 0));
                    if (d.app_muted !== undefined) root.appMuted = !!d.app_muted;
                }
                if (d.art) root.artPath = d.art;
                if (!root.scrubbing && Date.now() > root.scrubHoldUntil && d.progress !== undefined) {
                    const p = Math.min(1.0, Math.max(0.0, (parseFloat(d.progress) || 0.0) / 100.0));
                    if (p > 0 || !d.playing) root.progress = p;
                    if (d.position_str) root.posStr = d.position_str;
                }
            } catch (e) {}
        }
        Component.onCompleted: syncFromPillJson()
    }

    onStrictPrivacyChanged: {
        if (root.strictPrivacy) {
            root.artPath = "";
            root.lyricCurr = "";
            root.drawerOpen = false;
            if (root.active) {
                root.title = "Media Hidden";
                root.artist = "Strict Privacy Active";
            }
        } else {
            pillStateFile.reload();
            pillStateFile.syncFromPillJson();
        }
    }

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
                    if (obj.strict || root.strictPrivacy || root.theme.strictPrivacy) {
                        root.title = obj.active ? "Media Hidden" : "";
                        root.artist = obj.active ? "Strict Privacy Active" : "";
                        root.artPath = "";
                        root.lyricCurr = "";
                    } else {
                        root.title = obj.title || "";
                        root.artist = obj.artist || "";
                        if (!root.artPath && obj.art) root.artPath = obj.art;
                    }
                    root.durStr = obj.durStr || "0:00";
                    root.trackDur = obj.dur || 0;
                    root.shuffle = !!obj.shuffle;
                    root.loopMode = obj.loop || "None";
                    if (!root.scrubbing && Date.now() > root.scrubHoldUntil) {
                        root.posStr = obj.posStr || "0:00";
                        root.progress = Math.min(1.0, Math.max(0.0, obj.progress || 0.0));
                    }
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
                    for (let i = 0; i < 8; i++) {
                        const rawIdx = i < parts.length ? i : (parts.length - 1 - (i % parts.length));
                        const v = Math.min(7, Math.max(0, parseInt(parts[rawIdx], 10) || 0));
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
        visible: root.playing || root.theme.isPurple
        shadowEnabled: true
        shadowColor: root.playing
            ? Qt.rgba(root.accentPrimary.r, root.accentPrimary.g, root.accentPrimary.b, 0.32 + root.cavaEnergy * 0.38)
            : root.theme.glow
        shadowBlur: root.playing ? 0.95 : 0.75
    }

    Rectangle {
        id: pillBg
        width: mainCol.implicitWidth + Math.round(root.basePillH * 0.48)
        height: root.pillH
        radius: root.expanded ? Math.round(Math.min(height, 64) * 0.34) : height / 2
        color: Qt.rgba(0.04, 0.047, 0.078, 0.80)
        border.width: 1
        border.color: root.playing
            ? Qt.rgba(root.accentPrimary.r, root.accentPrimary.g, root.accentPrimary.b, 0.45)
            : Qt.rgba(1.0, 1.0, 1.0, 0.12)
        clip: true
        Behavior on width { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
        Behavior on height { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }
        Behavior on radius { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
        Behavior on border.color { ColorAnimation { duration: 350 } }

        // Blurred cover-art glass backdrop reflecting track colors
        Image {
            id: backdropSource
            anchors.fill: parent
            source: root.artPath ? ("file://" + root.artPath) : ""
            fillMode: Image.PreserveAspectCrop
            visible: false
        }
        MultiEffect {
            anchors.fill: parent
            source: backdropSource
            visible: backdropSource.status === Image.Ready
            blurEnabled: true
            blurMax: 64
            blur: 1.0
            opacity: root.playing ? 0.24 : 0.12
            Behavior on opacity { NumberAnimation { duration: 250 } }
        }

        HoverHandler { id: pillHover }

        WheelHandler {
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: event => {
                const delta = event.angleDelta.y > 0 ? "+5" : "-5";
                root.volHoldUntil = Date.now() + 1200;
                root.appVolume = Math.max(0, Math.min(120, root.appVolume + (delta === "+5" ? 5 : -5)));
                Quickshell.execDetached([root.theme.lockDir + "/scripts/media", "--vol-step", delta]);
            }
        }

        // Drag-down gesture anywhere on the background opens mini-drawer cleanly
        DragHandler {
            target: null
            yAxis.enabled: true
            xAxis.enabled: false
            property real startY: 0
            onActiveChanged: {
                if (active) startY = centroid.position.y;
                else {
                    const dy = centroid.position.y - startY;
                    if (dy > 14) root.drawerOpen = true;
                    else if (dy < -14) root.drawerOpen = false;
                }
            }
        }

        Column {
            id: mainCol
            anchors.centerIn: parent
            spacing: root.drawerOpen ? 8 : 0

            Row {
                id: mainRow
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: root.theme.grid(1.5, root.screenH)

                // Rounded-square Album Art thumbnail with adaptive neon glow ring
                ClippingRectangle {
                    width: root.artSize
                    height: root.artSize
                    radius: Math.max(8, Math.round(width * 0.28))
                    color: root.theme.surfaceLight
                    border.width: root.playing ? 2 : 1
                    border.color: root.playing
                        ? Qt.rgba(root.accentPrimary.r, root.accentPrimary.g, root.accentPrimary.b, 0.55 + root.cavaEnergy * 0.45)
                        : Qt.rgba(1.0, 1.0, 1.0, 0.14)
                    Behavior on border.color { ColorAnimation { duration: 240 } }
                    anchors.verticalCenter: parent.verticalCenter

                    Image {
                        id: coverImg
                        anchors.fill: parent
                        source: root.artPath ? ("file://" + root.artPath) : ""
                        fillMode: Image.PreserveAspectCrop
                        smooth: true
                        visible: status === Image.Ready
                        opacity: root.playing ? 1.0 : 0.72
                        Behavior on opacity { NumberAnimation { duration: 200 } }
                    }

                    Text {
                        anchors.centerIn: parent
                        visible: coverImg.status !== Image.Ready
                        text: "󰎈"
                        color: root.accentPrimary
                        font.family: root.theme.fontMono
                        font.pixelSize: Math.round(root.artSize * 0.5)
                    }
                }

                // Title + Artist marquees + tactile scrub bar
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Math.max(2, root.theme.px(3, root.screenH))
                    width: Math.max(marqueeClip.width, Math.round(root.titleClipW * (root.expanded ? 0.94 : 0.85)))

                    Item {
                        id: marqueeClip
                        width: Math.min(titleMeasure.implicitWidth, root.titleClipW)
                        height: titleMeasure.implicitHeight + 1
                        clip: true

                        readonly property bool overflow: titleMeasure.implicitWidth > root.titleClipW

                        Text {
                            id: titleMeasure
                            visible: false
                            text: root.fullLabel
                            font.family: root.theme.fontSans
                            font.pixelSize: Math.max(12, Math.round(root.screenH * 0.0135))
                            font.weight: Font.DemiBold
                        }

                        Text {
                            id: scrollText
                            text: root.fullLabel
                            color: root.theme.text
                            font.family: root.theme.fontSans
                            font.pixelSize: titleMeasure.font.pixelSize
                            font.weight: Font.DemiBold
                            anchors.verticalCenter: parent.verticalCenter
                            x: 0

                            SequentialAnimation on x {
                                running: marqueeClip.overflow && root.visible && root.playing && !pillHover.hovered
                                loops: Animation.Infinite
                                PauseAnimation { duration: 1200 }
                                NumberAnimation {
                                    to: -(titleMeasure.implicitWidth - marqueeClip.width + 10)
                                    duration: Math.max(1600, (titleMeasure.implicitWidth - marqueeClip.width) * 26)
                                    easing.type: Easing.InOutQuad
                                }
                                PauseAnimation { duration: 1000 }
                                NumberAnimation {
                                    to: 0
                                    duration: Math.max(1100, (titleMeasure.implicitWidth - marqueeClip.width) * 18)
                                    easing.type: Easing.InOutQuad
                                }
                            }
                        }

                        Rectangle {
                            visible: marqueeClip.overflow
                            width: Math.round(marqueeClip.width * 0.14)
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            anchors.right: parent.right
                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop { position: 0.0; color: "transparent" }
                                GradientStop { position: 1.0; color: Qt.rgba(0.04, 0.047, 0.078, 0.85) }
                            }
                        }
                    }

                    Item {
                        id: artistClip
                        visible: root.expanded && root.artistLabel !== ""
                        width: Math.min(artistMeasure.implicitWidth, root.titleClipW)
                        height: artistMeasure.implicitHeight
                        clip: true

                        readonly property bool overflow: artistMeasure.implicitWidth > root.titleClipW

                        Text {
                            id: artistMeasure
                            visible: false
                            text: root.artistLabel
                            font.family: root.theme.fontSans
                            font.pixelSize: Math.max(10, Math.round(root.screenH * 0.011))
                        }

                        Text {
                            text: root.artistLabel
                            color: root.theme.textMuted
                            font.family: root.theme.fontSans
                            font.pixelSize: artistMeasure.font.pixelSize
                            anchors.verticalCenter: parent.verticalCenter
                            x: 0

                            SequentialAnimation on x {
                                running: artistClip.overflow && root.visible && root.expanded && root.playing && !pillHover.hovered
                                loops: Animation.Infinite
                                PauseAnimation { duration: 1600 }
                                NumberAnimation {
                                    to: -(artistMeasure.implicitWidth - artistClip.width + 8)
                                    duration: Math.max(1600, (artistMeasure.implicitWidth - artistClip.width) * 28)
                                    easing.type: Easing.InOutQuad
                                }
                                PauseAnimation { duration: 1000 }
                                NumberAnimation {
                                    to: 0
                                    duration: Math.max(1100, (artistMeasure.implicitWidth - artistClip.width) * 20)
                                    easing.type: Easing.InOutQuad
                                }
                            }
                        }

                        Rectangle {
                            visible: artistClip.overflow
                            width: Math.round(artistClip.width * 0.14)
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            anchors.right: parent.right
                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop { position: 0.0; color: "transparent" }
                                GradientStop { position: 1.0; color: Qt.rgba(0.04, 0.047, 0.078, 0.85) }
                            }
                        }
                    }

                    // Progress bar with hover/drag tooltip
                    Row {
                        width: parent.width
                        spacing: root.theme.grid(0.75, root.screenH)
                        visible: root.expanded && (root.trackDur > 0 || root.posStr !== "0:00")

                        Text {
                            text: root.posStr
                            color: root.theme.textMuted
                            font.family: root.theme.fontMono
                            font.pixelSize: Math.max(9, Math.round(root.screenH * 0.010))
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Item {
                            id: scrubBarItem
                            width: Math.max(54, parent.width - timePosW - timeDurW - root.theme.grid(1.5, root.screenH))
                            height: Math.max(12, Math.round(root.basePillH * 0.24))
                            anchors.verticalCenter: parent.verticalCenter

                            property real timePosW: posMetric.implicitWidth
                            property real timeDurW: durMetric.implicitWidth

                            Text { id: posMetric; visible: false; text: root.posStr; font.family: root.theme.fontMono; font.pixelSize: Math.max(9, Math.round(root.screenH * 0.010)) }
                            Text { id: durMetric; visible: false; text: root.showRemaining ? ("-" + root.durStr) : root.durStr; font.family: root.theme.fontMono; font.pixelSize: Math.max(9, Math.round(root.screenH * 0.010)) }

                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width
                                height: (seekMa.containsMouse || root.scrubbing) ? Math.max(5, root.theme.px(5, root.screenH)) : Math.max(3, root.theme.px(3, root.screenH))
                                radius: height / 2
                                color: Qt.rgba(1.0, 1.0, 1.0, 0.14)
                                Behavior on height { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }

                                Rectangle {
                                    width: Math.round(parent.width * root.progress)
                                    height: parent.height
                                    radius: height / 2
                                    gradient: Gradient {
                                        orientation: Gradient.Horizontal
                                        GradientStop { position: 0.0; color: root.accentPrimary }
                                        GradientStop { position: 1.0; color: root.accentSecondary }
                                    }
                                    Behavior on width { enabled: !root.scrubbing; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                                }
                            }

                            Rectangle {
                                id: seekThumb
                                visible: root.trackDur > 0 && (seekMa.containsMouse || root.scrubbing)
                                width: root.scrubbing ? 12 : 10
                                height: width
                                radius: width / 2
                                color: root.theme.text
                                border.width: 2
                                border.color: root.accentPrimary
                                anchors.verticalCenter: parent.verticalCenter
                                x: Math.max(0, Math.min(parent.width - width, Math.round(parent.width * root.progress - width / 2)))
                            }

                            // Floating scrub preview tooltip
                            Rectangle {
                                visible: root.trackDur > 0 && (seekMa.containsMouse || root.scrubbing)
                                width: tipTxt.implicitWidth + 10
                                height: 18
                                radius: 5
                                color: Qt.rgba(0.05, 0.06, 0.11, 0.94)
                                border.width: 1
                                border.color: root.accentPrimary
                                y: -22
                                x: Math.max(0, Math.min(parent.width - width, Math.round(parent.width * root.hoverFrac - width / 2)))

                                Text {
                                    id: tipTxt
                                    anchors.centerIn: parent
                                    text: root.fmtClock(root.hoverFrac * root.trackDur)
                                    color: root.theme.text
                                    font.family: root.theme.fontMono
                                    font.pixelSize: 9
                                }
                            }

                            MouseArea {
                                id: seekMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                preventStealing: true

                                function applyLocalPct(mx, applyProgress) {
                                    const frac = Math.min(1.0, Math.max(0.0, mx / Math.max(1, width)));
                                    root.hoverFrac = frac;
                                    if (applyProgress) {
                                        root.progress = frac;
                                        if (root.trackDur > 0) root.posStr = root.fmtClock(frac * root.trackDur);
                                    }
                                    return Math.round(frac * 1000) / 10.0;
                                }

                                onPressed: mouse => {
                                    root.scrubbing = true;
                                    applyLocalPct(mouse.x, true);
                                }
                                onPositionChanged: mouse => {
                                    applyLocalPct(mouse.x, root.scrubbing);
                                }
                                onReleased: mouse => {
                                    const pct = applyLocalPct(mouse.x, true);
                                    root.scrubbing = false;
                                    root.scrubHoldUntil = Date.now() + 1800;
                                    Quickshell.execDetached([root.theme.lockDir + "/scripts/media", "--seek", String(pct)]);
                                }
                            }

                            WheelHandler {
                                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                                onWheel: event => {
                                    if (root.trackDur <= 0) return;
                                    event.accepted = true;
                                    const stepSec = event.angleDelta.y > 0 ? 5 : -5;
                                    const newSec = Math.min(root.trackDur, Math.max(0, root.progress * root.trackDur + stepSec));
                                    root.progress = newSec / root.trackDur;
                                    root.posStr = root.fmtClock(newSec);
                                    root.scrubHoldUntil = Date.now() + 1800;
                                    Quickshell.execDetached([root.theme.lockDir + "/scripts/media", "--nudge", String(stepSec)]);
                                }
                            }
                        }

                        Text {
                            text: root.showRemaining && root.trackDur > 0 ? ("-" + root.fmtClock(Math.max(0, root.trackDur * (1.0 - root.progress)))) : root.durStr
                            color: root.theme.textMuted
                            font.family: root.theme.fontMono
                            font.pixelSize: Math.max(9, Math.round(root.screenH * 0.010))
                            anchors.verticalCenter: parent.verticalCenter
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.showRemaining = !root.showRemaining
                            }
                        }
                    }
                }

                // Animated 8-bar adaptive neon waveform while playing
                Row {
                    visible: root.playing
                    spacing: Math.max(2, root.theme.px(3, root.screenH))
                    height: Math.round(root.basePillH * 0.44)
                    anchors.verticalCenter: parent.verticalCenter

                    Repeater {
                        model: 8
                        delegate: Rectangle {
                            required property int index
                            width: Math.max(2, root.theme.px(3, root.screenH))
                            radius: width / 2
                            anchors.bottom: parent.bottom
                            height: Math.max(4, Math.round(parent.height * (root.cavaLevels[index] || 0.25)))
                            gradient: Gradient {
                                GradientStop { position: 0.0; color: root.accentPrimary }
                                GradientStop { position: 1.0; color: root.accentSecondary }
                            }
                            Behavior on height { NumberAnimation { duration: 75; easing.type: Easing.OutQuad } }
                        }
                    }
                }

                // Transport controls + drawer chevron
                Row {
                    spacing: root.theme.grid(0.75, root.screenH)
                    anchors.verticalCenter: parent.verticalCenter

                    // Shuffle (when expanded)
                    Item {
                        visible: root.expanded
                        width: Math.round(root.basePillH * 0.44)
                        height: width
                        anchors.verticalCenter: parent.verticalCenter
                        Text {
                            anchors.centerIn: parent
                            text: "󰒟"
                            color: root.shuffle ? root.accentPrimary : root.theme.textDim
                            font.family: root.theme.fontMono
                            font.pixelSize: Math.max(12, Math.round(root.basePillH * 0.22))
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Quickshell.execDetached([root.theme.lockDir + "/scripts/media", "--shuffle"])
                        }
                    }

                    // Previous (when expanded)
                    Item {
                        visible: root.expanded
                        width: Math.round(root.basePillH * 0.48)
                        height: width
                        anchors.verticalCenter: parent.verticalCenter
                        scale: prevMa.pressed ? 0.96 : (prevMa.containsMouse ? 1.06 : 1.0)
                        Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                        Rectangle {
                            anchors.fill: parent
                            radius: width / 2
                            color: prevMa.containsMouse ? root.theme.surfaceLight : "transparent"
                        }
                        Text {
                            anchors.centerIn: parent
                            text: "󰒮"
                            color: prevMa.containsMouse ? root.theme.text : root.theme.textDim
                            font.family: root.theme.fontMono
                            font.pixelSize: Math.max(14, Math.round(root.basePillH * 0.27))
                        }
                        MouseArea {
                            id: prevMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Quickshell.execDetached([root.theme.lockDir + "/scripts/media", "--prev"])
                        }
                    }

                    // Play/Pause luminous adaptive gradient circle
                    Item {
                        width: Math.round(root.basePillH * (root.expanded ? 0.58 : 0.64))
                        height: width
                        anchors.verticalCenter: parent.verticalCenter
                        scale: playMa.pressed ? 0.95 : (playMa.containsMouse ? 1.08 : 1.0)
                        Behavior on scale { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }

                        Rectangle {
                            anchors.fill: parent
                            radius: width / 2
                            gradient: Gradient {
                                GradientStop { position: 0.0; color: root.accentPrimary }
                                GradientStop { position: 1.0; color: root.accentSecondary }
                            }
                        }
                        Text {
                            anchors.centerIn: parent
                            text: root.playing ? "󰏤" : "󰐊"
                            color: "#0b0e18"
                            font.family: root.theme.fontMono
                            font.pixelSize: Math.max(14, Math.round(root.basePillH * 0.30))
                        }
                        MouseArea {
                            id: playMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Quickshell.execDetached([root.theme.lockDir + "/scripts/media", "--toggle"])
                        }
                    }

                    // Next (when expanded)
                    Item {
                        visible: root.expanded
                        width: Math.round(root.basePillH * 0.48)
                        height: width
                        anchors.verticalCenter: parent.verticalCenter
                        scale: nextMa.pressed ? 0.96 : (nextMa.containsMouse ? 1.06 : 1.0)
                        Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                        Rectangle {
                            anchors.fill: parent
                            radius: width / 2
                            color: nextMa.containsMouse ? root.theme.surfaceLight : "transparent"
                        }
                        Text {
                            anchors.centerIn: parent
                            text: "󰒭"
                            color: nextMa.containsMouse ? root.theme.text : root.theme.textDim
                            font.family: root.theme.fontMono
                            font.pixelSize: Math.max(14, Math.round(root.basePillH * 0.27))
                        }
                        MouseArea {
                            id: nextMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Quickshell.execDetached([root.theme.lockDir + "/scripts/media", "--next"])
                        }
                    }

                    // Repeat (when expanded)
                    Item {
                        visible: root.expanded
                        width: Math.round(root.basePillH * 0.44)
                        height: width
                        anchors.verticalCenter: parent.verticalCenter
                        Text {
                            anchors.centerIn: parent
                            text: root.loopMode === "Track" ? "󰑘" : "󰑖"
                            color: root.loopMode !== "None" ? root.accentSecondary : root.theme.textDim
                            font.family: root.theme.fontMono
                            font.pixelSize: Math.max(12, Math.round(root.basePillH * 0.22))
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Quickshell.execDetached([root.theme.lockDir + "/scripts/media", "--loop"])
                        }
                    }

                    // Mini-Drawer Expand/Collapse Chevron
                    Item {
                        visible: root.expanded
                        width: Math.round(root.basePillH * 0.42)
                        height: width
                        anchors.verticalCenter: parent.verticalCenter
                        Text {
                            anchors.centerIn: parent
                            text: root.drawerOpen ? "󰅃" : "󰅀"
                            color: root.drawerOpen ? root.accentPrimary : root.theme.textDim
                            font.family: root.theme.fontMono
                            font.pixelSize: Math.max(12, Math.round(root.basePillH * 0.22))
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.drawerOpen = !root.drawerOpen
                        }
                    }
                }
            }

            // Expandable Mini-Drawer (Active Synced Lyric + Like Heart + Inline Per-App Volume)
            Column {
                visible: root.drawerOpen
                width: mainRow.implicitWidth
                spacing: 8
                anchors.horizontalCenter: parent.horizontalCenter

                Rectangle {
                    width: parent.width
                    height: 1
                    color: Qt.rgba(1.0, 1.0, 1.0, 0.10)
                }

                Text {
                    visible: root.lyricCurr !== ""
                    width: parent.width
                    text: "♪  " + root.lyricCurr
                    color: Qt.rgba(0.95, 0.96, 1.0, 0.88)
                    font.family: root.theme.fontSans
                    font.pixelSize: Math.max(11, Math.round(root.screenH * 0.012))
                    font.italic: true
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                }

                Row {
                    width: parent.width
                    spacing: 12

                    // Heart Like toggle button
                    Item {
                        width: 24
                        height: 22
                        anchors.verticalCenter: parent.verticalCenter
                        Text {
                            anchors.centerIn: parent
                            text: root.liked ? "󰋑" : "󰋕"
                            color: root.liked ? "#ff657a" : root.theme.textDim
                            font.family: root.theme.fontMono
                            font.pixelSize: 15
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.liked = !root.liked;
                                Quickshell.execDetached([root.theme.lockDir + "/scripts/media", "--like"]);
                            }
                        }
                    }

                    // Speaker Mute button
                    Item {
                        width: 22
                        height: 22
                        anchors.verticalCenter: parent.verticalCenter
                        Text {
                            anchors.centerIn: parent
                            text: root.appMuted ? "󰖁" : "󰕾"
                            color: root.appMuted ? "#ff657a" : root.theme.textDim
                            font.family: root.theme.fontMono
                            font.pixelSize: 14
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.volHoldUntil = Date.now() + 1200;
                                root.appMuted = !root.appMuted;
                                Quickshell.execDetached([root.theme.lockDir + "/scripts/media", "--vol-mute"]);
                            }
                        }
                    }

                    // Sleek 3px inline per-app volume slider
                    Item {
                        width: Math.max(80, parent.width - 102)
                        height: 18
                        anchors.verticalCenter: parent.verticalCenter

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width
                            height: 3
                            radius: 1.5
                            color: Qt.rgba(1.0, 1.0, 1.0, 0.14)

                            Rectangle {
                                width: Math.round(parent.width * Math.min(1.0, Math.max(0.0, root.appVolume / 100.0)))
                                height: parent.height
                                radius: 1.5
                                gradient: Gradient {
                                    orientation: Gradient.Horizontal
                                    GradientStop { position: 0.0; color: root.accentPrimary }
                                    GradientStop { position: 1.0; color: root.accentSecondary }
                                }
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            function setVolFromX(mx) {
                                const pct = Math.round(Math.min(100, Math.max(0, (mx / Math.max(1, width)) * 100)));
                                root.volHoldUntil = Date.now() + 1200;
                                root.appVolume = pct;
                                return pct;
                            }
                            onPressed: m => setVolFromX(m.x)
                            onPositionChanged: m => { if (pressed) setVolFromX(m.x); }
                            onReleased: m => {
                                const v = setVolFromX(m.x);
                                Quickshell.execDetached([root.theme.lockDir + "/scripts/media", "--vol-set", String(v)]);
                            }
                        }
                    }

                    Text {
                        text: root.appVolume + "%"
                        width: 34
                        horizontalAlignment: Text.AlignRight
                        color: root.theme.textMuted
                        font.family: root.theme.fontMono
                        font.pixelSize: 10
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }
            }
        }
    }
}
