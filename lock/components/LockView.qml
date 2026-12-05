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
    required property int failedAttempts
    required property string errorText
    required property string avatarPath
    required property string username
    required property string layoutCode
    required property string previewBgOverride
    required property string previewInputText
    property real logicalScaleOverride: 1.0
    property string activePopup: previewMode ? (Quickshell.env("LOCK_PREVIEW_POPUP") || "") : ""

    signal passwordSubmitted(string password)
    signal previewEscape()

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

    Keys.onPressed: event => {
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
    }

    // Clicking empty background closes open popups and restores input focus seamlessly
    MouseArea {
        anchors.fill: parent
        enabled: root.isPrimary
        onClicked: {
            if (root.activePopup !== "") {
                root.activePopup = "";
            }
            root.focusPassword();
        }
    }

    // Secondary or hot-plugged monitors show blurred background + minimal ambient clock
    Item {
        visible: !root.isPrimary
        anchors.fill: parent
        opacity: 0.76

        Clock {
            theme: root.theme
            screenH: root.height * root.logicalScaleOverride
            ambientMode: true
            anchors.centerIn: parent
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

        // Top & Bottom-left Status Pills
        StatusPills {
            id: statusPills
            theme: root.theme
            screenH: foregroundUi.effH
            screenW: foregroundUi.effW
            wifiOpen: root.activePopup === "wifi"
            notifOpen: root.activePopup === "notifs"
            onWifiClicked: {
                root.activePopup = (root.activePopup === "wifi") ? "" : "wifi";
                if (root.activePopup === "") root.focusPassword();
            }
            onNotifClicked: {
                root.activePopup = (root.activePopup === "notifs") ? "" : "notifs";
                root.focusPassword();
            }
        }

        // Center Clock + Date anchored vertically around 0.285H
        Clock {
            id: clockItem
            theme: root.theme
            screenH: foregroundUi.effH
            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.max(Math.round(foregroundUi.effH * 0.08), Math.round(root.height * 0.285 - height / 2))
        }

        // Circular Avatar + Semibold Username around 0.505H (never collides with Clock/Date)
        Avatar {
            id: avatarItem
            theme: root.theme
            screenH: foregroundUi.effH
            avatarPath: root.avatarPath
            username: root.username
            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.max(clockItem.y + clockItem.height + root.theme.grid(2, foregroundUi.effH), Math.round(root.height * 0.505 - height / 2))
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
            onDpmsSleepRequested: {
                if (root.activePopup !== "") {
                    root.activePopup = "";
                    root.focusPassword();
                } else if (!root.previewMode) {
                    Quickshell.execDetached(["hyprctl", "dispatch", "dpms", "off"]);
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
    }
}
