// shell.qml — Isolated Quickshell WlSessionLock + concurrent PAM authentication entrypoint (Zero IPC unlock).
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
    readonly property string sessionNonce: Quickshell.env("LOCK_AUTH_NONCE") || ""

    readonly property string username: Quickshell.env("USER") || "user"
    readonly property string facePath: Quickshell.env("HOME") + "/.face"

    property bool checking: false
    property bool unlocking: false
    property string unlockMethod: "password"
    property bool commitDone: root.previewMode
    property bool fadeDone: false
    property bool capsLockOn: false

    property bool fingerprintEnrolled: false
    property bool fprintPamReady: false
    property int fprintAttempts: 0
    property string fprintStatus: ""

    property bool u2fActive: false
    property bool u2fWasPresent: false
    property string u2fStatus: ""

    property bool strictPrivacy: appTheme.strictPrivacy
    property bool pendingDisablePrivacy: false
    property string authHintText: ""
    property string lockWarningText: previewWrongState ? "1 unsuccessful unlock attempt" : ""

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

    function toggleStrictPrivacy() {
        if (!root.strictPrivacy) {
            root.strictPrivacy = true;
            root.pendingDisablePrivacy = false;
            root.authHintText = "Strict Privacy enabled (Alt+P)";
            if (!privacyEnableProc.running) privacyEnableProc.running = true;
            if (!sysProc.running) sysProc.running = true;
        } else {
            // Disabling Strict Privacy requires successful PAM authentication
            root.pendingDisablePrivacy = true;
            root.authHintText = "Authenticate to disable Strict Privacy";
        }
    }

    function recordFailAudit(method, reason) {
        if (root.previewMode) return;
        const p = Qt.createQmlObject('import Quickshell.Io; Process {}', root);
        p.command = ["python3", appTheme.lockDir + "/scripts/sec-audit.py", "--record-fail", method, reason];
        p.onExited.connect(function() {
            if (!auditSummaryProc.running) auditSummaryProc.running = true;
            p.destroy();
        });
        p.running = true;
    }

    // Light safety refresh for Caps Lock (instant refresh also fires on keypress)
    Timer {
        interval: 1500
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refreshCaps()
    }

    // Monitor FIDO2/U2F USB presence while waiting so unplugging a key never bypasses auth
    Timer {
        interval: 3000
        running: !root.previewMode && (root.u2fActive || root.u2fWasPresent)
        repeat: true
        onTriggered: if (!authCapsProc.running) authCapsProc.running = true
    }

    Process {
        id: privacyEnableProc
        command: [appTheme.lockDir + "/scripts/privacy-ctl", "--enable"]
    }

    Process {
        id: auditSummaryProc
        running: !root.previewMode
        command: ["python3", appTheme.lockDir + "/scripts/sec-audit.py", "--lockscreen-summary"]
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                try {
                    const obj = JSON.parse(this.text.trim());
                    if (obj.warningText !== undefined) root.lockWarningText = obj.warningText;
                } catch (e) {}
            }
        }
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
                    if (obj.displayName !== undefined) root.displayName = obj.displayName;
                    if (obj.uptime !== undefined) root.uptimeStr = obj.uptime;
                    if (obj.strictPrivacy !== undefined && obj.strictPrivacy) root.strictPrivacy = true;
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
        id: authCapsProc
        running: true
        command: [appTheme.lockDir + "/scripts/auth-caps"]
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                try {
                    const obj = JSON.parse(this.text.trim());
                    root.fingerprintEnrolled = !!obj.fprintEnrolled;
                    root.fprintPamReady = !!obj.fprintActive;
                    if (root.fingerprintEnrolled && !root.previewMode) {
                        if (root.fprintPamReady) {
                            if (!fprintPam.active && root.fprintAttempts < 3) {
                                root.fprintStatus = "Touch sensor or enter password";
                                fprintPam.start();
                            }
                        } else {
                            root.fprintStatus = "Fingerprint enrolled (PAM approval needed)";
                        }
                    }

                    const nowU2f = !!obj.u2fActive;
                    if (nowU2f) {
                        root.u2fActive = true;
                        root.u2fWasPresent = true;
                        if (!u2fPam.active && !root.previewMode) {
                            root.u2fStatus = "Touch security key";
                            u2fPam.start();
                        }
                    } else {
                        if (root.u2fWasPresent) {
                            if (u2fPam.active) u2fPam.abort();
                            root.u2fStatus = "Security key removed — password required";
                            root.recordFailAudit("fido2", "device_disconnected");
                        } else if (obj.u2fToken) {
                            root.u2fStatus = "Security key detected (PAM approval needed)";
                        }
                        root.u2fActive = false;
                    }
                } catch (e) {}
            }
        }
    }

    // Primary PAM context strictly dedicated to password entry (never blocked by biometrics/FIDO2)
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
                root.beginUnlock("password");
            } else {
                root.failedAttempts += 1;
                root.recordFailAudit("password", "bad_credentials");
                root.errorText = "Incorrect password (" + root.failedAttempts + ")";
                resetFocusTimer.restart();
            }
        }

        onError: err => {
            pamTimeoutTimer.stop();
            root.checking = false;
            root.pendingPassword = "";
            root.failedAttempts += 1;
            root.recordFailAudit("password", "pam_error");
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
                root.recordFailAudit("password", "timeout");
                root.errorText = "Authentication timed out (" + root.failedAttempts + ")";
                resetFocusTimer.restart();
            }
        }
    }

    // Concurrent PAM context for enrolled fingerprint touches (requires approved fprint PAM service)
    PamContext {
        id: fprintPam
        configDirectory: "/etc/pam.d"
        config: appTheme.fprintPamService
        user: root.username

        onCompleted: result => {
            if (root.unlocking) return;
            if (result === PamResult.Success) {
                root.fprintStatus = "Fingerprint matched";
                root.beginUnlock("fingerprint");
            } else {
                root.fprintAttempts += 1;
                root.recordFailAudit("fingerprint", "fprint_mismatch");
                if (root.fprintAttempts < 3 && !root.unlocking && !root.previewMode) {
                    root.fprintStatus = "Sensor mismatch (" + root.fprintAttempts + "/3) — use password or retry";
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
            if (root.fingerprintEnrolled && root.fprintPamReady && !root.unlocking && !root.previewMode && !fprintPam.active) {
                root.fprintStatus = "Touch sensor or enter password";
                fprintPam.start();
            }
        }
    }

    // Concurrent PAM context for FIDO2/U2F hardware security keys
    PamContext {
        id: u2fPam
        configDirectory: "/etc/pam.d"
        config: appTheme.u2fPamService
        user: root.username

        onCompleted: result => {
            if (result === PamResult.Success) {
                root.u2fStatus = "Security key verified";
                root.beginUnlock("fido2");
            } else {
                root.recordFailAudit("fido2", "u2f_failed");
                root.u2fStatus = "Security key failed — use password";
            }
        }

        onError: err => {
            if (!root.unlocking) {
                root.u2fStatus = "Security key unavailable — use password";
            }
        }
    }

    Process {
        id: commitUnlockProc
        onExited: (exitCode, exitStatus) => {
            root.commitDone = true;
            root.tryCompleteExit();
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
            root.fadeDone = true;
            root.tryCompleteExit();
        }
    }

    function tryCompleteExit() {
        if (!root.fadeDone || !root.commitDone) return;
        if (!root.previewMode) {
            sessionLock.locked = false;
            quitFlushTimer.start();
        } else {
            Qt.quit();
        }
    }

    function beginUnlock(method) {
        if (root.unlocking) return;
        root.unlockMethod = method || "password";
        root.unlocking = true;
        root.errorText = "";
        if (!root.previewMode) {
            if (fprintPam.active) fprintPam.abort();
            if (u2fPam.active) u2fPam.abort();
            const args = ["python3", appTheme.lockDir + "/scripts/sec-audit.py", "--commit-unlock", root.unlockMethod, root.sessionNonce];
            if (root.pendingDisablePrivacy) args.push("--disable-strict");
            root.commitDone = false;
            commitUnlockProc.command = args;
            commitUnlockProc.running = true;
        } else {
            root.commitDone = true;
        }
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
            root.recordFailAudit("password", "pam_start_failed");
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
                root.beginUnlock("password");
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
        interval: 120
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
                u2fActive: root.u2fActive
                u2fStatus: root.u2fStatus
                authHintText: root.authHintText
                strictPrivacy: root.strictPrivacy
                lockWarningText: root.lockWarningText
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
                onStrictPrivacyToggled: root.toggleStrictPrivacy()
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
                u2fActive: root.u2fActive
                u2fStatus: root.u2fStatus
                authHintText: root.authHintText
                strictPrivacy: root.strictPrivacy
                lockWarningText: root.lockWarningText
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
                onStrictPrivacyToggled: {
                    root.strictPrivacy = !root.strictPrivacy;
                    root.authHintText = root.strictPrivacy ? "Strict Privacy preview enabled" : "";
                }
            }
        }
    }
}
