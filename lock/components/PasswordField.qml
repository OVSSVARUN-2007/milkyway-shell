// PasswordField.qml — Pill (purple) or flat rounded-rect (blue) password input around 0.66H with animated dots, shake, Caps Lock & fprint hints.
import QtQuick
import QtQuick.Effects

FocusScope {
    id: root
    required property var theme
    required property real screenW
    required property real screenH
    required property bool isPrimary
    required property bool checking
    required property bool capsLockOn
    required property bool fingerprintEnrolled
    property string fprintStatus: ""
    property bool u2fActive: false
    property string u2fStatus: ""
    property string authHintText: ""
    required property int failedAttempts
    required property string errorText
    property string previewText: ""
    property bool previewMode: false
    property int cooldownSeconds: 0
    property bool revealPassword: false
    readonly property bool hasInput: hiddenInput.text.length > 0

    signal submitted(string password)
    signal inputTyped()
    signal previewEscape()
    signal dpmsSleepRequested()
    signal capsCheckRequested()

    readonly property real boxW: Math.max(260, Math.round(root.screenW * 0.26))
    readonly property real boxH: Math.max(40, Math.round(root.screenH * 0.05))
    readonly property int maxVisibleDots: Math.floor((boxW - boxH * 1.8) / Math.max(12, Math.round(boxH * 0.34)))

    width: Math.max(boxW + 80, errLabel.implicitWidth + 32, capsRow.implicitWidth + 32)
    height: boxH + root.theme.grid(8, root.screenH)
    focus: root.isPrimary

    function focusInput() {
        if (root.isPrimary) {
            hiddenInput.forceActiveFocus();
        }
    }

    function clearAndFocus() {
        hiddenInput.text = "";
        root.revealPassword = false;
        revealResetTimer.stop();
        focusInput();
    }

    Timer {
        id: revealResetTimer
        interval: 4000
        onTriggered: root.revealPassword = false
    }

    function toggleReveal() {
        if (!root.hasInput) return;
        root.revealPassword = !root.revealPassword;
        if (root.revealPassword) {
            revealResetTimer.restart();
        } else {
            revealResetTimer.stop();
        }
        focusInput();
    }

    function handleFallbackKey(event) {
        if (!root.isPrimary || root.checking || hiddenInput.activeFocus) return;
        if (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) return;
        focusInput();
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            if (hiddenInput.text.length > 0) {
                root.submitted(hiddenInput.text);
            }
            event.accepted = true;
        } else if (event.key === Qt.Key_Backspace) {
            if (hiddenInput.text.length > 0) {
                hiddenInput.text = hiddenInput.text.slice(0, -1);
            }
            event.accepted = true;
        } else if (event.key === Qt.Key_Escape) {
            root.previewEscape();
            event.accepted = true;
        } else if (event.text && event.text.length > 0 && event.text.charCodeAt(0) >= 32) {
            hiddenInput.text += event.text;
            event.accepted = true;
        }
    }

    function triggerShake(strong) {
        shakeAnim.amp = strong ? Math.round(root.theme.px(11, root.screenH)) : Math.round(root.theme.px(6, root.screenH));
        shakeAnim.restart();
    }

    onFailedAttemptsChanged: {
        if (failedAttempts > 0) {
            triggerShake(failedAttempts >= 3);
            if (root.theme.retryCooldownEnabled && failedAttempts >= 3 && !root.previewMode) {
                root.cooldownSeconds = Math.min(20, 3 * Math.pow(2, failedAttempts - 3));
                cooldownTimer.restart();
            }
        }
    }

    Timer {
        id: cooldownTimer
        interval: 1000
        repeat: true
        onTriggered: {
            if (root.cooldownSeconds > 0) {
                root.cooldownSeconds -= 1;
            }
            if (root.cooldownSeconds <= 0) {
                cooldownTimer.stop();
                root.focusInput();
            }
        }
    }

    Timer {
        id: autoClearTimer
        interval: root.theme.autoClearSeconds * 1000
        repeat: false
        onTriggered: {
            if (hiddenInput.text.length > 0 && !root.checking) {
                hiddenInput.text = "";
            }
        }
    }

    onCheckingChanged: {
        if (!checking) {
            focusInput();
        }
    }

    onVisibleChanged: {
        if (visible && root.isPrimary) {
            focusInput();
        }
    }

    Component.onCompleted: {
        if (root.previewText !== "") {
            hiddenInput.text = root.previewText;
        }
        focusInput();
    }

    Item {
        id: fieldShakeWrap
        width: root.boxW
        height: root.boxH
        anchors.top: parent.top
        anchors.horizontalCenter: parent.horizontalCenter
        property real shakeOffset: 0
        transform: Translate { x: fieldShakeWrap.shakeOffset }

        SequentialAnimation {
            id: shakeAnim
            property real amp: 6
            NumberAnimation { target: fieldShakeWrap; property: "shakeOffset"; to: -shakeAnim.amp; duration: 48; easing.type: Easing.InOutSine }
            NumberAnimation { target: fieldShakeWrap; property: "shakeOffset"; to: shakeAnim.amp; duration: 52; easing.type: Easing.InOutSine }
            NumberAnimation { target: fieldShakeWrap; property: "shakeOffset"; to: -shakeAnim.amp; duration: 52; easing.type: Easing.InOutSine }
            NumberAnimation { target: fieldShakeWrap; property: "shakeOffset"; to: shakeAnim.amp; duration: 52; easing.type: Easing.InOutSine }
            NumberAnimation { target: fieldShakeWrap; property: "shakeOffset"; to: -shakeAnim.amp * 0.7; duration: 50; easing.type: Easing.InOutSine }
            NumberAnimation { target: fieldShakeWrap; property: "shakeOffset"; to: shakeAnim.amp * 0.7; duration: 50; easing.type: Easing.InOutSine }
            NumberAnimation { target: fieldShakeWrap; property: "shakeOffset"; to: -shakeAnim.amp * 0.35; duration: 48; easing.type: Easing.InOutSine }
            NumberAnimation { target: fieldShakeWrap; property: "shakeOffset"; to: 0; duration: 48; easing.type: Easing.OutCubic }
        }

        // Subtle elevation shadow + 600ms checking pulse
        MultiEffect {
            id: fieldGlow
            source: fieldBox
            anchors.fill: fieldBox
            visible: root.theme.isPurple
            shadowEnabled: true
            shadowColor: root.errorText !== "" ? root.theme.error : Qt.rgba(0, 0, 0, 0.32)
            shadowBlur: 0.45
            shadowHorizontalOffset: 0
            shadowVerticalOffset: 4
            opacity: root.checking ? 0.95 : 0.78

            SequentialAnimation on opacity {
                running: root.checking && root.theme.isPurple
                loops: Animation.Infinite
                NumberAnimation { to: 0.28; duration: 300; easing.type: Easing.InOutSine }
                NumberAnimation { to: 1.0; duration: 300; easing.type: Easing.InOutSine }
            }
        }

        Rectangle {
            id: fieldBox
            anchors.fill: parent
            radius: Math.max(6, root.theme.px(8, root.screenH))
            color: root.theme.inputBg
            border.width: 1
            border.color: {
                if (root.errorText !== "") return root.theme.error;
                if (root.checking) return root.theme.accentBright;
                if (hiddenInput.text.length > 0) return root.theme.borderTyping;
                return root.theme.border;
            }

            Behavior on border.color { ColorAnimation { duration: 150 } }

            Rectangle {
                visible: hiddenInput.text.length > 0 || root.errorText !== "" || root.checking
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.leftMargin: 6
                anchors.rightMargin: 6
                height: 2
                radius: 1
                color: root.errorText !== "" ? root.theme.error : root.theme.accent
            }

            SequentialAnimation on opacity {
                running: root.checking && root.theme.isBlue
                loops: Animation.Infinite
                NumberAnimation { to: 0.68; duration: 300; easing.type: Easing.InOutSine }
                NumberAnimation { to: 1.0; duration: 300; easing.type: Easing.InOutSine }
            }

            // Full-box TextInput (transparent native glyphs; custom animated dots render on top)
            TextInput {
                id: hiddenInput
                anchors.fill: parent
                anchors.leftMargin: Math.round(root.boxH * 0.9)
                anchors.rightMargin: Math.round(root.boxH * 1.1)
                focus: true
                enabled: root.isPrimary && !root.checking && root.cooldownSeconds <= 0
                echoMode: TextInput.Password
                color: root.theme.transparent
                selectionColor: root.theme.transparent
                selectedTextColor: root.theme.transparent
                cursorVisible: false
                cursorDelegate: Item {}
                inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                onTextChanged: {
                    if (text.length > 0) {
                        autoClearTimer.restart();
                        root.inputTyped();
                    } else {
                        autoClearTimer.stop();
                        root.revealPassword = false;
                        revealResetTimer.stop();
                    }
                }
                onAccepted: {
                    if (text.length > 0 && !root.checking && root.cooldownSeconds <= 0) {
                        autoClearTimer.stop();
                        root.revealPassword = false;
                        revealResetTimer.stop();
                        root.submitted(text);
                    }
                }
                Keys.onPressed: event => {
                    root.capsCheckRequested();
                    if ((event.modifiers & Qt.ControlModifier) && (event.key === Qt.Key_U || event.key === Qt.Key_W || event.key === Qt.Key_Backspace)) {
                        text = "";
                        event.accepted = true;
                    }
                }
                Keys.onEscapePressed: event => {
                    if (text.length > 0) {
                        text = "";
                    } else if (root.previewMode) {
                        root.previewEscape();
                    } else {
                        root.dpmsSleepRequested();
                    }
                    event.accepted = true;
                }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.IBeamCursor
                onClicked: hiddenInput.forceActiveFocus()
            }

            // Left lock icon
            Text {
                id: lockIcon
                text: "󰌾"
                color: root.errorText !== "" ? root.theme.error : (hiddenInput.text.length > 0 ? root.theme.accentBright : root.theme.textDim)
                font.family: root.theme.fontMono
                font.pixelSize: Math.max(14, Math.round(root.boxH * 0.36))
                anchors.left: parent.left
                anchors.leftMargin: Math.round(root.boxH * 0.38)
                anchors.verticalCenter: parent.verticalCenter

                Behavior on color { ColorAnimation { duration: 150 } }
            }

            // Placeholder ("Enter password" or cooldown feedback)
            Text {
                visible: hiddenInput.text.length === 0 && !root.checking
                text: root.cooldownSeconds > 0 ? ("Wait " + root.cooldownSeconds + "s before retry") : "Enter password"
                color: root.cooldownSeconds > 0 ? root.theme.warning : root.theme.textMuted
                font.family: root.theme.fontSans
                font.pixelSize: Math.max(13, Math.round(root.boxH * 0.30))
                anchors.centerIn: parent
            }

            // Checking feedback label
            Text {
                visible: root.checking
                text: "Verifying..."
                color: root.theme.textDim
                font.family: root.theme.fontSans
                font.pixelSize: Math.max(13, Math.round(root.boxH * 0.28))
                anchors.centerIn: parent
            }

            // Animated dot-per-character display (hidden while temporarily revealed)
            Row {
                id: dotsRow
                visible: hiddenInput.text.length > 0 && !root.checking && !root.revealPassword
                anchors.centerIn: parent
                spacing: Math.max(6, Math.round(root.boxH * 0.16))

                Repeater {
                    model: Math.min(hiddenInput.text.length, root.maxVisibleDots)
                    delegate: Rectangle {
                        id: dot
                        width: Math.max(7, Math.round(root.boxH * 0.17))
                        height: width
                        radius: width / 2
                        color: root.theme.text
                        scale: 0.2
                        Component.onCompleted: popIn.start()
                        NumberAnimation {
                            id: popIn
                            target: dot
                            property: "scale"
                            from: 0.2
                            to: 1.0
                            duration: 130
                            easing.type: Easing.OutBack
                        }
                    }
                }
            }

            // Optional 4s temporary plaintext peek
            Text {
                visible: hiddenInput.text.length > 0 && !root.checking && root.revealPassword
                text: hiddenInput.text
                color: root.theme.text
                font.family: root.theme.fontMono
                font.pixelSize: Math.max(12, Math.round(root.boxH * 0.30))
                elide: Text.ElideLeft
                width: Math.max(80, parent.width - Math.round(root.boxH * 2.1))
                horizontalAlignment: Text.AlignHCenter
                anchors.centerIn: parent
            }

            // Right-side Show/Hide Eye button
            Item {
                visible: hiddenInput.text.length > 0 && !root.checking
                width: Math.round(root.boxH * 0.72)
                height: width
                anchors.right: parent.right
                anchors.rightMargin: Math.round(root.boxH * 0.22)
                anchors.verticalCenter: parent.verticalCenter

                Text {
                    anchors.centerIn: parent
                    text: root.revealPassword ? "󰈉" : "󰈈"
                    color: eyeMa.containsMouse || root.revealPassword ? root.theme.accentBright : root.theme.textDim
                    font.family: root.theme.fontMono
                    font.pixelSize: Math.max(13, Math.round(root.boxH * 0.34))
                }

                MouseArea {
                    id: eyeMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.toggleReveal()
                }
            }
        }
    }

    // Status lines under the password field
    Column {
        anchors.top: fieldShakeWrap.bottom
        anchors.topMargin: root.theme.grid(1.25, root.screenH)
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: root.theme.grid(0.75, root.screenH)

        Text {
            id: errLabel
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.errorText
            color: root.theme.error
            font.family: root.theme.fontSans
            font.pixelSize: Math.max(12, Math.round(root.screenH * 0.0145))
            font.weight: Font.Medium
            opacity: root.errorText !== "" ? 1.0 : 0.0
            visible: opacity > 0.01
            Behavior on opacity { NumberAnimation { duration: 180 } }
        }

        Row {
            id: capsRow
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: root.theme.grid(0.75, root.screenH)
            visible: root.capsLockOn
            Text {
                text: "󰪛"
                color: root.theme.warning
                font.family: root.theme.fontMono
                font.pixelSize: Math.max(12, Math.round(root.screenH * 0.015))
                anchors.verticalCenter: parent.verticalCenter
            }
            Text {
                text: "Caps Lock is on"
                color: root.theme.warning
                font.family: root.theme.fontSans
                font.pixelSize: Math.max(12, Math.round(root.screenH * 0.014))
                font.weight: Font.Medium
                anchors.verticalCenter: parent.verticalCenter
            }
        }

        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: root.theme.grid(0.75, root.screenH)
            visible: (root.fingerprintEnrolled || root.u2fActive || root.authHintText !== "") && root.errorText === ""
            opacity: 0.72
            Text {
                text: root.u2fActive ? "󰌋" : (root.fingerprintEnrolled ? "󰈷" : "󰒃")
                color: root.theme.accentBright
                font.family: root.theme.fontMono
                font.pixelSize: Math.max(13, Math.round(root.screenH * 0.016))
                anchors.verticalCenter: parent.verticalCenter
            }
            Text {
                text: {
                    if (root.authHintText !== "") return root.authHintText;
                    const parts = [];
                    if (root.fingerprintEnrolled) parts.push(root.fprintStatus !== "" ? root.fprintStatus : "Touch sensor or enter password");
                    if (root.u2fActive) parts.push(root.u2fStatus !== "" ? root.u2fStatus : "Security key ready");
                    return parts.join(" · ");
                }
                color: (root.fprintStatus.indexOf("mismatch") >= 0 || root.u2fStatus.indexOf("removed") >= 0) ? root.theme.warning : root.theme.text
                font.family: root.theme.fontSans
                font.pixelSize: Math.max(12, Math.round(root.screenH * 0.014))
                anchors.verticalCenter: parent.verticalCenter
            }
        }
    }
}
