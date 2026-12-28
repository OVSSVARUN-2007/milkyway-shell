// shell.qml — Modern GNOME/macOS-style Milkyway Shell Settings Application.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

ShellRoot {
    id: root

    readonly property string settingsDir: Quickshell.env("MILKYWAY_SETTINGS_DIR") || (Quickshell.env("HOME") + "/.config/settings")
    property string activeTab: Quickshell.env("MILKYWAY_SETTINGS_TAB") || "wallpapers"
    property var st: ({})
    property bool loaded: false
    property bool busy: false
    property string statusToast: ""
    property string keybindFilter: ""
    property string wpFilter: ""
    property bool wpFavOnly: false
    property string navFilter: ""
    property string newCustomTabKind: "apps"
    property string newCustomTabIcon: "󰀻"

    readonly property var navItems: [
        { id: "wallpapers",   label: "Wallpapers",      sub: "Gallery, favorites & adaptive wallpaper accent",       icon: "󰸉", keywords: "wallpaper image gallery background day night favorite" },
        { id: "appearance",   label: "Appearance",      sub: "Auto/Light/Dark, Liquid Glass, palettes & Waybar",    icon: "󰏘", keywords: "palette color accent bar height top bottom border radius light dark clear tinted glass" },
        { id: "general",      label: "General & HUD",   sub: "Clock, weather, calendar holidays, dock & toasts",      icon: "󰒓", keywords: "clock 24h weather celsius fahrenheit city pomodoro calendar telugu country dock otp" },
        { id: "launcher",     label: "Launcher Tabs",   sub: "Add, remove & create custom window manager tabs",     icon: "󰓩", keywords: "launcher tabs custom exam hide code all ai apps files clip emoji windows notes" },
        { id: "intelligence", label: "Intelligence",    sub: "DSA Code Engine, SymPy Math plots & AI providers",    icon: "󰚩", keywords: "ai gemini claude openai ollama code c++ python java math plot ocr contextual" },
        { id: "lock",         label: "Lock & Idle",     sub: "Quickshell/Hyprlock, blur, avatar, idle & PAM auth",  icon: "󰌾", keywords: "lockscreen avatar idle inhibit dpms blur greeting fingerprint fido2" },
        { id: "privacy",      label: "Privacy & Calls", sub: "Camera & mic sensor guard, redaction & call audio",    icon: "󰒃", keywords: "privacy camera mic screen share redact audio bluetooth meeting" },
        { id: "keybinds",     label: "Keybinds",        sub: "Active Hyprland shortcuts with instant clipboard copy", icon: "󰌌", keywords: "shortcut keybind super ctrl alt hyprland" },
        { id: "extensions",   label: "Extensions",      sub: "Manifest-validated plugins & isolated IPC scopes",    icon: "󰏖", keywords: "extension plugin manifest permissions" },
        { id: "system",       label: "System",          sub: "Snapshots, daemon health, recovery, doctor & updates",icon: "󰍛", keywords: "snapshot backup restore systemd service doctor update restart recovery health" }
    ]

    Theme { id: theme }

    Process {
        id: backendProc
        stdout: StdioCollector {
            onStreamFinished: {
                root.busy = false;
                const txt = text ? text.trim() : "";
                if (!txt) return;
                try {
                    root.st = JSON.parse(txt);
                    root.loaded = true;
                } catch (e) {
                    console.log("Settings JSON parse error:", e);
                }
            }
        }
    }

    function runAction(args, toastMsg) {
        if (toastMsg) {
            statusToast = toastMsg;
            toastTimer.restart();
        }
        busy = true;
        backendProc.command = ["python3", "-B", settingsDir + "/settings-backend.py"].concat(args);
        backendProc.running = true;
    }

    function reloadState() { runAction(["--dump"], ""); }

    function cfgGet(section, key, fallbackVal) {
        if (!st || !st.cfg || !st.cfg[section]) return fallbackVal;
        const v = st.cfg[section][key];
        return (v !== undefined && v !== null) ? v : fallbackVal;
    }

    function lockGet(key, fallbackVal) {
        if (!st || !st.lock) return fallbackVal;
        const v = st.lock[key];
        return (v !== undefined && v !== null) ? v : fallbackVal;
    }

    function activeNavMeta() {
        for (let i = 0; i < navItems.length; i++) {
            if (navItems[i].id === activeTab) return navItems[i];
        }
        return navItems[0];
    }

    Timer { id: toastTimer; interval: 2600; onTriggered: root.statusToast = "" }

    IpcHandler {
        target: "settings"
        function setTab(tabName: string): void {
            root.activeTab = tabName || "wallpapers";
            root.reloadState();
        }
        function reload(): void { root.reloadState(); }
    }

    Component.onCompleted: reloadState()

    // =========================================================================
    // Reusable Adwaita / Modern Control Center Primitives
    // =========================================================================
    component SectionHeader: Text {
        color: theme.textMuted
        font.family: theme.fontUI
        font.pixelSize: 11
        font.bold: true
        font.letterSpacing: 0.7
        Layout.topMargin: 10
        Layout.bottomMargin: 2
    }

    component GroupedCard: Rectangle {
        id: gcard
        default property alias rows: gcol.data
        Layout.fillWidth: true
        implicitHeight: gcol.implicitHeight
        radius: theme.cardRadiusPx
        color: theme.cardBg
        border.width: 1
        border.color: theme.borderSubtle
        clip: true

        ColumnLayout {
            id: gcol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            spacing: 0
        }
    }

    component RowDivider: Rectangle {
        Layout.fillWidth: true
        Layout.leftMargin: 16
        Layout.rightMargin: 16
        height: 1
        color: theme.divider
    }

    component PillButton: Rectangle {
        id: pbtn
        property string label: ""
        property bool active: false
        property bool primaryStyle: false
        signal clicked()

        implicitHeight: 32
        implicitWidth: Math.max(40, lbl.implicitWidth + 22)
        radius: theme.pillRadiusPx
        color: active ? theme.accent
             : primaryStyle ? theme.accentSoft
             : pMa.containsMouse ? theme.cardHover : theme.controlBg
        border.width: 1
        border.color: active ? theme.borderActive
                    : primaryStyle ? Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.45)
                    : theme.borderSubtle
        Behavior on color { ColorAnimation { duration: theme.animMs } }

        Text {
            id: lbl
            anchors.centerIn: parent
            text: pbtn.label
            color: pbtn.active ? theme.onAccent : (pbtn.primaryStyle ? theme.accent : theme.textPrimary)
            font.family: theme.fontBody
            font.pixelSize: 12
            font.bold: pbtn.active || pbtn.primaryStyle
        }

        MouseArea {
            id: pMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: pbtn.clicked()
        }
    }

    component SettingRow: Item {
        id: srow
        property string title: ""
        property string subtitle: ""
        default property alias control: ctrlSlot.data

        Layout.fillWidth: true
        implicitHeight: Math.max(subtitle !== "" ? 60 : 50, rowInner.implicitHeight + 18)

        RowLayout {
            id: rowInner
            anchors.fill: parent
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            spacing: 16

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Text {
                    text: srow.title
                    color: theme.textPrimary
                    font.family: theme.fontBody
                    font.pixelSize: 13
                    font.bold: true
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
                Text {
                    visible: srow.subtitle !== ""
                    text: srow.subtitle
                    color: theme.textMuted
                    font.family: theme.fontBody
                    font.pixelSize: 11
                    wrapMode: Text.WordWrap
                    Layout.fillWidth: true
                }
            }

            RowLayout {
                id: ctrlSlot
                Layout.alignment: Qt.AlignVCenter | Qt.AlignRight
                spacing: 6
            }
        }
    }

    component SwitchRow: Rectangle {
        id: swrow
        property string title: ""
        property string subtitle: ""
        property bool checked: false
        signal toggled()

        Layout.fillWidth: true
        implicitHeight: subtitle !== "" ? 60 : 50
        color: swMa.containsMouse ? Qt.rgba(theme.textPrimary.r, theme.textPrimary.g, theme.textPrimary.b, 0.03) : "transparent"

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            spacing: 16

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Text {
                    text: swrow.title
                    color: theme.textPrimary
                    font.family: theme.fontBody
                    font.pixelSize: 13
                    font.bold: true
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
                Text {
                    visible: swrow.subtitle !== ""
                    text: swrow.subtitle
                    color: theme.textMuted
                    font.family: theme.fontBody
                    font.pixelSize: 11
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
            }

            Rectangle {
                width: 44
                height: 24
                radius: 12
                color: swrow.checked ? theme.accent : Qt.rgba(theme.textPrimary.r, theme.textPrimary.g, theme.textPrimary.b, 0.16)
                Behavior on color { ColorAnimation { duration: 140 } }

                Rectangle {
                    width: 18
                    height: 18
                    radius: 9
                    y: 3
                    x: swrow.checked ? 23 : 3
                    color: swrow.checked ? theme.onAccent : theme.textPrimary
                    Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                }
            }
        }

        MouseArea {
            id: swMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: swrow.toggled()
        }
    }

    // =========================================================================
    // Main Window
    // =========================================================================
    FloatingWindow {
        id: win
        title: "Milkyway Settings"
        implicitWidth: 1060
        implicitHeight: 710
        minimumSize: Qt.size(840, 560)
        color: theme.bgSolid
        visible: true

        onVisibleChanged: { if (!visible) Qt.quit(); }

        Item {
            anchors.fill: parent
            focus: true
            Keys.onEscapePressed: Qt.quit()

            RowLayout {
                anchors.fill: parent
                spacing: 0

                // -------------------------------------------------------------
                // LEFT NAVIGATION SIDEBAR
                // -------------------------------------------------------------
                Rectangle {
                    Layout.fillHeight: true
                    Layout.preferredWidth: 248
                    color: theme.sidebarBg

                    Rectangle {
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        width: 1
                        color: theme.divider
                    }

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 14
                        spacing: 8

                        // Brand Header
                        RowLayout {
                            Layout.fillWidth: true
                            Layout.bottomMargin: 4
                            spacing: 10

                            Item {
                                width: 40; height: 40
                                Image {
                                    id: mwLogoImg
                                    anchors.fill: parent
                                    source: "file://" + ((root.st && root.st.repo_dir) ? (root.st.repo_dir + "/assets/icons/milkyway-settings.svg") : (root.settingsDir + "/../assets/icons/milkyway-settings.svg"))
                                    sourceSize: Qt.size(80, 80)
                                    fillMode: Image.PreserveAspectFit
                                    smooth: true
                                    asynchronous: true
                                }
                                Rectangle {
                                    anchors.fill: parent
                                    radius: 10
                                    visible: mwLogoImg.status !== Image.Ready
                                    color: theme.accentSoft
                                    border.width: 1
                                    border.color: theme.borderActive
                                    Text {
                                        anchors.centerIn: parent
                                        text: "✦"
                                        color: theme.accent
                                        font.family: theme.fontUI
                                        font.pixelSize: 18
                                    }
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1
                                Text {
                                    text: "Milkyway"
                                    color: theme.textPrimary
                                    font.family: theme.fontBody
                                    font.pixelSize: 15
                                    font.bold: true
                                }
                                Text {
                                    text: "Settings · v" + (root.st.version || "8.0.0")
                                    color: theme.textMuted
                                    font.family: theme.fontUI
                                    font.pixelSize: 11
                                }
                            }
                        }

                        // Sidebar Filter Input
                        Rectangle {
                            Layout.fillWidth: true
                            height: 36
                            radius: theme.subRadiusPx
                            color: theme.controlBg
                            border.width: 1
                            border.color: navSearchInput.activeFocus ? theme.borderActive : theme.borderSubtle

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10; anchors.rightMargin: 8
                                spacing: 6
                                Text { text: "󰍉"; color: theme.textMuted; font.family: theme.fontUI; font.pixelSize: 13 }
                                TextInput {
                                    id: navSearchInput
                                    Layout.fillWidth: true
                                    color: theme.textPrimary
                                    font.family: theme.fontBody
                                    font.pixelSize: 12
                                    onTextChanged: root.navFilter = text.toLowerCase().trim()
                                    Text {
                                        visible: navSearchInput.text === ""
                                        text: "Jump to section..."
                                        color: theme.textMuted
                                        font.family: theme.fontBody
                                        font.pixelSize: 12
                                    }
                                }
                            }
                        }

                        // Nav Tabs
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 3
                            Repeater {
                                model: root.navItems.filter(it =>
                                    root.navFilter === ""
                                    || it.label.toLowerCase().indexOf(root.navFilter) >= 0
                                    || it.keywords.indexOf(root.navFilter) >= 0
                                )
                                delegate: Rectangle {
                                    id: navBtn
                                    required property var modelData
                                    readonly property bool isSel: root.activeTab === modelData.id
                                    Layout.fillWidth: true
                                    height: 40
                                    radius: 9
                                    color: isSel ? theme.accentSoft
                                         : navMa.containsMouse ? theme.controlBg : "transparent"

                                    Rectangle {
                                        visible: navBtn.isSel
                                        anchors.left: parent.left
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 3; height: 18; radius: 2
                                        color: theme.accent
                                    }

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 12; anchors.rightMargin: 10
                                        spacing: 10
                                        Text {
                                            text: navBtn.modelData.icon
                                            color: navBtn.isSel ? theme.accent : theme.textMuted
                                            font.family: theme.fontUI
                                            font.pixelSize: 15
                                        }
                                        Text {
                                            text: navBtn.modelData.label
                                            color: navBtn.isSel ? theme.textPrimary : theme.textSecondary
                                            font.family: theme.fontBody
                                            font.pixelSize: 13
                                            font.bold: navBtn.isSel
                                            Layout.fillWidth: true
                                        }
                                    }

                                    MouseArea {
                                        id: navMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.activeTab = navBtn.modelData.id
                                    }
                                }
                            }
                        }

                        Item { Layout.fillHeight: true }

                        // Clean Footer Status Pill
                        Rectangle {
                            Layout.fillWidth: true
                            height: 48
                            radius: 10
                            color: theme.controlBg
                            border.width: 1
                            border.color: theme.borderSubtle

                            ColumnLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10; anchors.rightMargin: 10
                                anchors.topMargin: 6; anchors.bottomMargin: 6
                                spacing: 2
                                Text {
                                    text: root.st.distro ? root.st.distro.pretty : "Linux"
                                    color: theme.textPrimary
                                    font.family: theme.fontUI
                                    font.pixelSize: 11
                                    font.bold: true
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }
                                Text {
                                    text: (root.st.theme || "minimal-flat") + " · " + (root.st.palette || "catppuccin")
                                    color: theme.textMuted
                                    font.family: theme.fontUI
                                    font.pixelSize: 10
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }
                            }
                        }
                    }
                }

                // -------------------------------------------------------------
                // RIGHT CONTENT AREA
                // -------------------------------------------------------------
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 0

                    // Top Bar
                    Rectangle {
                        Layout.fillWidth: true
                        height: 62
                        color: "transparent"

                        Rectangle {
                            anchors.bottom: parent.bottom; anchors.left: parent.left; anchors.right: parent.right
                            height: 1; color: theme.divider
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 24; anchors.rightMargin: 24
                            spacing: 12

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1
                                Text {
                                    text: root.activeNavMeta().label
                                    color: theme.textPrimary
                                    font.family: theme.fontBody
                                    font.pixelSize: 17
                                    font.bold: true
                                }
                                Text {
                                    text: root.activeNavMeta().sub
                                    color: theme.textMuted
                                    font.family: theme.fontBody
                                    font.pixelSize: 11
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }
                            }

                            Rectangle {
                                visible: root.statusToast !== "" || root.busy
                                height: 28
                                implicitWidth: toastText.implicitWidth + 20
                                radius: 8
                                color: theme.accentSoft
                                border.width: 1
                                border.color: theme.borderActive
                                Text {
                                    id: toastText
                                    anchors.centerIn: parent
                                    text: root.busy ? "Applying..." : root.statusToast
                                    color: theme.accent
                                    font.family: theme.fontUI
                                    font.pixelSize: 11
                                }
                            }

                            PillButton {
                                label: "󰑓"
                                onClicked: root.reloadState()
                            }
                            PillButton {
                                label: "✕"
                                onClicked: Qt.quit()
                            }
                        }
                    }

                    // Smooth Centered Scrollable Page Body
                    Flickable {
                        id: mainFlick
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        contentWidth: width
                        contentHeight: pageHost.implicitHeight + 40
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds

                        ColumnLayout {
                            id: pageHost
                            y: 18
                            width: Math.min(760, mainFlick.width - 48)
                            anchors.horizontalCenter: parent.horizontalCenter
                            spacing: 12

                            // =================================================
                            // TAB 1: WALLPAPERS
                            // =================================================
                            ColumnLayout {
                                visible: root.activeTab === "wallpapers"
                                Layout.fillWidth: true
                                spacing: 12

                                // Active Wallpaper Hero Card
                                GroupedCard {
                                    Item {
                                        Layout.fillWidth: true
                                        implicitHeight: 116
                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.margins: 14
                                            spacing: 16

                                            Rectangle {
                                                width: 164; height: 90
                                                radius: 10; clip: true
                                                color: theme.sidebarBg
                                                border.width: 1; border.color: theme.borderSubtle
                                                Image {
                                                    anchors.fill: parent
                                                    source: root.st.wallpaper_path ? ("file://" + root.st.wallpaper_path) : ""
                                                    fillMode: Image.PreserveAspectCrop
                                                    asynchronous: true
                                                    sourceSize.width: 360; sourceSize.height: 200
                                                }
                                            }

                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: 3
                                                Text {
                                                    text: "CURRENT WALLPAPER"
                                                    color: theme.accent
                                                    font.family: theme.fontUI
                                                    font.pixelSize: 10
                                                    font.bold: true
                                                }
                                                Text {
                                                    text: (root.st.wallpaper_path || "").split("/").pop() || "milkyway-default.jpg"
                                                    color: theme.textPrimary
                                                    font.family: theme.fontBody
                                                    font.pixelSize: 14
                                                    font.bold: true
                                                    elide: Text.ElideRight
                                                    Layout.fillWidth: true
                                                }
                                                Text {
                                                    text: root.st.wallpaper_path || ""
                                                    color: theme.textMuted
                                                    font.family: theme.fontUI
                                                    font.pixelSize: 10
                                                    elide: Text.ElideMiddle
                                                    Layout.fillWidth: true
                                                }
                                            }

                                            ColumnLayout {
                                                spacing: 6
                                                PillButton {
                                                    label: "󰉋 Browse Image..."
                                                    primaryStyle: true
                                                    onClicked: root.runAction(["--browse-wallpaper"], "Choosing custom wallpaper...")
                                                }
                                                PillButton {
                                                    label: "󰖙 Apply Day/Night"
                                                    onClicked: root.runAction(["--run-daynight"], "Applied adaptive day/night mode")
                                                }
                                            }
                                        }
                                    }
                                    RowDivider {}
                                    SwitchRow {
                                        title: "Match Accent Colors to Wallpaper"
                                        subtitle: "Automatically updates Waybar, Popups, and Lockscreen accents when wallpaper changes"
                                        checked: Boolean(root.st.wallpaper_mode)
                                        onToggled: root.runAction(["--toggle-wallpaper-mode"], "Toggled wallpaper color sync")
                                    }
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8
                                    Rectangle {
                                        Layout.fillWidth: true
                                        height: 36; radius: theme.subRadiusPx
                                        color: theme.cardBg
                                        border.width: 1
                                        border.color: wpSearchInput.activeFocus ? theme.borderActive : theme.borderSubtle
                                        RowLayout {
                                            anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10; spacing: 6
                                            Text { text: "󰍉"; color: theme.textMuted; font.family: theme.fontUI; font.pixelSize: 13 }
                                            TextInput {
                                                id: wpSearchInput
                                                Layout.fillWidth: true
                                                color: theme.textPrimary
                                                font.family: theme.fontBody; font.pixelSize: 12
                                                onTextChanged: root.wpFilter = text.toLowerCase().trim()
                                                Text {
                                                    visible: wpSearchInput.text === ""
                                                    text: "Search wallpapers..."
                                                    color: theme.textMuted; font.family: theme.fontBody; font.pixelSize: 12
                                                }
                                            }
                                        }
                                    }
                                    PillButton {
                                        label: root.wpFavOnly ? "★ Favorites Only" : "☆ Favorites"
                                        active: root.wpFavOnly
                                        onClicked: root.wpFavOnly = !root.wpFavOnly
                                    }
                                }

                                Flow {
                                    Layout.fillWidth: true
                                    spacing: 12
                                    Repeater {
                                        model: (root.st.wallpapers || []).filter(w => {
                                            const favs = root.st.wallpaper_favorites || [];
                                            if (root.wpFavOnly && favs.indexOf(w.path) < 0) return false;
                                            if (root.wpFilter !== "" && w.label.toLowerCase().indexOf(root.wpFilter) < 0 && w.name.toLowerCase().indexOf(root.wpFilter) < 0) return false;
                                            return true;
                                        })
                                        delegate: Rectangle {
                                            id: wpCard
                                            required property var modelData
                                            readonly property bool isCurrent: (root.st.wallpaper_path || "") === modelData.path
                                            readonly property bool isFav: (root.st.wallpaper_favorites || []).indexOf(modelData.path) >= 0
                                            readonly property int cols: Math.max(2, Math.floor((pageHost.width + 12) / 238))

                                            width: Math.floor((pageHost.width - (cols - 1) * 12) / cols)
                                            height: 152
                                            radius: theme.cardRadiusPx
                                            color: isCurrent ? theme.accentSoft : (wpMa.containsMouse ? theme.cardHover : theme.cardBg)
                                            border.width: isCurrent ? 2 : 1
                                            border.color: isCurrent ? theme.borderActive : theme.borderSubtle

                                            ColumnLayout {
                                                anchors.fill: parent; anchors.margins: 6; spacing: 6
                                                Rectangle {
                                                    Layout.fillWidth: true; Layout.fillHeight: true
                                                    radius: 8; clip: true; color: theme.sidebarBg
                                                    Image {
                                                        anchors.fill: parent
                                                        source: "file://" + wpCard.modelData.path
                                                        fillMode: Image.PreserveAspectCrop
                                                        asynchronous: true
                                                        sourceSize.width: 480; sourceSize.height: 270
                                                    }
                                                    Rectangle {
                                                        visible: wpCard.isCurrent
                                                        anchors.top: parent.top; anchors.right: parent.right; anchors.margins: 6
                                                        width: activeLbl.implicitWidth + 14; height: 20; radius: 6
                                                        color: theme.accent
                                                        Text {
                                                            id: activeLbl
                                                            anchors.centerIn: parent; text: "󰄬 Active"
                                                            color: theme.onAccent; font.family: theme.fontUI; font.pixelSize: 10; font.bold: true
                                                        }
                                                    }
                                                }
                                                Text {
                                                    text: wpCard.modelData.label
                                                    color: wpCard.isCurrent ? theme.accent : theme.textPrimary
                                                    font.family: theme.fontBody; font.pixelSize: 12; font.bold: wpCard.isCurrent
                                                    elide: Text.ElideRight; Layout.fillWidth: true
                                                    Layout.leftMargin: 4; Layout.rightMargin: 28
                                                }
                                            }
                                            MouseArea {
                                                id: wpMa
                                                anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                onClicked: root.runAction(["--apply-wallpaper", wpCard.modelData.path], "Applied " + wpCard.modelData.label)
                                            }
                                            Rectangle {
                                                anchors.bottom: parent.bottom; anchors.right: parent.right; anchors.margins: 6
                                                width: 24; height: 22; radius: 6
                                                color: wpCard.isFav ? theme.accent : Qt.rgba(0, 0, 0, 0.55)
                                                z: 2
                                                Text { anchors.centerIn: parent; text: wpCard.isFav ? "★" : "☆"; color: wpCard.isFav ? theme.onAccent : "#f3f4ff"; font.pixelSize: 12 }
                                                MouseArea {
                                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                                    onClicked: root.runAction(["--fav-wallpaper", wpCard.modelData.path], wpCard.isFav ? "Removed favorite" : "Pinned favorite wallpaper")
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            // =================================================
                            // TAB 2: APPEARANCE (Streamlined to Current Style + Palettes)
                            // =================================================
                            ColumnLayout {
                                visible: root.activeTab === "appearance"
                                Layout.fillWidth: true
                                spacing: 12

                                // macOS-Inspired Appearance Mode & Surface Cards (Auto/Light/Dark + Minimal/Clear/Tinted)
                                GroupedCard {
                                    SettingRow {
                                        title: "Appearance Mode"
                                        subtitle: "Unified dark, light, or sunrise/sunset automatic mode"
                                        Repeater {
                                            model: [
                                                { label: "Auto", val: "auto" },
                                                { label: "Light", val: "light" },
                                                { label: "Dark", val: "dark" }
                                            ]
                                            delegate: PillButton {
                                                required property var modelData
                                                label: modelData.label
                                                active: String(root.cfgGet("appearance", "color_scheme", "dark")) === modelData.val
                                                onClicked: root.runAction(["--studio-set", "color_scheme", JSON.stringify(modelData.val)], "Appearance -> " + modelData.label)
                                            }
                                        }
                                    }
                                    RowDivider {}
                                    SettingRow {
                                        title: "Surface Style (Liquid Glass / Minimal)"
                                        subtitle: "Choose opaque matte Minimal (default) or translucent Clear / Tinted glass"
                                        Repeater {
                                            model: [
                                                { label: "Minimal", val: "minimal" },
                                                { label: "Clear", val: "clear" },
                                                { label: "Tinted", val: "tinted" }
                                            ]
                                            delegate: PillButton {
                                                required property var modelData
                                                label: modelData.label
                                                active: String(root.cfgGet("appearance", "glass_variant", "minimal")) === modelData.val
                                                onClicked: root.runAction(["--studio-set", "glass_variant", JSON.stringify(modelData.val)], "Surface -> " + modelData.label)
                                            }
                                        }
                                    }
                                    RowDivider {}
                                    SettingRow {
                                        title: "Popover Engine"
                                        subtitle: "Quickshell Qt6 Control Center (default) or legacy Eww widgets"
                                        Repeater {
                                            model: [
                                                { label: "Quickshell", val: "quickshell" },
                                                { label: "Eww", val: "eww" }
                                            ]
                                            delegate: PillButton {
                                                required property var modelData
                                                label: modelData.label
                                                active: String(root.cfgGet("ui", "popup_backend", "quickshell")) === modelData.val
                                                onClicked: root.runAction(["--set", "ui.popup_backend", JSON.stringify(modelData.val)], "Popups -> " + modelData.label)
                                            }
                                        }
                                    }
                                    RowDivider {}
                                    SwitchRow {
                                        title: "Reduced Motion"
                                        subtitle: "Disable transition animations across Waybar, Control Center & Launcher"
                                        checked: Boolean(root.cfgGet("appearance", "reduced_motion", false))
                                        onToggled: root.runAction(["--toggle", "appearance.reduced_motion"], "Toggled Reduced Motion")
                                    }
                                    RowDivider {}
                                    SettingRow {
                                        title: "Restore Visual Defaults"
                                        subtitle: "Transactional reset of bar geometry, palette & motion back to v8 defaults"
                                        PillButton {
                                            label: "Reset Defaults"
                                            onClicked: root.runAction(["--studio-reset"], "Reset appearance defaults")
                                        }
                                    }
                                    RowDivider {}
                                    SwitchRow {
                                        title: "Adaptive Day / Night Switching"
                                        subtitle: "Adjusts palette brightness automatically around local sunrise & sunset"
                                        checked: Boolean(root.cfgGet("appearance", "adaptive_day_night", false))
                                        onToggled: root.runAction(["--toggle", "appearance.adaptive_day_night"], "Toggled Adaptive Day/Night")
                                    }
                                }

                                SectionHeader { text: "COLOR PALETTE" }
                                Flow {
                                    Layout.fillWidth: true
                                    spacing: 10
                                    Repeater {
                                        model: root.st.palettes || []
                                        delegate: Rectangle {
                                            id: palCard
                                            required property var modelData
                                            readonly property bool isSel: root.st.palette === modelData.id && !root.st.wallpaper_mode
                                            readonly property int cols: Math.max(3, Math.floor((pageHost.width + 10) / 172))
                                            width: Math.floor((pageHost.width - (cols - 1) * 10) / cols)
                                            height: 46
                                            radius: 10
                                            color: isSel ? theme.accentSoft : (palMa.containsMouse ? theme.cardHover : theme.cardBg)
                                            border.width: isSel ? 2 : 1
                                            border.color: isSel ? theme.borderActive : theme.borderSubtle

                                            RowLayout {
                                                anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10; spacing: 8
                                                Rectangle {
                                                    width: 18; height: 18; radius: 9
                                                    color: Qt.color(palCard.modelData.accent)
                                                    border.width: 2; border.color: Qt.color(palCard.modelData.bg)
                                                }
                                                Text {
                                                    text: palCard.modelData.label
                                                    color: palCard.isSel ? theme.accent : theme.textPrimary
                                                    font.family: theme.fontBody; font.pixelSize: 12; font.bold: palCard.isSel
                                                    Layout.fillWidth: true; elide: Text.ElideRight
                                                }
                                            }
                                            MouseArea {
                                                id: palMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                onClicked: root.runAction(["--set-palette", palCard.modelData.id], "Palette -> " + palCard.modelData.label)
                                            }
                                        }
                                    }
                                }

                                SectionHeader { text: "WAYBAR & INTERFACE TUNING" }
                                GroupedCard {
                                    SettingRow {
                                        title: "Bar Position"
                                        subtitle: "Anchors Waybar and desktop popups to top or bottom edge"
                                        Repeater {
                                            model: [{ label: "Top", val: "top" }, { label: "Bottom", val: "bottom" }]
                                            delegate: PillButton {
                                                required property var modelData
                                                label: modelData.label
                                                active: String(root.cfgGet("appearance", "bar_position", "top")) === modelData.val
                                                onClicked: root.runAction(["--studio-set", "bar_position", JSON.stringify(modelData.val)], "Bar position -> " + modelData.label)
                                            }
                                        }
                                    }
                                    RowDivider {}
                                    SettingRow {
                                        title: "Bar Height"
                                        Repeater {
                                            model: ["28", "32", "38"]
                                            delegate: PillButton {
                                                required property string modelData
                                                label: modelData + "px"
                                                active: String(root.cfgGet("appearance", "bar_height", 32)) === modelData
                                                onClicked: root.runAction(["--studio-set", "bar_height", modelData], "Bar height -> " + modelData + "px")
                                            }
                                        }
                                    }
                                    RowDivider {}
                                    SettingRow {
                                        title: "Text Scale"
                                        Repeater {
                                            model: [{ label: "0.9x", val: "0.9" }, { label: "1.0x", val: "1.0" }, { label: "1.15x", val: "1.15" }]
                                            delegate: PillButton {
                                                required property var modelData
                                                label: modelData.label
                                                active: Math.abs(parseFloat(root.cfgGet("appearance", "font_scale", 1.0)) - parseFloat(modelData.val)) < 0.02
                                                onClicked: root.runAction(["--studio-set", "font_scale", modelData.val], "Font scale -> " + modelData.label)
                                            }
                                        }
                                    }
                                    RowDivider {}
                                    SettingRow {
                                        title: "Card Corner Radius"
                                        Repeater {
                                            model: [{ label: "Auto", val: "" }, { label: "0px", val: "0px" }, { label: "10px", val: "10px" }, { label: "16px", val: "16px" }, { label: "22px", val: "22px" }]
                                            delegate: PillButton {
                                                required property var modelData
                                                label: modelData.label
                                                active: root.cfgGet("appearance", "card_radius", "") === modelData.val
                                                onClicked: root.runAction(["--card-radius", modelData.val], "Card radius -> " + modelData.label)
                                            }
                                        }
                                    }
                                    RowDivider {}
                                    SettingRow {
                                        title: "Custom Accent Highlight"
                                        PillButton {
                                            label: "Auto"
                                            active: String(root.cfgGet("appearance", "accent_override", "")) === ""
                                            onClicked: root.runAction(["--studio-set", "accent_override", "\"\""], "Accent -> Palette Default")
                                        }
                                        Repeater {
                                            model: ["#8B7CFF", "#55C7FF", "#FF7EDB", "#54D6A0", "#FFC76A", "#FF657A", "#39FF84"]
                                            delegate: Rectangle {
                                                required property string modelData
                                                readonly property bool isCur: String(root.cfgGet("appearance", "accent_override", "")).toUpperCase() === modelData
                                                width: 24; height: 24; radius: 6
                                                color: Qt.color(modelData)
                                                border.width: isCur ? 3 : 1
                                                border.color: isCur ? theme.textPrimary : theme.borderSubtle
                                                MouseArea {
                                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                                    onClicked: root.runAction(["--studio-set", "accent_override", JSON.stringify(modelData)], "Accent -> " + modelData)
                                                }
                                            }
                                        }
                                    }
                                    RowDivider {}
                                    SwitchRow {
                                        title: "Show Waybar on Active Monitor Only"
                                        subtitle: "Hides extra bars on secondary monitors"
                                        checked: Boolean(root.cfgGet("appearance", "bar_primary_only", false))
                                        onToggled: root.runAction(["--studio-set", "bar_primary_only", root.cfgGet("appearance", "bar_primary_only", false) ? "false" : "true"], "Updated monitor scope")
                                    }
                                }

                                SectionHeader { text: "VISIBLE WAYBAR MODULES" }
                                Flow {
                                    Layout.fillWidth: true
                                    spacing: 8
                                    Repeater {
                                        model: [
                                            { id: "custom/weather", label: "Weather" },
                                            { id: "custom/updates", label: "Updates" },
                                            { id: "cpu", label: "CPU" },
                                            { id: "memory", label: "RAM" },
                                            { id: "custom/live-activity", label: "Live Activity" },
                                            { id: "idle_inhibitor", label: "Keep Awake" },
                                            { id: "tray", label: "Tray Drawer" },
                                            { id: "hyprland/window", label: "Window Title" }
                                        ]
                                        delegate: PillButton {
                                            required property var modelData
                                            readonly property var hid: root.cfgGet("appearance", "bar_hidden_modules", []) || []
                                            label: (hid.indexOf(modelData.id) >= 0 ? "✕ " : "✓ ") + modelData.label
                                            active: hid.indexOf(modelData.id) < 0
                                            onClicked: root.runAction(["--toggle-bar-module", modelData.id], "Toggled " + modelData.label)
                                        }
                                    }
                                }
                            }

                            // =================================================
                            // TAB 3: GENERAL & HUD
                            // =================================================
                            ColumnLayout {
                                visible: root.activeTab === "general"
                                Layout.fillWidth: true
                                spacing: 12

                                SectionHeader { text: "CLOCK & WEATHER" }
                                GroupedCard {
                                    SwitchRow {
                                        title: "24-Hour Clock Format"
                                        subtitle: "Applies across Waybar clock and synced lockscreen"
                                        checked: Boolean(root.cfgGet("clock", "format_24h", false))
                                        onToggled: root.runAction(["--toggle", "clock.format_24h"], "Toggled 24h clock")
                                    }
                                    RowDivider {}
                                    SwitchRow {
                                        title: "Fahrenheit Temperature Unit (°F)"
                                        subtitle: "Switch between Metric (°C) and Imperial (°F)"
                                        checked: root.cfgGet("weather", "unit", "celsius") === "fahrenheit"
                                        onToggled: root.runAction(["--toggle-weather-unit"], "Updated weather unit")
                                    }
                                    RowDivider {}
                                    SettingRow {
                                        title: "Weather City"
                                        Rectangle {
                                            implicitWidth: 220; height: 32; radius: 8
                                            color: theme.controlBg
                                            border.width: 1; border.color: cityInput.activeFocus ? theme.borderActive : theme.borderSubtle
                                            TextInput {
                                                id: cityInput
                                                anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10
                                                verticalAlignment: TextInput.AlignVCenter
                                                color: theme.textPrimary; font.family: theme.fontUI; font.pixelSize: 12
                                                text: root.cfgGet("weather", "city", "")
                                            }
                                        }
                                        PillButton {
                                            label: "Save"
                                            primaryStyle: true
                                            onClicked: root.runAction(["--set", "weather.city", JSON.stringify(cityInput.text.trim())], "Saved weather city")
                                        }
                                    }
                                }

                                SectionHeader { text: "CALENDAR & POMODORO" }
                                GroupedCard {
                                    SettingRow {
                                        title: "Holiday Region"
                                        Repeater {
                                            model: ["IN", "US", "UK", "CA", "AU", "DE", "JP", "SG"]
                                            delegate: PillButton {
                                                required property string modelData
                                                readonly property var curList: root.cfgGet("calendar", "holiday_countries", ["IN"]) || []
                                                label: modelData
                                                active: curList.indexOf(modelData) >= 0
                                                onClicked: root.runAction(["--set", "calendar.holiday_countries", JSON.stringify([modelData])], "Holidays -> " + modelData)
                                            }
                                        }
                                    }
                                    RowDivider {}
                                    SwitchRow {
                                        title: "Telugu & Regional Festivals"
                                        subtitle: "Show Ugadi, Sankranti, Vinayaka Chavithi & regional dates in Calendar"
                                        checked: Boolean(root.cfgGet("calendar", "holidays_telugu", true))
                                        onToggled: root.runAction(["--toggle", "calendar.holidays_telugu"], "Toggled Telugu festivals")
                                    }
                                    RowDivider {}
                                    SwitchRow {
                                        title: "Pomodoro Auto-DND"
                                        subtitle: "Automatically enables Do Not Disturb during focus sessions"
                                        checked: Boolean(root.cfgGet("pomodoro", "auto_dnd", false))
                                        onToggled: root.runAction(["--toggle", "pomodoro.auto_dnd"], "Toggled Pomodoro Auto-DND")
                                    }
                                    RowDivider {}
                                    SettingRow {
                                        title: "Focus Duration (minutes)"
                                        PillButton { label: "-"; onClicked: root.runAction(["--step-pomo", "focus", "-5"], "Updated Pomodoro") }
                                        Text { text: String(root.cfgGet("pomodoro", "focus_min", 25)); color: theme.accent; font.family: theme.fontUI; font.pixelSize: 13; font.bold: true; width: 28; horizontalAlignment: Text.AlignHCenter }
                                        PillButton { label: "+"; onClicked: root.runAction(["--step-pomo", "focus", "5"], "Updated Pomodoro") }
                                    }
                                }

                                SectionHeader { text: "NOTIFICATIONS, DOCK & OSD TOASTS" }
                                GroupedCard {
                                    SwitchRow { title: "Floating Bottom App Dock"; subtitle: "Shows running & pinned apps dock at screen bottom"; checked: Boolean(root.cfgGet("dock", "enabled", false)); onToggled: root.runAction(["--toggle-dock"], "Toggled Floating Dock") }
                                    RowDivider {}
                                    SwitchRow { title: "Smart OTP Code Extraction"; subtitle: "Adds 1-click Copy OTP button to verification notifications"; checked: Boolean(root.cfgGet("notifications", "extract_otp", true)); onToggled: root.runAction(["--toggle", "notifications.extract_otp"], "Toggled OTP extraction") }
                                    RowDivider {}
                                    SwitchRow { title: "Volume Change Toast"; checked: Boolean(root.cfgGet("transients", "volume", true)); onToggled: root.runAction(["--toggle", "transients.volume"], "Updated toast") }
                                    RowDivider {}
                                    SwitchRow { title: "Brightness Change Toast"; checked: Boolean(root.cfgGet("transients", "brightness", true)); onToggled: root.runAction(["--toggle", "transients.brightness"], "Updated toast") }
                                    RowDivider {}
                                    SwitchRow { title: "Charger & Notification Island Toasts"; checked: Boolean(root.cfgGet("transients", "notification", true)); onToggled: root.runAction(["--toggle", "transients.notification"], "Updated toast") }
                                }

                                SectionHeader { text: "MILKYWAY AI ASSISTANT" }
                                GroupedCard {
                                    SettingRow {
                                        title: "AI Provider"
                                        Repeater {
                                            model: ["auto", "ollama", "gemini", "claude"]
                                            delegate: PillButton {
                                                required property string modelData
                                                label: modelData
                                                active: String(root.cfgGet("ai", "provider", "auto")) === modelData
                                                onClicked: root.runAction(["--set", "ai.provider", JSON.stringify(modelData)], "AI provider -> " + modelData)
                                            }
                                        }
                                    }
                                    RowDivider {}
                                    SettingRow {
                                        title: "Local Ollama Model"
                                        Rectangle {
                                            implicitWidth: 220; height: 32; radius: 8
                                            color: theme.controlBg
                                            border.width: 1; border.color: ollamaInput.activeFocus ? theme.borderActive : theme.borderSubtle
                                            TextInput {
                                                id: ollamaInput
                                                anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10
                                                verticalAlignment: TextInput.AlignVCenter
                                                color: theme.textPrimary; font.family: theme.fontUI; font.pixelSize: 12
                                                text: String(root.cfgGet("ai", "ollama_model", "qwen2.5:7b"))
                                            }
                                        }
                                        PillButton {
                                            label: "Save"
                                            primaryStyle: true
                                            onClicked: root.runAction(["--set", "ai.ollama_model", JSON.stringify(ollamaInput.text.trim() || "qwen2.5:7b")], "Saved Ollama model")
                                        }
                                    }
                                }
                            }

                            // =================================================
                            // TAB 4: LOCK & IDLE
                            // =================================================
                            ColumnLayout {
                                visible: root.activeTab === "lock"
                                Layout.fillWidth: true
                                spacing: 12

                                RowLayout {
                                    Layout.fillWidth: true; spacing: 8
                                    PillButton { label: "󰌾 Preview Lock Screen"; primaryStyle: true; onClicked: root.runAction(["--lock-preview"], "Launching lock preview...") }
                                    PillButton { label: "󰀄 Change Avatar (~/.face)"; onClicked: root.runAction(["--lock-avatar"], "Opening avatar picker...") }
                                    PillButton { label: "↺ Reset Avatar"; onClicked: root.runAction(["--lock-avatar-reset"], "Reset avatar") }
                                }

                                SectionHeader { text: "LOCKSCREEN APPEARANCE" }
                                GroupedCard {
                                    SettingRow {
                                        title: "Lock Backend"
                                        PillButton { label: "Quickshell"; active: root.lockGet("backend", "quickshell") === "quickshell"; onClicked: root.runAction(["--lock-set", "backend", "quickshell"], "Backend -> Quickshell") }
                                        PillButton { label: "Hyprlock"; active: root.lockGet("backend", "quickshell") === "hyprlock"; onClicked: root.runAction(["--lock-set", "backend", "hyprlock"], "Backend -> Hyprlock") }
                                    }
                                    RowDivider {}
                                    SettingRow {
                                        title: "Clock Layout"
                                        PillButton { label: "Minimal"; active: root.lockGet("clock_style", "minimal") === "minimal"; onClicked: root.runAction(["--lock-set", "clock_style", "minimal"], "Clock -> Minimal") }
                                        PillButton { label: "Split"; active: root.lockGet("clock_style", "minimal") === "split"; onClicked: root.runAction(["--lock-set", "clock_style", "split"], "Clock -> Split") }
                                        PillButton { label: "Compact"; active: root.lockGet("clock_style", "minimal") === "compact"; onClicked: root.runAction(["--lock-set", "clock_style", "compact"], "Clock -> Compact") }
                                        PillButton { label: "Ring"; active: root.lockGet("clock_style", "minimal") === "ring"; onClicked: root.runAction(["--lock-set", "clock_style", "ring"], "Clock -> Ring") }
                                    }
                                    RowDivider {}
                                    SettingRow {
                                        title: "Background & Blur"
                                        PillButton { label: "Soft"; active: root.lockGet("blur_level", "balanced") === "soft"; onClicked: root.runAction(["--lock-set", "blur_level", "soft"], "Blur -> Soft") }
                                        PillButton { label: "Balanced"; active: root.lockGet("blur_level", "balanced") === "balanced"; onClicked: root.runAction(["--lock-set", "blur_level", "balanced"], "Blur -> Balanced") }
                                        PillButton { label: "Deep"; active: root.lockGet("blur_level", "balanced") === "deep"; onClicked: root.runAction(["--lock-set", "blur_level", "deep"], "Blur -> Deep") }
                                        PillButton { label: "Wallpaper"; active: root.lockGet("background", "wallpaper") === "wallpaper"; onClicked: root.runAction(["--lock-set", "background", "wallpaper"], "BG -> Wallpaper") }
                                        PillButton { label: "Shot"; active: root.lockGet("background", "wallpaper") === "screenshot"; onClicked: root.runAction(["--lock-set", "background", "screenshot"], "BG -> Blurred Shot") }
                                    }
                                }

                                SectionHeader { text: "IDLE TIMEOUTS & WIDGETS" }
                                GroupedCard {
                                    SettingRow {
                                        title: "Idle Lock Preset"
                                        PillButton { label: "Short (3m)"; active: root.lockGet("idle_preset", "balanced") === "short"; onClicked: root.runAction(["--lock-idle", "short"], "Idle -> Short") }
                                        PillButton { label: "Balanced (5m)"; active: root.lockGet("idle_preset", "balanced") === "balanced"; onClicked: root.runAction(["--lock-idle", "balanced"], "Idle -> Balanced") }
                                        PillButton { label: "Relaxed (10m)"; active: root.lockGet("idle_preset", "balanced") === "relaxed"; onClicked: root.runAction(["--lock-idle", "relaxed"], "Idle -> Relaxed") }
                                    }
                                    RowDivider {}
                                    SwitchRow { title: "Inhibit Idle on Fullscreen"; checked: Boolean(root.cfgGet("idle", "inhibit_on_fullscreen", true)); onToggled: root.runAction(["--toggle", "idle.inhibit_on_fullscreen"], "Updated idle inhibit") }
                                    RowDivider {}
                                    SwitchRow { title: "Inhibit Idle During Media Playback"; checked: Boolean(root.cfgGet("idle", "inhibit_on_media", true)); onToggled: root.runAction(["--toggle", "idle.inhibit_on_media"], "Updated idle inhibit") }
                                    RowDivider {}
                                    SwitchRow { title: "Show Greeting"; checked: Boolean(root.lockGet("show_greeting", true)); onToggled: root.runAction(["--lock-toggle", "show_greeting"], "Updated lockscreen") }
                                    RowDivider {}
                                    SwitchRow { title: "Hide Notification Bodies While Locked"; checked: Boolean(root.lockGet("notif_privacy", false)); onToggled: root.runAction(["--lock-toggle", "notif_privacy"], "Updated lockscreen") }
                                    RowDivider {}
                                    SwitchRow { title: "Auto-Mute Microphone on Lock"; checked: Boolean(root.lockGet("mute_mic_on_lock", false)); onToggled: root.runAction(["--lock-toggle", "mute_mic_on_lock"], "Updated lockscreen") }
                                    RowDivider {}
                                    SwitchRow { title: "Strict Privacy by Default (Alt+P on Lock)"; subtitle: "Conceals avatar, Wi-Fi SSID, notifications, weather city & media titles"; checked: Boolean(root.lockGet("strict_privacy", false)); onToggled: root.runAction(["--lock-toggle", "strict_privacy"], "Updated strict privacy") }
                                    RowDivider {}
                                    SwitchRow { title: "Fingerprint Authentication (fprintd)"; checked: Boolean(root.lockGet("fingerprint", false)); onToggled: root.runAction(["--lock-toggle", "fingerprint"], "Updated fingerprint setting") }
                                    RowDivider {}
                                    SwitchRow { title: "Hardware Security Key (FIDO2 / U2F)"; checked: Boolean(root.lockGet("fido2", true)); onToggled: root.runAction(["--lock-toggle", "fido2"], "Updated FIDO2 setting") }
                                    RowDivider {}
                                    SwitchRow { title: "Post-Unlock Security Summary"; checked: Boolean(root.lockGet("post_unlock_summary", true)); onToggled: root.runAction(["--lock-toggle", "post_unlock_summary"], "Updated security summary") }
                                    RowDivider {}
                                    SettingRow {
                                        title: "Pre-Lock Dim Warning"
                                        subtitle: "Grace dim warning BEFORE hard locking (manual Super+L always locks immediately)"
                                        PillButton { label: "Off"; active: Number(root.lockGet("grace_warning_seconds", 12)) === 0; onClicked: root.runAction(["--lock-set", "grace_warning_seconds", "0"], "Pre-lock warning disabled") }
                                        PillButton { label: "12s"; active: Number(root.lockGet("grace_warning_seconds", 12)) === 12; onClicked: root.runAction(["--lock-set", "grace_warning_seconds", "12"], "Pre-lock warning -> 12s") }
                                        PillButton { label: "20s"; active: Number(root.lockGet("grace_warning_seconds", 12)) === 20; onClicked: root.runAction(["--lock-set", "grace_warning_seconds", "20"], "Pre-lock warning -> 20s") }
                                    }
                                    RowDivider {}
                                    SettingRow {
                                        title: "Password Auto-Clear Timeout"
                                        PillButton { label: "10s"; active: Number(root.lockGet("auto_clear_seconds", 15)) === 10; onClicked: root.runAction(["--lock-set", "auto_clear_seconds", "10"], "Auto-clear -> 10s") }
                                        PillButton { label: "15s"; active: Number(root.lockGet("auto_clear_seconds", 15)) === 15; onClicked: root.runAction(["--lock-set", "auto_clear_seconds", "15"], "Auto-clear -> 15s") }
                                        PillButton { label: "30s"; active: Number(root.lockGet("auto_clear_seconds", 15)) === 30; onClicked: root.runAction(["--lock-set", "auto_clear_seconds", "30"], "Auto-clear -> 30s") }
                                    }
                                }

                                SectionHeader { text: "POST-UNLOCK SECURITY DASHBOARD" }
                                GroupedCard {
                                    SettingRow {
                                        title: "Authentication Stack"
                                        subtitle: (root.st && root.st.lock_security && Array.isArray(root.st.lock_security.activeMethods)) ? root.st.lock_security.activeMethods.join(" · ") : "Password"
                                        PillButton { label: "Clear Audit"; onClicked: root.runAction(["--lock-audit-clear"], "Cleared lock attempt log") }
                                    }
                                    RowDivider {}
                                    SettingRow {
                                        title: "Failed Attempts (24h)"
                                        subtitle: (root.st && root.st.lock_security && root.st.lock_security.lastSummary && root.st.lock_security.lastSummary.lastFailIso) ? ("Last fail: " + String(root.st.lock_security.lastSummary.lastFailIso) + " (" + String(root.st.lock_security.lastSummary.lastFailMethod || "auth") + ")") : "No failed unlock attempts recorded"
                                        Text {
                                            text: (root.st && root.st.lock_security) ? String(root.st.lock_security.fails24h || 0) : "0"
                                            color: (root.st && root.st.lock_security && Number(root.st.lock_security.fails24h || 0) > 0) ? theme.amber : theme.green
                                            font.family: theme.fontMono; font.pixelSize: 13; font.weight: Font.Bold
                                        }
                                    }
                                    RowDivider {}
                                    SettingRow {
                                        title: "Last Verified Unlock"
                                        subtitle: (root.st && root.st.lock_security && root.st.lock_security.lastSummary && root.st.lock_security.lastSummary.unlockedAt) ? (String(root.st.lock_security.lastSummary.unlockedAt) + " via " + String(root.st.lock_security.lastSummary.unlockedBy || "password")) : "No session recorded yet"
                                    }
                                }
                            }

                            // =================================================
                            // TAB 5: PRIVACY & CALLS
                            // =================================================
                            ColumnLayout {
                                visible: root.activeTab === "privacy"
                                Layout.fillWidth: true
                                spacing: 12

                                RowLayout {
                                    Layout.fillWidth: true; spacing: 10
                                    PillButton {
                                        label: root.st.privacy_active ? "󰒃 Meeting Privacy: ACTIVE" : "󰒃 Enable Meeting & Screen-Share Privacy"
                                        active: Boolean(root.st.privacy_active)
                                        primaryStyle: !root.st.privacy_active
                                        onClicked: root.runAction(["--privacy-toggle"], "Toggled Meeting Privacy")
                                    }
                                    PillButton {
                                        label: "󰍬 Fix Video-Call Audio"
                                        primaryStyle: true
                                        onClicked: root.runAction(["--fix-call-audio"], "Applied Call Audio fix")
                                    }
                                }

                                GroupedCard {
                                    SettingRow {
                                        title: "Live Hardware Sensors"
                                        subtitle: "Real-time /dev/video* camera and PipeWire capture monitoring"
                                        Rectangle {
                                            width: 8; height: 8; radius: 4
                                            color: (root.st.privacy_status && root.st.privacy_status.cam) ? theme.amber : theme.green
                                        }
                                        Text {
                                            text: (root.st.privacy_status && root.st.privacy_status.cam) ? "Cam: IN USE" : "Cam: Idle"
                                            color: (root.st.privacy_status && root.st.privacy_status.cam) ? theme.amber : theme.textSecondary
                                            font.family: theme.fontUI; font.pixelSize: 11; font.bold: true
                                        }
                                        Rectangle {
                                            width: 8; height: 8; radius: 4
                                            color: (root.st.privacy_status && root.st.privacy_status.mic) ? theme.amber : theme.green
                                        }
                                        Text {
                                            text: (root.st.privacy_status && root.st.privacy_status.mic) ? "Mic: ACTIVE" : "Mic: Idle"
                                            color: (root.st.privacy_status && root.st.privacy_status.mic) ? theme.amber : theme.textSecondary
                                            font.family: theme.fontUI; font.pixelSize: 11; font.bold: true
                                        }
                                    }
                                }

                                SectionHeader { text: "AUTOMATION RULES" }
                                GroupedCard {
                                    SwitchRow { title: "Auto-Enable Privacy on Screen Share"; subtitle: "Activates DND + preview shield during screen shares"; checked: Boolean(root.cfgGet("privacy", "auto_meeting_on_share", true)); onToggled: root.runAction(["--toggle", "privacy.auto_meeting_on_share"], "Updated privacy") }
                                    RowDivider {}
                                    SwitchRow { title: "Auto-Close Popups on Call Start"; checked: Boolean(root.cfgGet("privacy", "auto_close_popups", true)); onToggled: root.runAction(["--toggle", "privacy.auto_close_popups"], "Updated privacy") }
                                    RowDivider {}
                                    SwitchRow { title: "Shield Notification & Clipboard Previews"; checked: Boolean(root.cfgGet("privacy", "shield_previews", true)); onToggled: root.runAction(["--toggle", "privacy.shield_previews"], "Updated privacy") }
                                    RowDivider {}
                                    SwitchRow { title: "Redact Sensitive Apps (Password Managers)"; checked: Boolean(root.cfgGet("privacy", "redact_sensitive_apps", true)); onToggled: root.runAction(["--toggle", "privacy.redact_sensitive_apps"], "Updated privacy") }
                                    RowDivider {}
                                    SwitchRow { title: "Restore Bluetooth Audio After Calls"; checked: Boolean(root.cfgGet("privacy", "bt_auto_restore", true)); onToggled: root.runAction(["--toggle", "privacy.bt_auto_restore"], "Updated privacy") }
                                }
                            }

                            // =================================================
                            // TAB 6: KEYBINDS
                            // =================================================
                            ColumnLayout {
                                visible: root.activeTab === "keybinds"
                                Layout.fillWidth: true
                                spacing: 12

                                Rectangle {
                                    Layout.fillWidth: true; height: 40; radius: 10
                                    color: theme.cardBg; border.width: 1
                                    border.color: kbFilterInput.activeFocus ? theme.borderActive : theme.borderSubtle
                                    RowLayout {
                                        anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12; spacing: 8
                                        Text { text: "󰍉"; color: theme.textMuted; font.family: theme.fontUI; font.pixelSize: 14 }
                                        TextInput {
                                            id: kbFilterInput
                                            Layout.fillWidth: true
                                            color: theme.textPrimary; font.family: theme.fontUI; font.pixelSize: 12
                                            onTextChanged: root.keybindFilter = text.toLowerCase().trim()
                                            Text {
                                                visible: kbFilterInput.text === ""
                                                text: "Filter Hyprland keybindings (e.g. Super, workspace, lock, screenshot)..."
                                                color: theme.textMuted; font.family: theme.fontBody; font.pixelSize: 12
                                            }
                                        }
                                    }
                                }

                                GroupedCard {
                                    Repeater {
                                        model: (root.st.keybinds || []).filter(k =>
                                            root.keybindFilter === ""
                                            || k.keys.toLowerCase().includes(root.keybindFilter)
                                            || k.action.toLowerCase().includes(root.keybindFilter)
                                        )
                                        delegate: ColumnLayout {
                                            id: kbRow
                                            required property var modelData
                                            required property int index
                                            Layout.fillWidth: true
                                            spacing: 0
                                            RowDivider { visible: kbRow.index > 0 }
                                            Item {
                                                Layout.fillWidth: true; height: 44
                                                RowLayout {
                                                    anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 14; spacing: 12
                                                    Rectangle {
                                                        Layout.preferredWidth: 165; height: 24; radius: 6
                                                        color: theme.accentSoft
                                                        Text {
                                                            anchors.centerIn: parent
                                                            text: kbRow.modelData.keys
                                                            color: theme.accent; font.family: theme.fontUI; font.pixelSize: 11; font.bold: true
                                                        }
                                                    }
                                                    Text {
                                                        text: kbRow.modelData.action
                                                        color: theme.textPrimary; font.family: theme.fontUI; font.pixelSize: 12
                                                        elide: Text.ElideRight; Layout.fillWidth: true
                                                    }
                                                    PillButton {
                                                        label: "Copy"
                                                        onClicked: root.runAction(["--copy-text", kbRow.modelData.keys + " -> " + kbRow.modelData.action], "Copied binding")
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            // =================================================
                            // TAB: CUSTOMIZE LAUNCHER TABS
                            // =================================================
                            ColumnLayout {
                                visible: root.activeTab === "launcher"
                                Layout.fillWidth: true
                                spacing: 12

                                Flow {
                                    Layout.fillWidth: true; spacing: 8
                                    readonly property var enabledTabs: root.cfgGet("launcher", "tabs", ["all", "ai", "code", "apps", "files", "clip", "emoji", "windows", "notes"]) || []
                                    readonly property bool codeVisible: enabledTabs.indexOf("code") >= 0
                                    PillButton {
                                        label: codeVisible ? "󰒃 Hide Code Tab (Exam Safe)" : "󰅩 Restore Code Tab"
                                        primaryStyle: codeVisible
                                        active: !codeVisible
                                        onClicked: root.runAction(["--launcher-toggle-tab", "code"], codeVisible ? "Hidden Code tab (Exam Safe)" : "Restored Code tab")
                                    }
                                    PillButton {
                                        label: "↺ Restore Default Tabs"
                                        onClicked: root.runAction(["--launcher-reset-tabs"], "Restored default built-in tabs")
                                    }
                                }

                                SectionHeader { text: "BUILT-IN LAUNCHER TABS" }
                                GroupedCard {
                                    Repeater {
                                        model: (root.st && root.st.launcher_builtin_tabs) ? root.st.launcher_builtin_tabs : []
                                        delegate: ColumnLayout {
                                            id: btRow
                                            required property var modelData
                                            required property int index
                                            readonly property var enabledTabs: root.cfgGet("launcher", "tabs", ["all", "ai", "code", "apps", "files", "clip", "emoji", "windows", "notes"]) || []
                                            readonly property bool isEnabled: btRow.modelData.locked || enabledTabs.indexOf(btRow.modelData.id) >= 0
                                            Layout.fillWidth: true; spacing: 0
                                            RowDivider { visible: btRow.index > 0 }
                                            SwitchRow {
                                                title: btRow.modelData.icon + "  " + btRow.modelData.label + (btRow.modelData.locked ? "  [Always On]" : "")
                                                subtitle: btRow.modelData.sub
                                                checked: btRow.isEnabled
                                                onToggled: {
                                                    if (!btRow.modelData.locked) {
                                                        root.runAction(["--launcher-toggle-tab", btRow.modelData.id], (btRow.isEnabled ? "Removed tab: " : "Added tab: ") + btRow.modelData.label);
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }

                                SectionHeader { text: "CREATE CUSTOM TAB" }
                                GroupedCard {
                                    SettingRow {
                                        title: "Tab Name"
                                        subtitle: "Shown in the launcher tab bar"
                                        Rectangle {
                                            implicitWidth: 220; height: 32; radius: 8
                                            color: theme.controlBg
                                            border.width: 1; border.color: customTabNameIn.activeFocus ? theme.borderActive : theme.borderSubtle
                                            TextInput {
                                                id: customTabNameIn
                                                anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10
                                                verticalAlignment: TextInput.AlignVCenter
                                                color: theme.textPrimary; font.family: theme.fontBody; font.pixelSize: 12
                                                Text {
                                                    visible: customTabNameIn.text === ""
                                                    text: "e.g. Study, Work, Docs"
                                                    color: theme.textMuted; font.family: theme.fontBody; font.pixelSize: 12
                                                    anchors.verticalCenter: parent.verticalCenter
                                                }
                                            }
                                        }
                                    }
                                    RowDivider {}
                                    SettingRow {
                                        title: "Tab Source Type"
                                        subtitle: "Choose what this tab searches or displays"
                                        Repeater {
                                            model: [
                                                { label: "Apps", val: "apps" },
                                                { label: "Files", val: "files" },
                                                { label: "Web / Cmd", val: "links" },
                                                { label: "Windows", val: "windows" }
                                            ]
                                            delegate: PillButton {
                                                required property var modelData
                                                label: modelData.label
                                                active: root.newCustomTabKind === modelData.val
                                                onClicked: root.newCustomTabKind = modelData.val
                                            }
                                        }
                                    }
                                    RowDivider {}
                                    SettingRow {
                                        title: "Icon"
                                        Repeater {
                                            model: ["󰀻", "󰖟", "󰈙", "", "󰠮", "󰍛", "󰎈", "󰃀"]
                                            delegate: PillButton {
                                                required property string modelData
                                                label: modelData
                                                active: root.newCustomTabIcon === modelData
                                                onClicked: root.newCustomTabIcon = modelData
                                            }
                                        }
                                    }
                                    RowDivider {}
                                    SettingRow {
                                        title: "Filter / Folder / Targets"
                                        subtitle: root.newCustomTabKind === "links"
                                            ? "Comma-separated URLs or Name=https://... or cmd:..."
                                            : (root.newCustomTabKind === "files" ? "Folder path (e.g. ~/Documents) or search keyword" : "Keywords to filter items (e.g. pdf browser code)")
                                        Rectangle {
                                            implicitWidth: 260; height: 32; radius: 8
                                            color: theme.controlBg
                                            border.width: 1; border.color: customTabQueryIn.activeFocus ? theme.borderActive : theme.borderSubtle
                                            TextInput {
                                                id: customTabQueryIn
                                                anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10
                                                verticalAlignment: TextInput.AlignVCenter
                                                color: theme.textPrimary; font.family: theme.fontUI; font.pixelSize: 12
                                                Text {
                                                    visible: customTabQueryIn.text === ""
                                                    text: root.newCustomTabKind === "files" ? "~/Documents" : (root.newCustomTabKind === "links" ? "GitHub=https://github.com" : "terminal code")
                                                    color: theme.textMuted; font.family: theme.fontUI; font.pixelSize: 12
                                                    anchors.verticalCenter: parent.verticalCenter
                                                }
                                            }
                                        }
                                        PillButton {
                                            label: "+ Add Tab"
                                            primaryStyle: true
                                            onClicked: {
                                                const lbl = customTabNameIn.text.trim();
                                                if (!lbl) return;
                                                const qv = customTabQueryIn.text.trim();
                                                root.runAction(["--launcher-add-custom", lbl, root.newCustomTabIcon, root.newCustomTabKind, qv], "Added custom tab: " + lbl);
                                                customTabNameIn.text = "";
                                                customTabQueryIn.text = "";
                                            }
                                        }
                                    }
                                }

                                SectionHeader {
                                    visible: (root.cfgGet("launcher", "custom_tabs", []) || []).length > 0
                                    text: "YOUR CUSTOM TABS"
                                }
                                GroupedCard {
                                    visible: (root.cfgGet("launcher", "custom_tabs", []) || []).length > 0
                                    Repeater {
                                        model: root.cfgGet("launcher", "custom_tabs", []) || []
                                        delegate: ColumnLayout {
                                            id: ctRow
                                            required property var modelData
                                            required property int index
                                            Layout.fillWidth: true; spacing: 0
                                            RowDivider { visible: ctRow.index > 0 }
                                            SettingRow {
                                                title: (ctRow.modelData.icon || "󰀻") + "  " + (ctRow.modelData.label || "Custom") + "  [" + (ctRow.modelData.kind || "apps") + "]"
                                                subtitle: (ctRow.modelData.query && ctRow.modelData.query !== "") ? ("Filter: " + ctRow.modelData.query) : "No filter (shows all items of this type)"
                                                PillButton {
                                                    label: Boolean(ctRow.modelData.enabled !== false) ? "Shown" : "Hidden"
                                                    active: Boolean(ctRow.modelData.enabled !== false)
                                                    onClicked: root.runAction(["--launcher-toggle-custom", ctRow.modelData.id], "Toggled " + ctRow.modelData.label)
                                                }
                                                PillButton {
                                                    label: "Remove"
                                                    onClicked: root.runAction(["--launcher-del-custom", ctRow.modelData.id], "Removed tab: " + ctRow.modelData.label)
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            // =================================================
                            // TAB: INTELLIGENCE
                            // =================================================
                            ColumnLayout {
                                visible: root.activeTab === "intelligence"
                                Layout.fillWidth: true
                                spacing: 12

                                SectionHeader { text: "MILKYWAY INTELLIGENCE SUBSYSTEMS" }
                                GroupedCard {
                                    SwitchRow {
                                        title: "Offline 4-Language DSA Code Engine"
                                        subtitle: "Only shown inside the dedicated Code tab (never in All/other tabs). Hide the Code tab under Launcher Tabs for exams."
                                        checked: Boolean(root.cfgGet("intelligence", "code_engine_enabled", true))
                                        onToggled: root.runAction(["--toggle", "intelligence.code_engine_enabled"], "Toggled DSA Code Engine")
                                    }
                                    RowDivider {}
                                    SwitchRow {
                                        title: "Scientific Engine 2D Plotting"
                                        subtitle: "Render coordinate curve previews for 'plot <expr>' queries"
                                        checked: Boolean(root.cfgGet("intelligence", "math_plotting", true))
                                        onToggled: root.runAction(["--toggle", "intelligence.math_plotting"], "Toggled Math Plotting")
                                    }
                                    RowDivider {}
                                    SwitchRow {
                                        title: "Opt-In Contextual Desktop Search"
                                        subtitle: "Include local launcher history when suggesting shortcuts & tools (never leaves device)"
                                        checked: Boolean(root.cfgGet("intelligence", "contextual_desktop", false))
                                        onToggled: root.runAction(["--toggle", "intelligence.contextual_desktop"], "Toggled Contextual Search")
                                    }
                                    RowDivider {}
                                    SwitchRow {
                                        title: "Clipboard & Screenshot OCR Context"
                                        subtitle: "Allow manual AI queries to attach clipboard or OCR screen selections"
                                        checked: Boolean(root.cfgGet("intelligence", "ocr_context", false))
                                        onToggled: root.runAction(["--toggle", "intelligence.ocr_context"], "Toggled OCR Context")
                                    }
                                }
                            }

                            // =================================================
                            // TAB: EXTENSIONS
                            // =================================================
                            ColumnLayout {
                                visible: root.activeTab === "extensions"
                                Layout.fillWidth: true
                                spacing: 12

                                SectionHeader { text: "INSTALLED EXTENSIONS (SCOPED IPC SANDBOX)" }
                                GroupedCard {
                                    Repeater {
                                        model: root.st.extensions || []
                                        delegate: ColumnLayout {
                                            id: extRow
                                            required property var modelData
                                            required property int index
                                            Layout.fillWidth: true; spacing: 0
                                            RowDivider { visible: extRow.index > 0 }
                                            SettingRow {
                                                title: extRow.modelData.name + " (v" + extRow.modelData.version + ")"
                                                subtitle: "[" + extRow.modelData.tier + "] Permissions: " + (extRow.modelData.permissions || []).join(", ")
                                                Text {
                                                    text: extRow.modelData.valid ? "Valid" : "Invalid"
                                                    color: extRow.modelData.valid ? theme.green : theme.danger
                                                    font.family: theme.fontUI; font.pixelSize: 11; font.bold: true
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            // =================================================
                            // TAB 7: SYSTEM, SNAPSHOTS & SERVICES
                            // =================================================
                            ColumnLayout {
                                visible: root.activeTab === "system"
                                Layout.fillWidth: true
                                spacing: 12

                                Flow {
                                    Layout.fillWidth: true; spacing: 8
                                    PillButton { label: "󰆓 Create Snapshot"; primaryStyle: true; onClicked: root.runAction(["--snapshot-create", "manual"], "Created snapshot") }
                                    PillButton { label: "󰆓 Export Backup"; onClicked: root.runAction(["--export-snapshot"], "Exported snapshot") }
                                    PillButton { label: "󰚰 Update System & Shell"; onClicked: root.runAction(["--run-update"], "Opened updater terminal") }
                                    PillButton { label: "󰓦 Doctor --lint"; onClicked: root.runAction(["--run-doctor"], "Opened diagnostics") }
                                    PillButton { label: "󰁪 Doctor --fix"; onClicked: root.runAction(["--run-doctor-fix"], "Opened recovery") }
                                    PillButton { label: "󰑓 Restart Target"; onClicked: root.runAction(["--restart-shell"], "Restarted shell target") }
                                }

                                SectionHeader { text: "CONFIGURATION SNAPSHOTS" }
                                GroupedCard {
                                    Repeater {
                                        model: root.st.snapshots || []
                                        delegate: ColumnLayout {
                                            id: snapRow
                                            required property var modelData
                                            required property int index
                                            Layout.fillWidth: true; spacing: 0
                                            RowDivider { visible: snapRow.index > 0 }
                                            Item {
                                                Layout.fillWidth: true; height: 46
                                                RowLayout {
                                                    anchors.fill: parent; anchors.leftMargin: 16; anchors.rightMargin: 16; spacing: 10
                                                    Text { text: snapRow.modelData.name; color: theme.textPrimary; font.family: theme.fontUI; font.pixelSize: 12; elide: Text.ElideRight; Layout.fillWidth: true }
                                                    Text { text: snapRow.modelData.label || "manual"; color: theme.textMuted; font.family: theme.fontUI; font.pixelSize: 11 }
                                                    PillButton { label: "Restore"; onClicked: root.runAction(["--snapshot-restore", snapRow.modelData.name], "Restored " + snapRow.modelData.name) }
                                                }
                                            }
                                        }
                                    }
                                }

                                SectionHeader { text: "SYSTEMD USER SERVICES" }
                                GroupedCard {
                                    Repeater {
                                        model: root.st.services || []
                                        delegate: ColumnLayout {
                                            id: svcRow
                                            required property var modelData
                                            required property int index
                                            Layout.fillWidth: true; spacing: 0
                                            RowDivider { visible: svcRow.index > 0 }
                                            Item {
                                                Layout.fillWidth: true; height: 46
                                                RowLayout {
                                                    anchors.fill: parent; anchors.leftMargin: 16; anchors.rightMargin: 16; spacing: 10
                                                    Rectangle {
                                                        width: 8; height: 8; radius: 4
                                                        color: svcRow.modelData.active ? theme.green : theme.amber
                                                    }
                                                    Text { text: svcRow.modelData.name; color: theme.textPrimary; font.family: theme.fontUI; font.pixelSize: 12; Layout.fillWidth: true }
                                                    Text { text: svcRow.modelData.state; color: svcRow.modelData.active ? theme.green : theme.amber; font.family: theme.fontUI; font.pixelSize: 11; font.bold: true }
                                                    PillButton { label: "Restart"; onClicked: root.runAction(["--service-restart", svcRow.modelData.name], "Restarted " + svcRow.modelData.name) }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
