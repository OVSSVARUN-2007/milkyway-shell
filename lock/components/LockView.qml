// LockView.qml — Shared fullscreen lock UI composition used identically by WlSessionLockSurface and --preview window.
import QtQuick
import Quickshell

FocusScope {
    id: root
    required property var theme
    required property bool isPrimary
    required property bool previewMode
    required property bool surfaceVisible
    required property bool unlocking
    required property bool checking
    required property bool capsLockOn
    required property bool fingerprintEnrolled
    property string fprintStatus: ""
    property bool u2fActive: false
    property string u2fStatus: ""
    property string authHintText: ""
    property bool strictPrivacy: false
    property string lockWarningText: ""
    required property int failedAttempts
    required property string errorText
    required property string avatarPath
    required property string username
    property string displayName: ""
    property string uptimeStr: ""
    required property string layoutCode
    required property string previewBgOverride
    required property string previewInputText
    property real logicalScaleOverride: 1.0
    property string activePopup: previewMode ? (Quickshell.env("LOCK_PREVIEW_POPUP") || "") : ""

    signal passwordSubmitted(string password)
    signal inputTyped()
    signal refreshSysStatusRequested()
    signal previewEscape()
    signal capsCheckRequested()
    signal monitorActivated()
    signal strictPrivacyToggled()

    anchors.fill: parent
    focus: root.isPrimary

    function focusPassword() {
        if (root.isPrimary) {
            pwdField.focusInput();
        }
    }

    function resetInputFocus() {
        if (root.isPrimary) {
            pwdField.clearAndFocus();
        }
    }

    onSurfaceVisibleChanged: {
        if (surfaceVisible && root.isPrimary) {
            foregroundUi.playEnter();
            refocusDelay.restart();
        }
    }

    onIsPrimaryChanged: {
        if (isPrimary) {
            foregroundUi.playEnter();
            refocusDelay.restart();
        }
    }

    function handleHardwareMediaKey(event) {
        if (event.key === Qt.Key_CapsLock) {
            root.capsCheckRequested();
            return false;
        }
        if (event.key === Qt.Key_VolumeUp) {
            Quickshell.execDetached(["wpctl", "set-volume", "-l", "1", "@DEFAULT_AUDIO_SINK@", "5%+"]);
            if (root.activePopup === "controls") quickPanel.runCtl(["--status"]);
            return true;
        }
        if (event.key === Qt.Key_VolumeDown) {
            Quickshell.execDetached(["wpctl", "set-volume", "@DEFAULT_AUDIO_SINK@", "5%-"]);
            if (root.activePopup === "controls") quickPanel.runCtl(["--status"]);
            return true;
        }
        if (event.key === Qt.Key_VolumeMute) {
            Quickshell.execDetached(["wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "toggle"]);
            if (root.activePopup === "controls") quickPanel.runCtl(["--status"]);
            return true;
        }
        if (event.key === Qt.Key_MicMute) {
            Quickshell.execDetached(["wpctl", "set-mute", "@DEFAULT_AUDIO_SOURCE@", "toggle"]);
            if (root.activePopup === "controls") quickPanel.runCtl(["--status"]);
            return true;
        }
        if (event.key === Qt.Key_MediaTogglePlayPause || event.key === Qt.Key_MediaPlay || event.key === Qt.Key_MediaPause) {
            Quickshell.execDetached([root.theme.lockDir + "/scripts/media", "--toggle"]);
            return true;
        }
        if (event.key === Qt.Key_MediaNext) {
            Quickshell.execDetached([root.theme.lockDir + "/scripts/media", "--next"]);
            return true;
        }
        if (event.key === Qt.Key_MediaPrevious) {
            Quickshell.execDetached([root.theme.lockDir + "/scripts/media", "--prev"]);
            return true;
        }
        return false;
    }

    Timer {
        id: layoutRefreshTimer
        interval: 140
        onTriggered: root.refreshSysStatusRequested()
    }

    function togglePopupPanel(name) {
        root.activePopup = (root.activePopup === name) ? "" : name;
        if (root.activePopup === "") {
            root.focusPassword();
        }
    }

    function handleLockShortcut(event) {
        if (!root.isPrimary) return false;
        if (event.key === Qt.Key_Escape) {
            if (root.activePopup !== "") {
                root.activePopup = "";
                root.focusPassword();
                return true;
            }
            if (!pwdField.hasInput) {
                if (root.previewMode) {
                    root.previewEscape();
                } else {
                    Quickshell.execDetached([root.theme.lockDir + "/scripts/dpms-ctl", "off"]);
                }
                return true;
            }
            return false;
        }
        if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_Space) {
            Quickshell.execDetached(["hyprctl", "switchxkblayout", "all", "next"]);
            layoutRefreshTimer.restart();
            return true;
        }
        if (event.key === Qt.Key_F1) {
            togglePopupPanel("shortcuts");
            return true;
        }
        if (event.modifiers & Qt.AltModifier) {
            if (event.key === Qt.Key_W) {
                togglePopupPanel("wifi");
                return true;
            }
            if (event.key === Qt.Key_N) {
                togglePopupPanel("notifs");
                return true;
            }
            if (event.key === Qt.Key_K) {
                togglePopupPanel("controls");
                return true;
            }
            if (event.key === Qt.Key_C) {
                togglePopupPanel("weather");
                return true;
            }
            if (event.key === Qt.Key_R) {
                pwdField.toggleReveal();
                return true;
            }
            if (event.key === Qt.Key_P) {
                if (!root.strictPrivacy) {
                    root.activePopup = "";
                }
                root.strictPrivacyToggled();
                root.focusPassword();
                return true;
            }
        }
        return false;
    }

    Keys.onPressed: event => {
        if (handleHardwareMediaKey(event) || handleLockShortcut(event)) {
            event.accepted = true;
            return;
        }
        if (root.isPrimary && !wifiPanel.passphraseOpen && !event.accepted) {
            pwdField.handleFallbackKey(event);
        }
    }

    Timer {
        id: refocusDelay
        interval: 40
        onTriggered: {
            if (!wifiPanel.passphraseOpen) {
                root.focusPassword();
            }
        }
    }

    // Immediate opaque background ensures zero flash of desktop underneath
    Background {
        theme: root.theme
        backgroundPath: root.previewBgOverride !== "" ? root.previewBgOverride : root.theme.bgPath
        activeState: root.isPrimary && (root.activePopup !== "" || pwdField.hasInput || root.checking || root.failedAttempts > 0)
    }

    // Secondary or hot-plugged monitors show blurred background + minimal ambient clock (click switches unlock focus)
    Item {
        visible: !root.isPrimary
        anchors.fill: parent
        opacity: 0.78

        Column {
            anchors.centerIn: parent
            spacing: root.theme.grid(1.5, root.height * root.logicalScaleOverride)

            Clock {
                theme: root.theme
                screenH: root.height * root.logicalScaleOverride
                ambientMode: true
                anchors.horizontalCenter: parent.horizontalCenter
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.strictPrivacy ? "Strict Privacy Active · Click anywhere to unlock" : "Click anywhere to unlock here"
                color: root.theme.textMuted
                font.family: root.theme.fontSans
                font.pixelSize: Math.max(12, Math.round(root.height * root.logicalScaleOverride * 0.014))
                font.weight: Font.Medium
            }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.monitorActivated()
        }
    }

    FocusScope {
        id: foregroundUi
        visible: root.isPrimary
        focus: root.isPrimary
        anchors.fill: parent

        opacity: 1.0
        scale: 1.0

        function playEnter() {
            if (!root.unlocking && root.isPrimary) {
                enterAnim.restart();
            }
        }

        Component.onCompleted: {
            if (root.isPrimary) {
                playEnter();
                refocusDelay.restart();
            }
        }

        Keys.onPressed: event => {
            if (root.isPrimary && !wifiPanel.passphraseOpen && !event.accepted) {
                pwdField.handleFallbackKey(event);
            }
        }

        ParallelAnimation {
            id: enterAnim
            NumberAnimation { target: foregroundUi; property: "opacity"; from: 0.0; to: 1.0; duration: 250; easing.type: Easing.OutCubic }
            NumberAnimation { target: foregroundUi; property: "scale"; from: 0.985; to: 1.0; duration: 250; easing.type: Easing.OutCubic }
        }

        states: State {
            name: "unlocking"
            when: root.unlocking
            PropertyChanges { target: foregroundUi; opacity: 0.0; scale: 1.02 }
        }
        transitions: Transition {
            to: "unlocking"
            ParallelAnimation {
                NumberAnimation { property: "opacity"; duration: 150; easing.type: Easing.OutCubic }
                NumberAnimation { property: "scale"; duration: 150; easing.type: Easing.OutCubic }
            }
        }

        readonly property real effW: root.width * root.logicalScaleOverride
        readonly property real effH: root.height * root.logicalScaleOverride

        // Clicking empty foreground closes open popups cleanly and keeps password field focused
        MouseArea {
            anchors.fill: parent
            onClicked: {
                if (root.activePopup !== "") {
                    root.activePopup = "";
                }
                root.focusPassword();
            }
        }

        // Top & Bottom-left Status Pills
        StatusPills {
            id: statusPills
            theme: root.theme
            screenH: foregroundUi.effH
            screenW: foregroundUi.effW
            strictPrivacy: root.strictPrivacy
            wifiOpen: root.activePopup === "wifi" && !root.strictPrivacy
            notifOpen: root.activePopup === "notifs" && !root.strictPrivacy
            weatherOpen: root.activePopup === "weather" && !root.strictPrivacy
            onWifiClicked: {
                if (root.strictPrivacy) return;
                root.activePopup = (root.activePopup === "wifi") ? "" : "wifi";
                if (root.activePopup === "") root.focusPassword();
            }
            onNotifClicked: {
                if (root.strictPrivacy) return;
                root.activePopup = (root.activePopup === "notifs") ? "" : "notifs";
                root.focusPassword();
            }
            onWeatherClicked: {
                if (root.strictPrivacy) return;
                root.activePopup = (root.activePopup === "weather") ? "" : "weather";
                root.focusPassword();
            }
        }

        // Subtle macOS-style Intrusion Alert Banner when unsuccessful attempts occurred since last unlock
        Rectangle {
            id: intrusionBanner
            visible: root.lockWarningText !== ""
            anchors.top: parent.top
            anchors.topMargin: Math.round(foregroundUi.effH * 0.03)
            anchors.horizontalCenter: parent.horizontalCenter
            width: intrusionRow.implicitWidth + root.theme.grid(3.2, foregroundUi.effH)
            height: Math.max(32, Math.round(foregroundUi.effH * 0.038))
            radius: height / 2
            color: root.theme.panelBg
            border.width: 1
            border.color: root.theme.warning

            Row {
                id: intrusionRow
                anchors.centerIn: parent
                spacing: root.theme.grid(0.9, foregroundUi.effH)
                Text {
                    text: "󰀦"
                    color: root.theme.warning
                    font.family: root.theme.fontMono
                    font.pixelSize: Math.max(13, Math.round(foregroundUi.effH * 0.015))
                    anchors.verticalCenter: parent.verticalCenter
                }
                Text {
                    text: root.lockWarningText
                    color: root.theme.text
                    font.family: root.theme.fontSans
                    font.pixelSize: Math.max(12, Math.round(foregroundUi.effH * 0.0135))
                    font.weight: Font.Medium
                    anchors.verticalCenter: parent.verticalCenter
                }
            }
        }

        // Upper-center macOS Sonoma-style Clock + Date anchored cleanly at ~0.21H
        Clock {
            id: clockItem
            theme: root.theme
            screenH: foregroundUi.effH
            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.max(Math.round(foregroundUi.effH * 0.08), Math.round(root.height * 0.215 - height / 2))
        }

        // Circular Avatar + Greeting + Username/Uptime
        Avatar {
            id: avatarItem
            theme: root.theme
            screenH: foregroundUi.effH
            avatarPath: root.avatarPath
            username: root.username
            displayName: root.displayName
            uptimeStr: root.uptimeStr
            strictPrivacy: root.strictPrivacy
            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.max(clockItem.y + clockItem.height + root.theme.grid(3, foregroundUi.effH), Math.round(root.height * 0.515 - height / 2))
        }

        // Password Field directly in FocusScope chain (zero async Loader focus delay)
        PasswordField {
            id: pwdField
            visible: root.isPrimary
            focus: root.isPrimary
            theme: root.theme
            screenW: foregroundUi.effW
            screenH: foregroundUi.effH
            isPrimary: root.isPrimary
            checking: root.checking
            capsLockOn: root.capsLockOn
            fingerprintEnrolled: root.fingerprintEnrolled
            fprintStatus: root.fprintStatus
            u2fActive: root.u2fActive
            u2fStatus: root.u2fStatus
            authHintText: root.authHintText
            failedAttempts: root.failedAttempts
            errorText: root.errorText
            previewText: root.previewInputText
            previewMode: root.previewMode
            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.max(
                avatarItem.y + avatarItem.height + root.theme.grid(2, foregroundUi.effH),
                Math.round(root.height * 0.66 - boxH / 2)
            )
            onSubmitted: pwd => root.passwordSubmitted(pwd)
            onInputTyped: root.inputTyped()
            onCapsCheckRequested: root.capsCheckRequested()
            onDpmsSleepRequested: {
                if (root.activePopup !== "") {
                    root.activePopup = "";
                    root.focusPassword();
                } else if (!root.previewMode) {
                    Quickshell.execDetached([root.theme.lockDir + "/scripts/dpms-ctl", "off"]);
                }
            }
            onPreviewEscape: {
                if (root.activePopup !== "") {
                    root.activePopup = "";
                    root.focusPassword();
                } else {
                    root.previewEscape();
                }
            }
        }

        // Bottom-center Media Pill (hidden when no player active)
        MediaPill {
            theme: root.theme
            screenH: foregroundUi.effH
            screenW: foregroundUi.effW
            strictPrivacy: root.strictPrivacy
        }

        // Bottom-right Layout + Sleep / Restart / Power buttons
        SystemButtons {
            theme: root.theme
            screenH: foregroundUi.effH
            layoutCode: root.layoutCode
            previewMode: root.previewMode
            controlsOpen: root.activePopup === "controls"
            onControlsClicked: {
                root.activePopup = (root.activePopup === "controls") ? "" : "controls";
                root.focusPassword();
            }
        }

        // Bottom-left interactive Wi-Fi connection popover
        WifiPanel {
            id: wifiPanel
            theme: root.theme
            screenH: foregroundUi.effH
            screenW: foregroundUi.effW
            open: root.activePopup === "wifi"
            onCloseRequested: {
                root.activePopup = "";
                root.focusPassword();
            }
            onNetworkChanged: statusPills.refreshWifi()
            onPassphraseOpenChanged: {
                if (!passphraseOpen) {
                    refocusDelay.restart();
                }
            }
        }

        // Bottom-right Quick Controls popover (Volume / Brightness / Bluetooth / DND)
        QuickControlsPanel {
            id: quickPanel
            theme: root.theme
            screenH: foregroundUi.effH
            screenW: foregroundUi.effW
            open: root.activePopup === "controls"
            onControlsUpdated: statusPills.refreshAll()
            onCloseRequested: {
                root.activePopup = "";
                root.focusPassword();
            }
        }

        // Top-left interactive Notification Center popover
        NotifPanel {
            id: notifPanel
            theme: root.theme
            screenH: foregroundUi.effH
            screenW: foregroundUi.effW
            open: root.activePopup === "notifs"
            onNotificationsUpdated: statusPills.refreshNotifs()
            onCloseRequested: {
                root.activePopup = "";
                root.focusPassword();
            }
        }

        // Top-right interactive Cached Weather & Forecast popover
        WeatherPanel {
            id: weatherPanel
            theme: root.theme
            screenH: foregroundUi.effH
            screenW: foregroundUi.effW
            open: root.activePopup === "weather"
            weatherIcon: statusPills.weatherIcon
            weatherTemp: statusPills.weatherTemp
            weatherCity: statusPills.weatherCity
            weatherFeels: statusPills.weatherFeels
            weatherHumidity: statusPills.weatherHumidity
            weatherWind: statusPills.weatherWind
            weatherDesc: statusPills.weatherDesc
            weatherAqi: statusPills.weatherAqi
            weatherUv: statusPills.weatherUv
            weatherRain: statusPills.weatherRain
            weatherSun: statusPills.weatherSun
            weatherUpdated: statusPills.weatherUpdated
            forecast: statusPills.weatherForecast
            onCloseRequested: {
                root.activePopup = "";
                root.focusPassword();
            }
        }

        // Centered F1 Keyboard Shortcuts Cheat-Sheet
        ShortcutsOverlay {
            id: shortcutsOverlay
            theme: root.theme
            screenH: foregroundUi.effH
            screenW: foregroundUi.effW
            open: root.activePopup === "shortcuts"
            onCloseRequested: {
                root.activePopup = "";
                root.focusPassword();
            }
        }
    }
}
