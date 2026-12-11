// shell.qml — Quickshell WlSessionLock + PAM authentication entrypoint (and safe --preview window sharing the exact UI).
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Pam
import "./components"

ShellRoot {
    id: root

    readonly property bool previewMode: Quickshell.env("LOCK_PREVIEW") === "1"
    readonly property string previewBgOverride: Quickshell.env("LOCK_PREVIEW_BG_PATH") || ""
    readonly property string previewInputText: Quickshell.env("LOCK_PREVIEW_INPUT") || ""
    readonly property bool previewWrongState: Quickshell.env("LOCK_PREVIEW_WRONG") === "1"
    readonly property real previewScaleOverride: parseFloat(Quickshell.env("LOCK_PREVIEW_SCALE") || "1.0") || 1.0

    readonly property string username: Quickshell.env("USER") || "user"
    readonly property string facePath: Quickshell.env("HOME") + "/.face"

    property bool checking: false
    property bool unlocking: false
    property bool capsLockOn: false
    property bool fingerprintEnrolled: false
    property int fprintAttempts: 0
    property string fprintStatus: ""
    property int failedAttempts: previewWrongState ? 1 : 0
    property string errorText: previewWrongState ? "Incorrect password (1)" : ""
    property string layoutCode: "EN"
    property string primaryMonitorName: ""
    property string activeMonitorName: ""
    property string displayName: ""
    property string uptimeStr: ""
    property string pendingPassword: ""

    Theme { id: appTheme }

    function refreshCaps() {
        if (!capsProc.running) capsProc.running = true;
    }

    // Light safety refresh for Caps Lock (instant refresh also fires on keypress)
    Timer {
        interval: 1500
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refreshCaps()
    }

    Process {
        id: capsProc
        command: [appTheme.lockDir + "/scripts/caps-check"]
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: root.capsLockOn = (this.text.trim() === "true")
        }
    }

    Process {
        id: sysProc
        running: true
        command: [appTheme.lockDir + "/scripts/sys-status"]
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                try {
                    const obj = JSON.parse(this.text.trim());
                    if (obj.layout) root.layoutCode = obj.layout;
                    if (obj.displayName) root.displayName = obj.displayName;
                    if (obj.uptime !== undefined) root.uptimeStr = obj.uptime;
                    if (obj.primaryMonitor) {
                        root.primaryMonitorName = obj.primaryMonitor;
                        if (root.activeMonitorName === "") {
                            root.activeMonitorName = obj.primaryMonitor;
                        }
                    }
                } catch (e) {}
            }
        }
    }

    Process {
        id: fprintCheckProc
        running: appTheme.fingerprintCfg
        command: [appTheme.lockDir + "/scripts/fprint-check"]
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                root.fingerprintEnrolled = (this.text.trim() === "true");
                if (root.fingerprintEnrolled && !root.previewMode && !fprintPam.active) {
                    root.fprintStatus = "Touch sensor or enter password";
                    fprintPam.start();
                }
            }
        }
    }

    // Primary PAM context for password entry
    PamContext {
        id: pamAuth
        configDirectory: "/etc/pam.d"
        config: "hyprlock"
        user: root.username

        onPamMessage: {
            if (responseRequired) {
                if (root.pendingPassword !== "") {
                    const pwd = root.pendingPassword;
                    root.pendingPassword = "";
                    respond(pwd);
                } else {
                    respond("");
                }
            }
        }

        onCompleted: result => {
            pamTimeoutTimer.stop();
            root.checking = false;
            root.pendingPassword = "";
            if (result === PamResult.Success) {
                root.beginUnlock();
            } else {
                root.failedAttempts += 1;
                root.errorText = "Incorrect password (" + root.failedAttempts + ")";
                resetFocusTimer.restart();
            }
        }

        onError: err => {
            pamTimeoutTimer.stop();
            root.checking = false;
            root.pendingPassword = "";
            root.failedAttempts += 1;
            root.errorText = "Authentication error (" + root.failedAttempts + ")";
            resetFocusTimer.restart();
        }
    }

    Timer {
        id: pamTimeoutTimer
        interval: 10000
        onTriggered: {
            if (root.checking && !root.previewMode) {
                if (pamAuth.active) pamAuth.abort();
                root.checking = false;
                root.pendingPassword = "";
                root.failedAttempts += 1;
                root.errorText = "Authentication timed out (" + root.failedAttempts + ")";
                resetFocusTimer.restart();
            }
        }
    }

    // Concurrent PAM context listening for enrolled fingerprint sensor touches
    PamContext {
        id: fprintPam
        configDirectory: "/etc/pam.d"
        config: "hyprlock"
        user: root.username

        onCompleted: result => {
            if (result === PamResult.Success) {
                root.fprintStatus = "Fingerprint matched";
                root.beginUnlock();
            } else {
                root.fprintAttempts += 1;
                if (root.fprintAttempts < 3 && !root.unlocking && !root.previewMode) {
                    root.fprintStatus = "Sensor mismatch (" + root.fprintAttempts + "/3) — try again";
                    fprintRetryTimer.restart();
                } else {
                    root.fprintStatus = "Fingerprint locked — use password";
                }
            }
        }

        onError: err => {
            if (!root.unlocking) {
                root.fprintStatus = "Fingerprint unavailable — use password";
            }
        }
    }

    Timer {
        id: fprintRetryTimer
        interval: 850
        onTriggered: {
            if (root.fingerprintEnrolled && !root.unlocking && !root.previewMode && !fprintPam.active) {
                root.fprintStatus = "Touch sensor or enter password";
                fprintPam.start();
            }
        }
    }

    Timer {
        id: resetFocusTimer
        interval: 20
        onTriggered: {
            for (let i = 0; i < root.surfaceRefs.length; i++) {
                if (root.surfaceRefs[i]) root.surfaceRefs[i].resetInputFocus();
            }
            if (previewWin.item && previewWin.item.resetView) {
                previewWin.item.resetView();
            }
        }
    }

    Timer {
        id: finishUnlockTimer
        interval: 155
        onTriggered: {
            if (!root.previewMode) {
                if (fprintPam.active) fprintPam.abort();
                sessionLock.locked = false;
                quitFlushTimer.start();
            } else {
                Qt.quit();
            }
        }
    }

    function beginUnlock() {
        if (root.unlocking) return;
        root.unlocking = true;
        root.errorText = "";
        finishUnlockTimer.start();
    }

    function authenticate(password) {
        if (root.checking || root.unlocking) return;
        root.errorText = "";
        root.checking = true;

        if (root.previewMode) {
            root.pendingPassword = password;
            previewCheckTimer.restart();
            return;
        }

        if (pamAuth.active) pamAuth.abort();
        root.pendingPassword = password;
        pamTimeoutTimer.restart();
        if (!pamAuth.start()) {
            pamTimeoutTimer.stop();
            root.checking = false;
            root.pendingPassword = "";
            root.failedAttempts += 1;
            root.errorText = "Authentication unavailable";
            resetFocusTimer.restart();
        }
    }

    Timer {
        id: previewCheckTimer
        interval: 620
        onTriggered: {
            const pwd = root.pendingPassword;
            root.pendingPassword = "";
            root.checking = false;
            if (pwd === "test") {
                root.beginUnlock();
            } else {
                root.failedAttempts += 1;
                root.errorText = "Incorrect password (" + root.failedAttempts + ")";
                resetFocusTimer.restart();
            }
        }
    }

    function isPrimaryScreen(screen) {
        if (!screen) {
            return Quickshell.screens.length <= 1;
        }
        const target = root.activeMonitorName !== "" ? root.activeMonitorName : root.primaryMonitorName;
        if (target !== "") {
            return screen.name === target;
        }
        return Quickshell.screens.length > 0 && screen === Quickshell.screens[0];
    }

    function activateMonitor(screen) {
        if (screen && screen.name && screen.name !== root.activeMonitorName) {
            root.activeMonitorName = screen.name;
            resetFocusTimer.restart();
        }
    }

    property var surfaceRefs: []

    Timer {
        id: quitFlushTimer
        interval: 180
        onTriggered: Qt.quit()
    }

    // ── Real Secure Lock (ext-session-lock-v1 directly under ShellRoot) ────────
    WlSessionLock {
        id: sessionLock
        locked: !root.previewMode

        onSecureChanged: {
            if (!locked && !secure) {
                Qt.quit();
            }
        }

        WlSessionLockSurface {
            id: lockSurface
            color: appTheme.vignette

            Component.onCompleted: root.surfaceRefs.push(lockView)
            Component.onDestruction: {
                const idx = root.surfaceRefs.indexOf(lockView);
                if (idx >= 0) root.surfaceRefs.splice(idx, 1);
            }

            LockView {
                id: lockView
                theme: appTheme
                isPrimary: root.isPrimaryScreen(lockSurface.screen)
                previewMode: false
                surfaceVisible: lockSurface.visible
                unlocking: root.unlocking
                checking: root.checking
                capsLockOn: root.capsLockOn
                fingerprintEnrolled: root.fingerprintEnrolled
                fprintStatus: root.fprintStatus
                failedAttempts: root.failedAttempts
                errorText: root.errorText
                avatarPath: root.facePath
                username: root.username
                displayName: root.displayName
                uptimeStr: root.uptimeStr
                layoutCode: root.layoutCode
                previewBgOverride: ""
                previewInputText: ""
                onPasswordSubmitted: pwd => root.authenticate(pwd)
                onInputTyped: {
                    if (!root.previewWrongState && root.errorText !== "") {
                        root.errorText = "";
                    }
                }
                onCapsCheckRequested: root.refreshCaps()
                onRefreshSysStatusRequested: if (!sysProc.running) sysProc.running = true
                onMonitorActivated: root.activateMonitor(lockSurface.screen)
            }
        }
    }

    // ── Safe Preview Window (--preview mode, non-locking overlay window) ───────
    Loader {
        id: previewWin
        active: root.previewMode
        sourceComponent: PanelWindow {
            id: pwin
            screen: Quickshell.screens.length > 0 ? Quickshell.screens[0] : null
            color: appTheme.vignette
            exclusionMode: ExclusionMode.Ignore
            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "lockscreen-preview"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

            function resetView() { previewView.resetInputFocus(); }

            LockView {
                id: previewView
                theme: appTheme
                isPrimary: true
                previewMode: true
                surfaceVisible: pwin.visible
                unlocking: root.unlocking
                checking: root.checking
                capsLockOn: root.capsLockOn
                fingerprintEnrolled: root.fingerprintEnrolled
                fprintStatus: root.fprintStatus
                failedAttempts: root.failedAttempts
                errorText: root.errorText
                avatarPath: root.facePath
                username: root.username
                displayName: root.displayName
                uptimeStr: root.uptimeStr
                layoutCode: root.layoutCode
                previewBgOverride: root.previewBgOverride
                previewInputText: root.previewInputText
                logicalScaleOverride: root.previewScaleOverride
                onPasswordSubmitted: pwd => root.authenticate(pwd)
                onInputTyped: {
                    if (!root.previewWrongState && root.errorText !== "") {
                        root.errorText = "";
                    }
                }
                onCapsCheckRequested: root.refreshCaps()
                onRefreshSysStatusRequested: if (!sysProc.running) sysProc.running = true
                onPreviewEscape: Qt.quit()
            }
        }
    }
}
