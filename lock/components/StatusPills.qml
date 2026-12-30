// StatusPills.qml — Top-left Notifications count, Top-right Cached Weather, and Bottom-left Battery + Wi-Fi pills.
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io

Item {
    id: root
    required property var theme
    required property real screenH
    required property real screenW

    anchors.fill: parent

    readonly property real edgeMargin: Math.round(root.screenH * 0.03)
    readonly property real pillH: Math.max(32, Math.round(root.screenH * 0.038))
    readonly property real pillPadX: Math.round(pillH * 0.45)
    readonly property real fontPx: Math.max(12, Math.round(root.screenH * 0.014))
    readonly property real iconPx: Math.max(13, Math.round(root.screenH * 0.016))

    property string notifText: "0 notifications"
    property int notifCount: 0
    property bool notifDnd: false
    property bool nextEventActive: false
    property string nextEventText: ""
    property bool clockBadgeActive: false
    property string clockBadgeIcon: "󰔛"
    property string clockBadgeText: ""
    property int clockTimerRemaining: 0
    property bool clockTimerRunning: false
    property int clockPomoRemaining: 0
    property bool clockPomoRunning: false
    property string clockPomoPhase: "focus"
    property double clockLastSyncMs: 0
    readonly property string clockStatePath: (Quickshell.env("XDG_CACHE_HOME") || (Quickshell.env("HOME") + "/.cache")) + "/waybar-shell/clock-state.json"
    property string weatherIcon: "󰖐"
    property string weatherTemp: "--°C"
    property string weatherCity: ""
    property string weatherFeels: ""
    property string weatherHumidity: ""
    property string weatherWind: ""
    property string weatherDesc: ""
    property string weatherAqi: ""
    property string weatherUv: ""
    property string weatherRain: ""
    property string weatherSun: ""
    property string weatherUpdated: ""
    property var weatherForecast: []
    property bool batPresent: true
    property string batIcon: "󰁹"
    property string batText: "100%"
    property bool batCharging: false
    property bool batLow: false
    property string wifiIcon: "󰤭"
    property string wifiText: "Offline"

    property bool strictPrivacy: false
    property bool wifiOpen: false
    property bool notifOpen: false
    property bool weatherOpen: false
    signal wifiClicked()
    signal notifClicked()
    signal weatherClicked()

    onStrictPrivacyChanged: {
        refreshAll();
    }

    function refreshAll() {
        if (root.theme.showNotifications) notifProc.running = true;
        if (root.theme.showWeather) weatherProc.running = true;
        batProc.running = true;
        wifiProc.running = true;
        nextEventProc.running = true;
    }

    function refreshWifi() {
        wifiProc.running = true;
    }

    function refreshNotifs() {
        if (root.theme.showNotifications) notifProc.running = true;
    }

    Component.onCompleted: {
        refreshAll();
        refreshClockState();
    }

    FileView {
        id: clockStateFile
        path: root.clockStatePath
        blockLoading: true
        watchChanges: true
        onFileChanged: {
            reload();
            root.refreshClockState();
        }
    }

    function fmtMMSS(sec) {
        const s = Math.max(0, Math.round(sec));
        const m = Math.floor(s / 60);
        const r = s % 60;
        return (m < 10 ? "0" : "") + m + ":" + (r < 10 ? "0" : "") + r;
    }

    function refreshClockState() {
        try {
            const raw = clockStateFile.text();
            if (!raw) return;
            const st = JSON.parse(raw);
            const t = st.timer || {};
            const p = st.pomodoro || {};
            root.clockTimerRunning = !!t.running;
            root.clockTimerRemaining = Math.max(0, Math.round(t.remaining || 0));
            root.clockPomoRunning = !!p.running;
            root.clockPomoRemaining = Math.max(0, Math.round(p.remaining || 0));
            root.clockPomoPhase = p.phase || "focus";
            root.clockLastSyncMs = Date.now();
            updateClockBadgeText();
        } catch (e) {}
    }

    function updateClockBadgeText() {
        const elapsed = Math.floor((Date.now() - root.clockLastSyncMs) / 1000);
        if (root.clockTimerRunning && root.clockTimerRemaining > elapsed) {
            root.clockBadgeActive = true;
            root.clockBadgeIcon = "󰔛";
            root.clockBadgeText = "Timer " + fmtMMSS(root.clockTimerRemaining - elapsed);
        } else if (root.clockPomoRunning && root.clockPomoRemaining > elapsed) {
            root.clockBadgeActive = true;
            root.clockBadgeIcon = "󱎫";
            const ph = root.clockPomoPhase === "focus" ? "Focus " : "Break ";
            root.clockBadgeText = ph + fmtMMSS(root.clockPomoRemaining - elapsed);
        } else {
            root.clockBadgeActive = false;
            root.clockBadgeText = "";
        }
    }

    Timer {
        interval: 1000
        running: root.clockTimerRunning || root.clockPomoRunning
        repeat: true
        onTriggered: root.updateClockBadgeText()
    }

    Timer {
        interval: 5000
        running: true
        repeat: true
        onTriggered: {
            if (root.theme.showNotifications) notifProc.running = true;
            batProc.running = true;
            wifiProc.running = true;
            nextEventProc.running = true;
        }
    }

    Timer {
        interval: 30000
        running: root.theme.showWeather
        repeat: true
        onTriggered: weatherProc.running = true
    }

    Process {
        id: notifProc
        command: [root.theme.lockDir + "/scripts/notifs"]
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                try {
                    const obj = JSON.parse(this.text.trim());
                    root.notifCount = obj.count || 0;
                    root.notifDnd = !!obj.dnd;
                    root.notifText = obj.text || "0 notifications";
                } catch (e) {}
            }
        }
    }

    Process {
        id: weatherProc
        command: [root.theme.lockDir + "/scripts/weather"]
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                try {
                    const obj = JSON.parse(this.text.trim());
                    root.weatherIcon = obj.icon || "󰖐";
                    root.weatherTemp = obj.temp || "--°C";
                    root.weatherCity = obj.city || "";
                    root.weatherFeels = obj.feels || "";
                    root.weatherHumidity = obj.humidity || "";
                    root.weatherWind = obj.wind || "";
                    root.weatherDesc = obj.desc || "";
                    root.weatherAqi = obj.aqi || "";
                    root.weatherUv = obj.uv || "";
                    root.weatherRain = obj.rain_prob || "";
                    root.weatherSun = (obj.sunrise && obj.sunset && obj.sunrise !== "--") ? ("󰖜 " + obj.sunrise + " · 󰖛 " + obj.sunset) : "";
                    root.weatherUpdated = obj.updated_str || "";
                    root.weatherForecast = obj.forecast || [];
                } catch (e) {}
            }
        }
    }

    Process {
        id: batProc
        command: [root.theme.lockDir + "/scripts/battery"]
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                try {
                    const obj = JSON.parse(this.text.trim());
                    root.batPresent = !!obj.present;
                    root.batIcon = obj.icon || "󰁹";
                    root.batText = obj.text || "";
                    root.batCharging = !!obj.charging;
                    root.batLow = !!obj.low;
                } catch (e) {}
            }
        }
    }

    Process {
        id: wifiProc
        command: [root.theme.lockDir + "/scripts/wifi"]
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                try {
                    const obj = JSON.parse(this.text.trim());
                    root.wifiIcon = obj.icon || "󰤭";
                    root.wifiText = obj.text || "Offline";
                } catch (e) {}
            }
        }
    }

    Process {
        id: nextEventProc
        command: [root.theme.lockDir + "/scripts/next-event"]
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                try {
                    const obj = JSON.parse(this.text.trim());
                    root.nextEventActive = !!obj.active;
                    root.nextEventText = obj.text || "";
                } catch (e) {}
            }
        }
    }

        // Top-Left: Notification Count Pill + Optional Privacy Next-Event Chip
    Row {
        id: topLeftRow
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.topMargin: root.edgeMargin
        anchors.leftMargin: root.edgeMargin
        spacing: root.theme.grid(1, root.screenH)

        // Subtle Strict Privacy indicator chip
        Item {
            visible: root.strictPrivacy || root.theme.strictPrivacy
            width: privRow.implicitWidth + root.pillPadX * 2
            height: root.pillH

            Rectangle {
                anchors.fill: parent
                radius: Math.max(5, Math.round(root.theme.px(6, root.screenH)))
                color: root.theme.surface
                border.width: 1
                border.color: root.theme.warning
            }

            Row {
                id: privRow
                anchors.centerIn: parent
                spacing: root.theme.grid(0.7, root.screenH)
                Text {
                    text: "󰒃"
                    color: root.theme.warning
                    font.family: root.theme.fontMono
                    font.pixelSize: root.iconPx
                    anchors.verticalCenter: parent.verticalCenter
                }
                Text {
                    text: "Privacy"
                    color: root.theme.text
                    font.family: root.theme.fontSans
                    font.pixelSize: root.fontPx
                    font.weight: Font.Medium
                    anchors.verticalCenter: parent.verticalCenter
                }
            }
        }

        Item {
            visible: root.theme.showNotifications
            width: notifRow.implicitWidth + root.pillPadX * 2
            height: root.pillH
            scale: notifMa.pressed ? 0.96 : (notifMa.containsMouse ? 1.03 : 1.0)
            Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

            MultiEffect {
                source: notifPill
                anchors.fill: notifPill
                visible: root.theme.isPurple
                shadowEnabled: true
                shadowColor: root.theme.glow
                shadowBlur: 0.85
            }

            Rectangle {
                id: notifPill
                anchors.fill: parent
                radius: Math.max(5, Math.round(root.theme.px(6, root.screenH)))
                color: (root.notifOpen || notifMa.containsMouse) ? root.theme.surfaceHover : root.theme.surface
                border.width: 1
                border.color: (root.notifOpen || notifMa.containsMouse) ? root.theme.borderTyping : root.theme.border
                Behavior on color { ColorAnimation { duration: 120 } }
                Behavior on border.color { ColorAnimation { duration: 120 } }

                Row {
                    id: notifRow
                    anchors.centerIn: parent
                    spacing: root.theme.grid(1, root.screenH)
                    Text {
                        text: root.notifDnd ? "󰂛" : (root.notifCount > 0 ? "󱅫" : "󰂚")
                        color: root.notifDnd ? root.theme.textMuted : root.theme.accentBright
                        font.family: root.theme.fontMono
                        font.pixelSize: root.iconPx
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Text {
                        text: root.notifText
                        color: root.theme.text
                        font.family: root.theme.fontSans
                        font.pixelSize: root.fontPx
                        font.weight: Font.Medium
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }

                MouseArea {
                    id: notifMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.notifClicked()
                }
            }
        }

        // Privacy-safe next-event countdown pill (hidden in strict privacy mode)
        Item {
            visible: root.nextEventActive && root.nextEventText !== "" && !root.strictPrivacy && !root.theme.strictPrivacy
            width: nextEvRow.implicitWidth + root.pillPadX * 2
            height: root.pillH

            MultiEffect {
                source: nextEvPill
                anchors.fill: nextEvPill
                visible: root.theme.isPurple
                shadowEnabled: true
                shadowColor: root.theme.glow
                shadowBlur: 0.85
            }

            Rectangle {
                id: nextEvPill
                anchors.fill: parent
                radius: Math.max(5, Math.round(root.theme.px(6, root.screenH)))
                color: root.theme.surface
                border.width: 1
                border.color: root.theme.border

                Row {
                    id: nextEvRow
                    anchors.centerIn: parent
                    spacing: root.theme.grid(0.85, root.screenH)
                    Text {
                        text: "󰃭"
                        color: root.theme.accentBright
                        font.family: root.theme.fontMono
                        font.pixelSize: root.iconPx
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Text {
                        text: root.nextEventText
                        color: root.theme.textDim
                        font.family: root.theme.fontSans
                        font.pixelSize: root.fontPx
                        font.weight: Font.Medium
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }
            }
        }

        // Running Timer / Pomodoro live pill
        Item {
            visible: root.clockBadgeActive && root.clockBadgeText !== ""
            width: clkBadgeRow.implicitWidth + root.pillPadX * 2
            height: root.pillH

            MultiEffect {
                source: clkBadgePill
                anchors.fill: clkBadgePill
                visible: root.theme.isPurple
                shadowEnabled: true
                shadowColor: root.theme.glow
                shadowBlur: 0.85
            }

            Rectangle {
                id: clkBadgePill
                anchors.fill: parent
                radius: Math.max(5, Math.round(root.theme.px(6, root.screenH)))
                color: root.theme.surface
                border.width: 1
                border.color: root.theme.borderTyping

                Row {
                    id: clkBadgeRow
                    anchors.centerIn: parent
                    spacing: root.theme.grid(0.85, root.screenH)
                    Text {
                        text: root.clockBadgeIcon
                        color: root.theme.accentBright
                        font.family: root.theme.fontMono
                        font.pixelSize: root.iconPx
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Text {
                        text: root.clockBadgeText
                        color: root.theme.text
                        font.family: root.theme.fontSans
                        font.pixelSize: root.fontPx
                        font.weight: Font.DemiBold
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }
            }
        }
    }

    // ── Top-Right: Interactive Cached Weather Pill ─────────────────────────────
    Item {
        visible: root.theme.showWeather
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.topMargin: root.edgeMargin
        anchors.rightMargin: root.edgeMargin
        width: weatherRow.implicitWidth + root.pillPadX * 2
        height: root.pillH
        scale: weatherMa.pressed ? 0.96 : (weatherMa.containsMouse ? 1.03 : 1.0)
        Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

        MultiEffect {
            source: weatherPill
            anchors.fill: weatherPill
            visible: root.theme.isPurple
            shadowEnabled: true
            shadowColor: root.theme.glow
            shadowBlur: 0.85
        }

        Rectangle {
            id: weatherPill
            anchors.fill: parent
            radius: Math.max(5, Math.round(root.theme.px(6, root.screenH)))
            color: (root.weatherOpen || weatherMa.containsMouse) ? root.theme.surfaceHover : root.theme.surface
            border.width: 1
            border.color: (root.weatherOpen || weatherMa.containsMouse) ? root.theme.borderTyping : root.theme.border
            Behavior on color { ColorAnimation { duration: 120 } }
            Behavior on border.color { ColorAnimation { duration: 120 } }

            Row {
                id: weatherRow
                anchors.centerIn: parent
                spacing: root.theme.grid(1, root.screenH)
                Text {
                    text: root.weatherIcon
                    color: root.theme.accentBright
                    font.family: root.theme.fontMono
                    font.pixelSize: root.iconPx
                    anchors.verticalCenter: parent.verticalCenter
                }
                Text {
                    text: root.weatherTemp
                    color: root.theme.text
                    font.family: root.theme.fontSans
                    font.pixelSize: root.fontPx
                    font.weight: Font.Medium
                    anchors.verticalCenter: parent.verticalCenter
                }
            }

            MouseArea {
                id: weatherMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.weatherClicked()
            }
        }
    }

    // ── Bottom-Left: Battery % + Interactive Wi-Fi SSID Pill ───────────────────
    Item {
        id: blItem
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.bottomMargin: root.edgeMargin
        anchors.leftMargin: root.edgeMargin
        width: Math.min(Math.round(root.screenW * 0.27), blRow.implicitWidth + root.pillPadX * 2)
        height: root.pillH
        scale: wifiMa.pressed ? 0.96 : (wifiMa.containsMouse ? 1.03 : 1.0)
        Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

        MultiEffect {
            source: blPill
            anchors.fill: blPill
            visible: root.theme.isPurple
            shadowEnabled: true
            shadowColor: root.theme.glow
            shadowBlur: 0.85
        }

        Rectangle {
            id: blPill
            anchors.fill: parent
            radius: Math.max(5, Math.round(root.theme.px(6, root.screenH)))
            color: (root.wifiOpen || wifiMa.containsMouse) ? root.theme.surfaceHover : root.theme.surface
            border.width: 1
            border.color: (root.wifiOpen || wifiMa.containsMouse) ? root.theme.borderTyping : root.theme.border
            clip: true
            Behavior on color { ColorAnimation { duration: 120 } }
            Behavior on border.color { ColorAnimation { duration: 120 } }

            Row {
                id: blRow
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.leftMargin: root.pillPadX
                spacing: root.theme.grid(1.5, root.screenH)

                Row {
                    visible: root.batPresent
                    spacing: root.theme.grid(0.75, root.screenH)
                    anchors.verticalCenter: parent.verticalCenter
                    Text {
                        text: root.batIcon
                        color: root.batCharging ? root.theme.success : (root.batLow ? root.theme.error : root.theme.accentBright)
                        font.family: root.theme.fontMono
                        font.pixelSize: root.iconPx
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Text {
                        text: root.batText
                        color: root.batCharging ? root.theme.success : (root.batLow ? root.theme.error : root.theme.text)
                        font.family: root.theme.fontSans
                        font.pixelSize: root.fontPx
                        font.weight: Font.Medium
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }

                Rectangle {
                    visible: root.batPresent
                    width: 1
                    height: Math.round(root.pillH * 0.42)
                    color: root.theme.border
                    anchors.verticalCenter: parent.verticalCenter
                }

                Row {
                    spacing: root.theme.grid(0.75, root.screenH)
                    anchors.verticalCenter: parent.verticalCenter
                    Text {
                        text: root.wifiIcon
                        color: root.theme.accentBright
                        font.family: root.theme.fontMono
                        font.pixelSize: root.iconPx
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Text {
                        text: root.wifiText
                        color: root.theme.text
                        font.family: root.theme.fontSans
                        font.pixelSize: root.fontPx
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                        width: Math.min(implicitWidth, Math.round(root.screenW * 0.13))
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }
            }

            MouseArea {
                id: wifiMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.wifiClicked()
            }
        }
    }
}
