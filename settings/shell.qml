// shell.qml — Native Wayland/Hyprland Standalone Settings Window for Milkyway Shell.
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
    property string styleCategory: "All"
    property string wpFilter: ""
    property bool wpFavOnly: false

    readonly property var navItems: [
        { id: "wallpapers", label: "Wallpapers",     icon: "󰸉" },
        { id: "appearance", label: "Appearance",     icon: "󰏘" },
        { id: "general",    label: "General & HUD",  icon: "󰒓" },
        { id: "lock",       label: "Lock & Idle",    icon: "󰌾" },
        { id: "privacy",    label: "Privacy & Calls",icon: "󰒃" },
        { id: "keybinds",   label: "Keybinds",       icon: "󰌌" },
        { id: "system",     label: "System",         icon: "󰍛" }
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
                    const parsed = JSON.parse(txt);
                    root.st = parsed;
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
        backendProc.command = ["python3", settingsDir + "/settings-backend.py"].concat(args);
        backendProc.running = true;
    }

    function reloadState() {
        runAction(["--dump"], "");
    }

    function cfgGet(section, key, fallbackVal) {
        if (!st || !st.cfg || !st.cfg[section]) return fallbackVal;
        const v = st.cfg[section][key];
        return v !== undefined && v !== null ? v : fallbackVal;
    }

    function lockGet(key, fallbackVal) {
        if (!st || !st.lock) return fallbackVal;
        const v = st.lock[key];
        return v !== undefined && v !== null ? v : fallbackVal;
    }

    Timer {
        id: toastTimer
        interval: 2600
        onTriggered: root.statusToast = ""
    }

    IpcHandler {
        target: "settings"
        function setTab(tabName: string): void {
            root.activeTab = tabName || "wallpapers";
            root.reloadState();
        }
        function reload(): void {
            root.reloadState();
        }
    }

    Component.onCompleted: reloadState()

    // Reusable UI helpers defined cleanly via Components
    component SectionTitle: Text {
        color: theme.textMuted
        font.family: theme.fontUI
        font.pixelSize: 11
        font.bold: true
        font.letterSpacing: 0.8
        Layout.topMargin: 10
        Layout.bottomMargin: 4
    }

    component ActionPill: Rectangle {
        id: pill
        property string label: ""
        property bool active: false
        property bool accentStyle: false
        signal clicked()

        implicitHeight: 34
        implicitWidth: pillText.implicitWidth + 24
        radius: theme.pillRadiusPx
        color: active ? theme.accent
             : accentStyle ? Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.18)
             : pillMa.containsMouse ? theme.cardHover : theme.cardBg
        border.width: active ? Math.max(1, theme.ctrlBorderPx) : theme.ctrlBorderPx
        border.color: active ? theme.borderActive
                    : accentStyle ? theme.borderActive
                    : theme.borderSubtle
        Behavior on color { ColorAnimation { duration: theme.animMs } }

        // Hard offset shadow (Brutalist / Pixel / Constructivist)
        Rectangle {
            visible: theme.isHardShadow
            z: -1
            x: 3; y: 3
            width: parent.width; height: parent.height
            radius: parent.radius
            color: pill.active ? theme.accentAlt : theme.accent
        }

        // Raised top/left bevel highlight (Retro Desktop / Skeuomorphic)
        Rectangle {
            visible: theme.isBevel
            anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
            anchors.margins: 1
            height: 2
            radius: parent.radius
            color: Qt.rgba(1, 1, 1, pill.active ? 0.12 : 0.28)
        }

        Text {
            id: pillText
            anchors.centerIn: parent
            text: pill.label
            color: pill.active ? theme.onAccent : (pill.accentStyle ? theme.accent : theme.textPrimary)
            font.family: theme.fontUI
            font.pixelSize: 12
            font.bold: pill.active || pill.accentStyle
        }

        MouseArea {
            id: pillMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: pill.clicked()
        }
    }

    component ToggleCard: Rectangle {
        id: tcard
        property string title: ""
        property string subtitle: ""
        property bool checked: false
        signal toggled()

        Layout.fillWidth: true
        implicitHeight: subtitle ? 58 : 46
        radius: theme.subRadiusPx
        color: tMa.containsMouse ? theme.cardHover : theme.cardBg
        border.width: theme.ctrlBorderPx
        border.color: tcard.checked ? theme.borderActive : theme.borderSubtle

        Rectangle {
            visible: theme.isHardShadow
            z: -1
            x: 3; y: 3
            width: parent.width; height: parent.height
            radius: parent.radius
            color: tcard.checked ? theme.accent : theme.borderSubtle
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            spacing: 12

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Text {
                    text: tcard.title
                    color: theme.textPrimary
                    font.family: theme.fontBody
                    font.pixelSize: 13
                    font.bold: true
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
                Text {
                    visible: tcard.subtitle !== ""
                    text: tcard.subtitle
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
                color: tcard.checked ? theme.accent : Qt.rgba(theme.textPrimary.r, theme.textPrimary.g, theme.textPrimary.b, 0.16)
                Behavior on color { ColorAnimation { duration: 140 } }

                Rectangle {
                    width: 18
                    height: 18
                    radius: 9
                    y: 3
                    x: tcard.checked ? 23 : 3
                    color: tcard.checked ? theme.onAccent : theme.textPrimary
                    Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                }
            }
        }

        MouseArea {
            id: tMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: tcard.toggled()
        }
    }

    FloatingWindow {
        id: win
        title: "Milkyway Settings"
        implicitWidth: 1060
        implicitHeight: 690
        minimumSize: Qt.size(840, 560)
        color: theme.bgSolid
        visible: true

        onVisibleChanged: {
            if (!visible) Qt.quit();
        }

        RowLayout {
            anchors.fill: parent
            spacing: 0

            // Sidebar
            Rectangle {
                Layout.fillHeight: true
                Layout.preferredWidth: 232
                color: theme.sidebarBg

                Rectangle {
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: 1
                    color: theme.borderSubtle
                }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 14
                    spacing: 6

                    // Brand header
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.bottomMargin: 10
                        spacing: 10

                        Rectangle {
                            width: 36
                            height: 36
                            radius: 10
                            color: Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.18)
                            border.width: 1
                            border.color: Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.45)

                            Text {
                                anchors.centerIn: parent
                                text: "󰌽"
                                color: theme.accent
                                font.family: theme.fontUI
                                font.pixelSize: 18
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1
                            Text {
                                text: "Milkyway"
                                color: theme.textPrimary
                                font.family: theme.fontUI
                                font.pixelSize: 15
                                font.bold: true
                            }
                            Text {
                                text: "Settings · v" + (root.st.version || "7.0.0")
                                color: theme.textMuted
                                font.family: theme.fontUI
                                font.pixelSize: 11
                            }
                        }
                    }

                    Repeater {
                        model: root.navItems
                        delegate: Rectangle {
                            id: navBtn
                            required property var modelData
                            readonly property bool isSel: root.activeTab === modelData.id

                            Layout.fillWidth: true
                            height: 40
                            radius: theme.pillRadiusPx
                            color: isSel ? Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.20)
                                 : navMa.containsMouse ? theme.cardHover : "transparent"
                            border.width: isSel ? theme.ctrlBorderPx : 0
                            border.color: theme.borderActive

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 12
                                spacing: 10

                                Text {
                                    text: navBtn.modelData.icon
                                    color: navBtn.isSel ? theme.accent : theme.textMuted
                                    font.family: theme.fontUI
                                    font.pixelSize: 15
                                }
                                Text {
                                    text: navBtn.modelData.label
                                    color: navBtn.isSel ? theme.textPrimary : theme.textMuted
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

                    Item { Layout.fillHeight: true }

                    // Distro footer pill
                    Rectangle {
                        Layout.fillWidth: true
                        height: 44
                        radius: 10
                        color: theme.cardBg
                        border.width: 1
                        border.color: theme.borderSubtle

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            anchors.topMargin: 6
                            anchors.bottomMargin: 6
                            spacing: 1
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
                                text: (root.st.theme || "minimal-flat") + " · " + (root.st.popup_style || "glass")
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

            // Main content pane
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 0

                // Top bar
                Rectangle {
                    Layout.fillWidth: true
                    height: 54
                    color: "transparent"

                    Rectangle {
                        anchors.bottom: parent.bottom
                        anchors.left: parent.left
                        anchors.right: parent.right
                        height: 1
                        color: theme.borderSubtle
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 22
                        anchors.rightMargin: 22
                        spacing: 12

                        Text {
                            text: {
                                for (let i = 0; i < root.navItems.length; i++) {
                                    if (root.navItems[i].id === root.activeTab) return root.navItems[i].label;
                                }
                                return "Settings";
                            }
                            color: theme.textPrimary
                            font.family: theme.fontBody
                            font.pixelSize: 18
                            font.bold: true
                            Layout.fillWidth: true
                        }

                        Rectangle {
                            visible: root.statusToast !== "" || root.busy
                            height: 26
                            implicitWidth: toastLbl.implicitWidth + 20
                            radius: 8
                            color: Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.16)
                            border.width: 1
                            border.color: Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.4)

                            Text {
                                id: toastLbl
                                anchors.centerIn: parent
                                text: root.busy ? "Applying..." : root.statusToast
                                color: theme.accent
                                font.family: theme.fontUI
                                font.pixelSize: 11
                            }
                        }

                        ActionPill {
                            label: "󰑓 Refresh"
                            onClicked: root.reloadState()
                        }
                    }
                }

                // Scrollable Body
                Flickable {
                    id: mainFlick
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    contentWidth: width
                    contentHeight: pageCol.implicitHeight + 36
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    ColumnLayout {
                        id: pageCol
                        x: 22
                        y: 16
                        width: mainFlick.width - 44
                        spacing: 10

                        // ====================================================
                        // TAB 1: WALLPAPERS
                        // ====================================================
                        ColumnLayout {
                            visible: root.activeTab === "wallpapers"
                            Layout.fillWidth: true
                            spacing: 12

                            // Active Wallpaper Banner
                            Rectangle {
                                Layout.fillWidth: true
                                height: 112
                                radius: theme.cardRadiusPx
                                color: theme.cardBg
                                border.width: theme.ctrlBorderPx
                                border.color: theme.borderSubtle

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.margins: 12
                                    spacing: 14

                                    Rectangle {
                                        width: 156
                                        height: 88
                                        radius: theme.subRadiusPx
                                        clip: true
                                        color: theme.sidebarBg
                                        border.width: 1
                                        border.color: theme.borderSubtle

                                        Image {
                                            anchors.fill: parent
                                            source: root.st.wallpaper_path ? ("file://" + root.st.wallpaper_path) : ""
                                            fillMode: Image.PreserveAspectCrop
                                            asynchronous: true
                                            sourceSize.width: 360
                                            sourceSize.height: 200
                                        }
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 4
                                        Text {
                                            text: "CURRENT WALLPAPER"
                                            color: theme.accent
                                            font.family: theme.fontUI
                                            font.pixelSize: 10
                                            font.bold: true
                                        }
                                        Text {
                                            text: {
                                                const p = root.st.wallpaper_path || "";
                                                return p.split("/").pop() || "milkyway-default.jpg";
                                            }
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
                                        ActionPill {
                                            label: "󰉋 Browse Image..."
                                            accentStyle: true
                                            onClicked: root.runAction(["--browse-wallpaper"], "Choosing custom wallpaper...")
                                        }
                                        ActionPill {
                                            label: root.st.wallpaper_mode ? "󰏘 Auto-Accent: ON" : "󰏘 Auto-Accent: OFF"
                                            active: Boolean(root.st.wallpaper_mode)
                                            onClicked: root.runAction(["--toggle-wallpaper-mode"], "Toggled wallpaper accent extraction")
                                        }
                                    }
                                }
                            }

                            SectionTitle { text: "MILKYWAY BUNDLED & LOCAL WALLPAPERS" }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8
                                Rectangle {
                                    Layout.fillWidth: true
                                    height: 36
                                    radius: theme.subRadiusPx
                                    color: theme.cardBg
                                    border.width: theme.ctrlBorderPx
                                    border.color: wpFilterInput.activeFocus ? theme.borderActive : theme.borderSubtle
                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 10; anchors.rightMargin: 10
                                        spacing: 6
                                        Text { text: "󰍉"; color: theme.textMuted; font.family: theme.fontUI; font.pixelSize: 13 }
                                        TextInput {
                                            id: wpFilterInput
                                            Layout.fillWidth: true
                                            color: theme.textPrimary
                                            font.family: theme.fontUI
                                            font.pixelSize: 12
                                            onTextChanged: root.wpFilter = text.toLowerCase().trim()
                                            Text {
                                                visible: wpFilterInput.text === ""
                                                text: "Filter wallpapers..."
                                                color: theme.textMuted
                                                font.family: theme.fontBody
                                                font.pixelSize: 12
                                            }
                                        }
                                    }
                                }
                                ActionPill {
                                    label: root.wpFavOnly ? "★ Favorites Only" : "☆ Favorites"
                                    active: root.wpFavOnly
                                    onClicked: root.wpFavOnly = !root.wpFavOnly
                                }
                                ActionPill {
                                    label: "󰖙 Apply Day/Night Now"
                                    onClicked: root.runAction(["--run-daynight"], "Applied adaptive day/night palette & wallpaper")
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
                                        readonly property int cols: Math.max(2, Math.floor((pageCol.width + 12) / 248))

                                        width: Math.floor((pageCol.width - (cols - 1) * 12) / cols)
                                        height: 158
                                        radius: theme.subRadiusPx
                                        color: isCurrent ? Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.16)
                                             : wpMa.containsMouse ? theme.cardHover : theme.cardBg
                                        border.width: isCurrent ? Math.max(2, theme.ctrlBorderPx) : theme.ctrlBorderPx
                                        border.color: isCurrent ? theme.borderActive : theme.borderSubtle

                                        ColumnLayout {
                                            anchors.fill: parent
                                            anchors.margins: 6
                                            spacing: 6

                                            Rectangle {
                                                Layout.fillWidth: true
                                                Layout.fillHeight: true
                                                radius: 8
                                                clip: true
                                                color: theme.sidebarBg

                                                Image {
                                                    anchors.fill: parent
                                                    source: "file://" + wpCard.modelData.path
                                                    fillMode: Image.PreserveAspectCrop
                                                    asynchronous: true
                                                    sourceSize.width: 480
                                                    sourceSize.height: 270
                                                }

                                                Rectangle {
                                                    visible: wpCard.isCurrent
                                                    anchors.top: parent.top
                                                    anchors.right: parent.right
                                                    anchors.margins: 6
                                                    width: activeLbl.implicitWidth + 14
                                                    height: 20
                                                    radius: 6
                                                    color: theme.accent

                                                    Text {
                                                        id: activeLbl
                                                        anchors.centerIn: parent
                                                        text: "󰄬 Active"
                                                        color: theme.onAccent
                                                        font.family: theme.fontUI
                                                        font.pixelSize: 10
                                                        font.bold: true
                                                    }
                                                }

                                                Rectangle {
                                                    visible: Boolean(wpCard.modelData.bundled) && !wpCard.isCurrent
                                                    anchors.top: parent.top
                                                    anchors.left: parent.left
                                                    anchors.margins: 6
                                                    width: bundledLbl.implicitWidth + 12
                                                    height: 18
                                                    radius: 5
                                                    color: Qt.rgba(0, 0, 0, 0.62)

                                                    Text {
                                                        id: bundledLbl
                                                        anchors.centerIn: parent
                                                        text: "Milkyway"
                                                        color: "#f3f4ff"
                                                        font.family: theme.fontUI
                                                        font.pixelSize: 9
                                                    }
                                                }
                                            }

                                            Text {
                                                text: wpCard.modelData.label
                                                color: wpCard.isCurrent ? theme.accent : theme.textPrimary
                                                font.family: theme.fontBody
                                                font.pixelSize: 12
                                                font.bold: wpCard.isCurrent
                                                elide: Text.ElideRight
                                                Layout.fillWidth: true
                                                Layout.leftMargin: 4
                                                Layout.rightMargin: 4
                                            }
                                        }

                                        MouseArea {
                                            id: wpMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.runAction(["--apply-wallpaper", wpCard.modelData.path], "Applied " + wpCard.modelData.label)
                                        }

                                        Rectangle {
                                            anchors.bottom: parent.bottom
                                            anchors.right: parent.right
                                            anchors.margins: 6
                                            width: 24; height: 22
                                            radius: theme.pillRadiusPx
                                            color: wpCard.isFav ? theme.accent : Qt.rgba(0, 0, 0, 0.55)
                                            z: 2
                                            Text {
                                                anchors.centerIn: parent
                                                text: wpCard.isFav ? "★" : "☆"
                                                color: wpCard.isFav ? theme.onAccent : "#f3f4ff"
                                                font.pixelSize: 12
                                            }
                                            MouseArea {
                                                anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: root.runAction(["--fav-wallpaper", wpCard.modelData.path], wpCard.isFav ? "Removed favorite" : "Pinned favorite wallpaper")
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // ====================================================
                        // TAB 2: APPEARANCE & THEMES
                        // ====================================================
                        ColumnLayout {
                            visible: root.activeTab === "appearance"
                            Layout.fillWidth: true
                            spacing: 12

                            SectionTitle { text: "BAR LAYOUT (9 PRESETS)" }

                            Flow {
                                Layout.fillWidth: true
                                spacing: 10
                                Repeater {
                                    model: root.st.layouts || []
                                    delegate: Rectangle {
                                        id: layCard
                                        required property var modelData
                                        readonly property bool isSel: root.st.theme === modelData.id
                                        readonly property int cols: Math.max(2, Math.floor((pageCol.width + 10) / 225))
                                        width: Math.floor((pageCol.width - (cols - 1) * 10) / cols)
                                        height: 62
                                        radius: theme.subRadiusPx
                                        color: isSel ? Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.18)
                                             : layMa.containsMouse ? theme.cardHover : theme.cardBg
                                        border.width: isSel ? Math.max(2, theme.ctrlBorderPx) : theme.ctrlBorderPx
                                        border.color: isSel ? theme.borderActive : theme.borderSubtle

                                        ColumnLayout {
                                            anchors.fill: parent
                                            anchors.margins: 10
                                            spacing: 2
                                            Text {
                                                text: layCard.modelData.label
                                                color: layCard.isSel ? theme.accent : theme.textPrimary
                                                font.family: theme.fontBody
                                                font.pixelSize: 13
                                                font.bold: true
                                            }
                                            Text {
                                                text: layCard.modelData.desc
                                                color: theme.textMuted
                                                font.family: theme.fontBody
                                                font.pixelSize: 11
                                                elide: Text.ElideRight
                                                Layout.fillWidth: true
                                            }
                                        }
                                        MouseArea {
                                            id: layMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.runAction(["--set-layout", layCard.modelData.id], "Switched layout -> " + layCard.modelData.label)
                                        }
                                    }
                                }
                            }

                            SectionTitle { text: "COLOR PALETTE (12 PRESETS)" }

                            Flow {
                                Layout.fillWidth: true
                                spacing: 10
                                Repeater {
                                    model: root.st.palettes || []
                                    delegate: Rectangle {
                                        id: palCard
                                        required property var modelData
                                        readonly property bool isSel: root.st.palette === modelData.id && !root.st.wallpaper_mode
                                        readonly property int cols: Math.max(3, Math.floor((pageCol.width + 10) / 170))
                                        width: Math.floor((pageCol.width - (cols - 1) * 10) / cols)
                                        height: 46
                                        radius: theme.subRadiusPx
                                        color: isSel ? Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.18)
                                             : palMa.containsMouse ? theme.cardHover : theme.cardBg
                                        border.width: isSel ? Math.max(2, theme.ctrlBorderPx) : theme.ctrlBorderPx
                                        border.color: isSel ? theme.borderActive : theme.borderSubtle

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 10
                                            anchors.rightMargin: 10
                                            spacing: 8

                                            Rectangle {
                                                width: 18
                                                height: 18
                                                radius: 9
                                                color: Qt.color(palCard.modelData.accent)
                                                border.width: 2
                                                border.color: Qt.color(palCard.modelData.bg)
                                            }
                                            Text {
                                                text: palCard.modelData.label
                                                color: palCard.isSel ? theme.accent : theme.textPrimary
                                                font.family: theme.fontBody
                                                font.pixelSize: 12
                                                font.bold: palCard.isSel
                                                Layout.fillWidth: true
                                                elide: Text.ElideRight
                                            }
                                        }
                                        MouseArea {
                                            id: palMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.runAction(["--set-palette", palCard.modelData.id], "Palette -> " + palCard.modelData.label)
                                        }
                                    }
                                }
                            }

                            SectionTitle { text: "28 UI SURFACE STYLES & LIVE THEME STUDIO" }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8
                                ActionPill {
                                    label: root.cfgGet("appearance", "auto_pair", false) ? "Auto-Pair Bar+UI: On" : "Auto-Pair Bar+UI: Off"
                                    active: !!root.cfgGet("appearance", "auto_pair", false)
                                    onClicked: root.runAction(["--toggle-auto-pair"], "Toggled Auto-Pair")
                                }
                                ActionPill {
                                    label: root.cfgGet("dock", "enabled", false) ? "Floating Dock: On" : "Floating Dock: Off"
                                    active: !!root.cfgGet("dock", "enabled", false)
                                    onClicked: root.runAction(["--toggle-dock"], "Toggled Floating Dock")
                                }
                                ActionPill {
                                    label: root.cfgGet("appearance", "adaptive_day_night", false) ? "Adaptive Day/Night: On" : "Adaptive Day/Night: Off"
                                    active: !!root.cfgGet("appearance", "adaptive_day_night", false)
                                    onClicked: root.runAction(["--toggle", "appearance.adaptive_day_night"], "Toggled Adaptive Day/Night")
                                }
                            }

                            // Active Style Inspector Card + Live Interactive Visual Specimen
                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: 82
                                radius: theme.subRadiusPx
                                color: theme.cardBg
                                border.width: theme.ctrlBorderPx
                                border.color: theme.borderActive

                                // Art-Deco inner double hairline frame preview
                                Rectangle {
                                    visible: theme.isDoubleFrame
                                    anchors.fill: parent
                                    anchors.margins: 3
                                    radius: Math.max(0, parent.radius - 2)
                                    color: "transparent"
                                    border.width: 1
                                    border.color: theme.accent
                                }

                                ColumnLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 12; anchors.rightMargin: 12; anchors.topMargin: 8; anchors.bottomMargin: 8
                                    spacing: 6
                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 10
                                        Text {
                                            text: "Active Style: " + theme.uiStyleName + " (" + theme.uiCategory + ")"
                                            color: theme.accent
                                            font.family: theme.fontUI
                                            font.pixelSize: 12
                                            font.bold: true
                                        }
                                        Text {
                                            text: "shape:" + theme.buttonShape + " · border:" + theme.borderWidthPx + "px " + theme.borderStyle + " · rad:" + theme.cardRadiusPx + "px · shadow:" + theme.shadowMode + " · anim:" + theme.animMs + "ms"
                                            color: theme.textMuted
                                            font.family: theme.fontUI
                                            font.pixelSize: 11
                                            elide: Text.ElideRight
                                            Layout.fillWidth: true
                                        }
                                    }
                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 8
                                        Rectangle {
                                            height: 24; implicitWidth: 84
                                            radius: theme.pillRadiusPx
                                            color: theme.accent
                                            Text { anchors.centerIn: parent; text: "Primary Pill"; color: theme.onAccent; font.family: theme.fontBody; font.pixelSize: 11; font.bold: true }
                                        }
                                        Rectangle {
                                            height: 24; implicitWidth: 96
                                            radius: theme.pillRadiusPx
                                            color: theme.cardHover
                                            border.width: theme.ctrlBorderPx; border.color: theme.borderSubtle
                                            Text { anchors.centerIn: parent; text: "Surface Chip"; color: theme.textPrimary; font.family: theme.fontBody; font.pixelSize: 11 }
                                        }
                                        Rectangle {
                                            height: 24; Layout.fillWidth: true
                                            radius: theme.subRadiusPx
                                            color: theme.sidebarBg
                                            border.width: 1; border.color: theme.borderSubtle
                                            Text { anchors.centerIn: parent; text: "Bar (" + (root.cfgGet("appearance", "bar_position", "top")) + " · " + (root.st.theme || "minimal-flat") + ") · Font Scale " + theme.fontScale + "x"; color: theme.textMuted; font.family: theme.fontUI; font.pixelSize: 10 }
                                        }
                                    }
                                }
                            }

                            Flow {
                                Layout.fillWidth: true
                                spacing: 6
                                Repeater {
                                    model: ["All", "Core", "Tactile", "Editorial", "Retro-Future", "Futuristic", "Organic", "Minimal"]
                                    delegate: ActionPill {
                                        required property string modelData
                                        label: modelData
                                        active: root.styleCategory === modelData
                                        onClicked: root.styleCategory = modelData
                                    }
                                }
                            }

                            GridLayout {
                                Layout.fillWidth: true
                                columns: 4
                                rowSpacing: 7
                                columnSpacing: 7

                                Repeater {
                                    model: (root.st.ui_styles || []).filter(s => root.styleCategory === "All" || s.category === root.styleCategory)
                                    delegate: Rectangle {
                                        id: uiCard
                                        required property var modelData
                                        readonly property bool isSel: root.st.popup_style === modelData.id
                                        Layout.fillWidth: true
                                        height: 46
                                        radius: theme.subRadiusPx
                                        color: isSel ? Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.22)
                                                     : (uiMa.containsMouse ? theme.cardHover : theme.cardBg)
                                        border.width: isSel ? Math.max(2, theme.ctrlBorderPx) : theme.ctrlBorderPx
                                        border.color: isSel ? theme.borderActive : theme.borderSubtle

                                        ColumnLayout {
                                            anchors.fill: parent
                                            anchors.margins: 6
                                            spacing: 1
                                            Text {
                                                text: uiCard.modelData.label
                                                color: isSel ? theme.accent : theme.textPrimary
                                                font.family: theme.fontBody
                                                font.pixelSize: 12
                                                font.bold: isSel
                                                elide: Text.ElideRight
                                                Layout.fillWidth: true
                                            }
                                            Text {
                                                text: uiCard.modelData.category
                                                color: theme.textMuted
                                                font.family: theme.fontUI
                                                font.pixelSize: 10
                                            }
                                        }

                                        MouseArea {
                                            id: uiMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.runAction(["--ui-style", uiCard.modelData.id], "UI Style -> " + uiCard.modelData.label)
                                        }
                                    }
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8
                                Text { text: "Opacity:"; color: theme.textMuted; font.family: theme.fontBody; font.pixelSize: 12 }
                                Repeater {
                                    model: [
                                        { label: "Auto", raw: "", val: "\"\"" },
                                        { label: "65%", raw: "0.65", val: "0.65" },
                                        { label: "82%", raw: "0.82", val: "0.82" },
                                        { label: "92%", raw: "0.92", val: "0.92" },
                                        { label: "Solid", raw: "1", val: "1.0" }
                                    ]
                                    delegate: ActionPill {
                                        required property var modelData
                                        label: modelData.label
                                        active: {
                                            const cur = String(root.cfgGet("appearance", "surface_alpha", ""));
                                            if (modelData.raw === "") return cur === "";
                                            return Math.abs(parseFloat(cur || "-1") - parseFloat(modelData.raw)) < 0.02;
                                        }
                                        onClicked: root.runAction(["--studio-set", "surface_alpha", modelData.val], "Opacity -> " + modelData.label)
                                    }
                                }
                                Text { text: "Border:"; color: theme.textMuted; font.family: theme.fontBody; font.pixelSize: 12 }
                                Repeater {
                                    model: ["0", "1", "2", "3"]
                                    delegate: ActionPill {
                                        required property string modelData
                                        label: modelData + "px"
                                        active: String(root.cfgGet("appearance", "border_width", 1)) === modelData
                                        onClicked: root.runAction(["--studio-set", "border_width", modelData], "Border -> " + modelData + "px")
                                    }
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8
                                Text { text: "Card Radius:"; color: theme.textMuted; font.family: theme.fontBody; font.pixelSize: 12 }
                                Repeater {
                                    model: [
                                        { label: "Auto", val: "" },
                                        { label: "0px", val: "0px" },
                                        { label: "10px", val: "10px" },
                                        { label: "16px", val: "16px" },
                                        { label: "22px", val: "22px" }
                                    ]
                                    delegate: ActionPill {
                                        required property var modelData
                                        label: modelData.label
                                        active: root.cfgGet("appearance", "card_radius", "") === modelData.val
                                        onClicked: root.runAction(["--card-radius", modelData.val], "Card radius -> " + modelData.label)
                                    }
                                }
                                Text { text: "Font:"; color: theme.textMuted; font.family: theme.fontBody; font.pixelSize: 12 }
                                Repeater {
                                    model: [
                                        { label: "0.9x", val: "0.9" },
                                        { label: "1.0x", val: "1.0" },
                                        { label: "1.15x", val: "1.15" }
                                    ]
                                    delegate: ActionPill {
                                        required property var modelData
                                        label: modelData.label
                                        active: Math.abs(parseFloat(root.cfgGet("appearance", "font_scale", 1.0)) - parseFloat(modelData.val)) < 0.02
                                        onClicked: root.runAction(["--studio-set", "font_scale", modelData.val], "Font scale -> " + modelData.label)
                                    }
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8
                                Text { text: "Bar Height:"; color: theme.textMuted; font.family: theme.fontBody; font.pixelSize: 12 }
                                Repeater {
                                    model: ["28", "32", "38"]
                                    delegate: ActionPill {
                                        required property string modelData
                                        label: modelData + "px"
                                        active: String(root.cfgGet("appearance", "bar_height", 32)) === modelData
                                        onClicked: root.runAction(["--studio-set", "bar_height", modelData], "Bar height -> " + modelData + "px")
                                    }
                                }
                                Text { text: "Position:"; color: theme.textMuted; font.family: theme.fontBody; font.pixelSize: 12 }
                                Repeater {
                                    model: [
                                        { label: "Top", val: "top" },
                                        { label: "Bottom", val: "bottom" }
                                    ]
                                    delegate: ActionPill {
                                        required property var modelData
                                        label: modelData.label
                                        active: String(root.cfgGet("appearance", "bar_position", "top")) === modelData.val
                                        onClicked: root.runAction(["--studio-set", "bar_position", JSON.stringify(modelData.val)], "Bar position -> " + modelData.label)
                                    }
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8
                                Text { text: "Shadow:"; color: theme.textMuted; font.family: theme.fontBody; font.pixelSize: 12 }
                                Repeater {
                                    model: [
                                        { label: "Flat", val: "0.0" },
                                        { label: "Soft", val: "0.5" },
                                        { label: "Normal", val: "1.0" },
                                        { label: "Deep", val: "1.4" }
                                    ]
                                    delegate: ActionPill {
                                        required property var modelData
                                        label: modelData.label
                                        active: Math.abs(parseFloat(root.cfgGet("appearance", "shadow_intensity", 1.0)) - parseFloat(modelData.val)) < 0.05
                                        onClicked: root.runAction(["--studio-set", "shadow_intensity", modelData.val], "Shadow -> " + modelData.label)
                                    }
                                }
                                Text { text: "Anim:"; color: theme.textMuted; font.family: theme.fontBody; font.pixelSize: 12 }
                                Repeater {
                                    model: [
                                        { label: "Off", val: "0.0" },
                                        { label: "Fast", val: "0.5" },
                                        { label: "Normal", val: "1.0" },
                                        { label: "Rich", val: "1.4" }
                                    ]
                                    delegate: ActionPill {
                                        required property var modelData
                                        label: modelData.label
                                        active: Math.abs(parseFloat(root.cfgGet("appearance", "animation_scale", 1.0)) - parseFloat(modelData.val)) < 0.05
                                        onClicked: root.runAction(["--studio-set", "animation_scale", modelData.val], "Animation -> " + modelData.label)
                                    }
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8
                                Text { text: "Custom Accent:"; color: theme.textMuted; font.family: theme.fontBody; font.pixelSize: 12 }
                                ActionPill {
                                    label: "Auto"
                                    active: String(root.cfgGet("appearance", "accent_override", "")) === ""
                                    onClicked: root.runAction(["--studio-set", "accent_override", "\"\""], "Accent -> Palette Default")
                                }
                                Repeater {
                                    model: ["#8B7CFF", "#55C7FF", "#FF7EDB", "#54D6A0", "#FFC76A", "#FF657A", "#39FF84"]
                                    delegate: Rectangle {
                                        required property string modelData
                                        readonly property bool isCur: String(root.cfgGet("appearance", "accent_override", "")).toUpperCase() === modelData
                                        width: 24; height: 24
                                        radius: theme.pillRadiusPx
                                        color: Qt.color(modelData)
                                        border.width: isCur ? 3 : 1
                                        border.color: isCur ? theme.textPrimary : theme.borderSubtle
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.runAction(["--studio-set", "accent_override", JSON.stringify(modelData)], "Accent -> " + modelData)
                                        }
                                    }
                                }
                                Item { Layout.fillWidth: true }
                                ActionPill {
                                    label: "Save Preview Anchor"
                                    accentStyle: true
                                    onClicked: root.runAction(["--studio-preview-start"], "Saved preview restore snapshot")
                                }
                                ActionPill {
                                    label: "Cancel / Revert"
                                    onClicked: root.runAction(["--studio-cancel"], "Reverted to saved preview snapshot")
                                }
                                ActionPill {
                                    label: "Reset"
                                    onClicked: root.runAction(["--studio-reset"], "Reset Theme Studio tokens")
                                }
                            }

                            SectionTitle { text: "WAYBAR MODULES & OUTPUT SCOPE" }
                            ToggleCard {
                                title: "Show Bar on Primary / Active Monitor Only"
                                subtitle: "Restricts Waybar output to focused monitor instead of spanning all displays"
                                checked: Boolean(root.cfgGet("appearance", "bar_primary_only", false))
                                onToggled: root.runAction(["--studio-set", "bar_primary_only", root.cfgGet("appearance", "bar_primary_only", false) ? "false" : "true"], "Updated monitor scope")
                            }
                            Flow {
                                Layout.fillWidth: true
                                spacing: 7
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
                                    delegate: ActionPill {
                                        required property var modelData
                                        readonly property var hid: root.cfgGet("appearance", "bar_hidden_modules", []) || []
                                        label: (hid.indexOf(modelData.id) >= 0 ? "✕ " : "✓ ") + modelData.label
                                        active: hid.indexOf(modelData.id) < 0
                                        onClicked: root.runAction(["--toggle-bar-module", modelData.id], "Toggled " + modelData.label)
                                    }
                                }
                            }
                        }

                        // ====================================================
                        // TAB 3: GENERAL & HUD
                        // ====================================================
                        ColumnLayout {
                            visible: root.activeTab === "general"
                            Layout.fillWidth: true
                            spacing: 8

                            SectionTitle { text: "CLOCK & WEATHER" }
                            ToggleCard {
                                title: "24-Hour Clock Format"
                                subtitle: "Updates Waybar clock pill and synced Lockscreen clock"
                                checked: Boolean(root.cfgGet("clock", "format_24h", false))
                                onToggled: root.runAction(["--toggle", "clock.format_24h"], "Toggled 24h clock")
                            }
                            ToggleCard {
                                title: "Fahrenheit Temperature Unit (°F)"
                                subtitle: "Toggle between Metric (°C) and Imperial (°F)"
                                checked: root.cfgGet("weather", "unit", "celsius") === "fahrenheit"
                                onToggled: root.runAction(["--toggle-weather-unit"], "Updated weather unit")
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                height: 50
                                radius: 12
                                color: theme.cardBg
                                border.width: 1
                                border.color: theme.borderSubtle
                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 14
                                    anchors.rightMargin: 14
                                    spacing: 10
                                    Text {
                                        text: "Weather City:"
                                        color: theme.textPrimary
                                        font.family: theme.fontBody
                                        font.pixelSize: 13
                                        font.bold: true
                                    }
                                    Rectangle {
                                        Layout.fillWidth: true
                                        height: 32
                                        radius: 8
                                        color: theme.sidebarBg
                                        border.width: 1
                                        border.color: cityInput.activeFocus ? theme.accent : theme.borderSubtle
                                        TextInput {
                                            id: cityInput
                                            anchors.fill: parent
                                            anchors.leftMargin: 10
                                            anchors.rightMargin: 10
                                            verticalAlignment: TextInput.AlignVCenter
                                            color: theme.textPrimary
                                            font.family: theme.fontUI
                                            font.pixelSize: 12
                                            text: root.cfgGet("weather", "city", "")
                                        }
                                    }
                                    ActionPill {
                                        label: "Save City"
                                        accentStyle: true
                                        onClicked: root.runAction(["--set", "weather.city", JSON.stringify(cityInput.text.trim())], "Saved weather city")
                                    }
                                }
                            }

                            SectionTitle { text: "POMODORO & FOCUS AUTOMATION" }
                            ToggleCard {
                                title: "Pomodoro Auto-DND"
                                subtitle: "Automatically enable Do Not Disturb when Focus timer starts"
                                checked: Boolean(root.cfgGet("pomodoro", "auto_dnd", false))
                                onToggled: root.runAction(["--toggle", "pomodoro.auto_dnd"], "Toggled Pomodoro Auto-DND")
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 10
                                Repeater {
                                    model: [
                                        { kind: "focus", label: "Focus (min)", val: root.cfgGet("pomodoro", "focus_min", 25), step: 5 },
                                        { kind: "short", label: "Short Break", val: root.cfgGet("pomodoro", "short_break_min", 5), step: 1 },
                                        { kind: "long",  label: "Long Break",  val: root.cfgGet("pomodoro", "long_break_min", 15), step: 5 }
                                    ]
                                    delegate: Rectangle {
                                        id: pomoBox
                                        required property var modelData
                                        Layout.fillWidth: true
                                        height: 54
                                        radius: 12
                                        color: theme.cardBg
                                        border.width: 1
                                        border.color: theme.borderSubtle
                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 12
                                            anchors.rightMargin: 12
                                            Text {
                                                text: pomoBox.modelData.label
                                                color: theme.textPrimary
                                                font.family: theme.fontBody
                                                font.pixelSize: 12
                                                font.bold: true
                                                Layout.fillWidth: true
                                            }
                                            ActionPill {
                                                label: "-"
                                                onClicked: root.runAction(["--step-pomo", pomoBox.modelData.kind, String(-pomoBox.modelData.step)], "Updated Pomodoro")
                                            }
                                            Text {
                                                text: String(pomoBox.modelData.val)
                                                color: theme.accent
                                                font.family: theme.fontUI
                                                font.pixelSize: 13
                                                font.bold: true
                                                width: 28
                                                horizontalAlignment: Text.AlignHCenter
                                            }
                                            ActionPill {
                                                label: "+"
                                                onClicked: root.runAction(["--step-pomo", pomoBox.modelData.kind, String(pomoBox.modelData.step)], "Updated Pomodoro")
                                            }
                                        }
                                    }
                                }
                            }

                            SectionTitle { text: "DYNAMIC ISLAND TOASTS" }
                            ToggleCard { title: "Volume Change Toast"; checked: Boolean(root.cfgGet("transients", "volume", true)); onToggled: root.runAction(["--toggle", "transients.volume"], "Updated toast") }
                            ToggleCard { title: "Brightness Change Toast"; checked: Boolean(root.cfgGet("transients", "brightness", true)); onToggled: root.runAction(["--toggle", "transients.brightness"], "Updated toast") }
                            ToggleCard { title: "Charger & Battery Toasts"; checked: Boolean(root.cfgGet("transients", "charger", true)); onToggled: root.runAction(["--toggle", "transients.charger"], "Updated toast") }
                            ToggleCard { title: "Notification Popups in Island"; checked: Boolean(root.cfgGet("transients", "notification", true)); onToggled: root.runAction(["--toggle", "transients.notification"], "Updated toast") }

                            SectionTitle { text: "CALENDAR, NOTIFICATIONS & DOCK" }
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8
                                Text { text: "Holiday Country:"; color: theme.textMuted; font.family: theme.fontBody; font.pixelSize: 12 }
                                Repeater {
                                    model: ["IN", "US", "UK", "CA", "AU", "DE", "JP", "SG"]
                                    delegate: ActionPill {
                                        required property string modelData
                                        readonly property var curList: root.cfgGet("calendar", "holiday_countries", ["IN"]) || []
                                        label: modelData
                                        active: curList.indexOf(modelData) >= 0
                                        onClicked: root.runAction(["--set", "calendar.holiday_countries", JSON.stringify([modelData])], "Holiday country -> " + modelData)
                                    }
                                }
                            }
                            ToggleCard {
                                title: "Telugu & AP/Telangana Regional Festivals"
                                subtitle: "Show Ugadi, Sankranti, Vinayaka Chavithi & regional dates in Calendar"
                                checked: Boolean(root.cfgGet("calendar", "holidays_telugu", true))
                                onToggled: root.runAction(["--toggle", "calendar.holidays_telugu"], "Toggled Telugu festivals")
                            }
                            ToggleCard {
                                title: "Smart OTP Extraction in Notifications"
                                subtitle: "Adds 1-click Copy OTP chip to verification alerts"
                                checked: Boolean(root.cfgGet("notifications", "extract_otp", true))
                                onToggled: root.runAction(["--toggle", "notifications.extract_otp"], "Toggled OTP extraction")
                            }
                            ToggleCard {
                                title: "Floating Bottom App Dock (Optional)"
                                subtitle: "Displays a lightweight pinned & running window dock on workspace edge"
                                checked: Boolean(root.cfgGet("dock", "enabled", false))
                                onToggled: root.runAction(["--toggle-dock"], "Toggled Floating Dock")
                            }

                            SectionTitle { text: "MILKYWAY AI ASSISTANT" }
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8
                                Text { text: "Provider:"; color: theme.textMuted; font.family: theme.fontBody; font.pixelSize: 12 }
                                Repeater {
                                    model: ["auto", "ollama", "gemini", "claude"]
                                    delegate: ActionPill {
                                        required property string modelData
                                        label: modelData
                                        active: String(root.cfgGet("ai", "provider", "auto")) === modelData
                                        onClicked: root.runAction(["--set", "ai.provider", JSON.stringify(modelData)], "AI provider -> " + modelData)
                                    }
                                }
                            }
                            Rectangle {
                                Layout.fillWidth: true
                                height: 48
                                radius: theme.subRadiusPx
                                color: theme.cardBg
                                border.width: theme.ctrlBorderPx
                                border.color: theme.borderSubtle
                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 14; anchors.rightMargin: 14
                                    spacing: 10
                                    Text { text: "Ollama Model:"; color: theme.textPrimary; font.family: theme.fontBody; font.pixelSize: 12; font.bold: true }
                                    Rectangle {
                                        Layout.fillWidth: true; height: 30
                                        radius: theme.subRadiusPx
                                        color: theme.sidebarBg
                                        border.width: 1
                                        border.color: ollamaInput.activeFocus ? theme.borderActive : theme.borderSubtle
                                        TextInput {
                                            id: ollamaInput
                                            anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10
                                            verticalAlignment: TextInput.AlignVCenter
                                            color: theme.textPrimary
                                            font.family: theme.fontUI; font.pixelSize: 12
                                            text: String(root.cfgGet("ai", "ollama_model", "qwen2.5:7b"))
                                        }
                                    }
                                    ActionPill {
                                        label: "Save Model"
                                        accentStyle: true
                                        onClicked: root.runAction(["--set", "ai.ollama_model", JSON.stringify(ollamaInput.text.trim() || "qwen2.5:7b")], "Saved Ollama model")
                                    }
                                }
                            }
                        }

                        // ====================================================
                        // TAB 4: LOCKSCREEN & IDLE
                        // ====================================================
                        ColumnLayout {
                            visible: root.activeTab === "lock"
                            Layout.fillWidth: true
                            spacing: 10

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8
                                ActionPill { label: "󰌾 Preview Lock Screen"; accentStyle: true; onClicked: root.runAction(["--lock-preview"], "Launching lock preview...") }
                                ActionPill { label: "󰀄 Change Avatar (~/.face)"; onClicked: root.runAction(["--lock-avatar"], "Opening avatar picker...") }
                                ActionPill { label: "↺ Reset Avatar"; onClicked: root.runAction(["--lock-avatar-reset"], "Reset avatar") }
                            }

                            SectionTitle { text: "BACKEND & THEME" }
                            RowLayout {
                                spacing: 8
                                Text { text: "Backend:"; color: theme.textMuted; font.family: theme.fontBody; font.pixelSize: 12; width: 90 }
                                ActionPill { label: "Quickshell (Glass)"; active: root.lockGet("backend", "quickshell") === "quickshell"; onClicked: root.runAction(["--lock-set", "backend", "quickshell"], "Lock backend -> Quickshell") }
                                ActionPill { label: "Hyprlock"; active: root.lockGet("backend", "quickshell") === "hyprlock"; onClicked: root.runAction(["--lock-set", "backend", "hyprlock"], "Lock backend -> Hyprlock") }
                            }
                            RowLayout {
                                spacing: 8
                                Text { text: "Palette:"; color: theme.textMuted; font.family: theme.fontBody; font.pixelSize: 12; width: 90 }
                                ActionPill { label: "Match Waybar"; active: root.lockGet("theme", "waybar") === "waybar"; onClicked: root.runAction(["--lock-set", "theme", "waybar"], "Lock palette -> Waybar") }
                                ActionPill { label: "Galaxy Purple"; active: root.lockGet("theme", "waybar") === "purple"; onClicked: root.runAction(["--lock-set", "theme", "purple"], "Lock palette -> Purple") }
                                ActionPill { label: "Cosmic Blue"; active: root.lockGet("theme", "waybar") === "blue"; onClicked: root.runAction(["--lock-set", "theme", "blue"], "Lock palette -> Blue") }
                            }
                            RowLayout {
                                spacing: 8
                                Text { text: "Clock Style:"; color: theme.textMuted; font.family: theme.fontBody; font.pixelSize: 12; width: 90 }
                                ActionPill { label: "Minimal"; active: root.lockGet("clock_style", "minimal") === "minimal"; onClicked: root.runAction(["--lock-set", "clock_style", "minimal"], "Clock -> Minimal") }
                                ActionPill { label: "Split"; active: root.lockGet("clock_style", "minimal") === "split"; onClicked: root.runAction(["--lock-set", "clock_style", "split"], "Clock -> Split") }
                                ActionPill { label: "Compact"; active: root.lockGet("clock_style", "minimal") === "compact"; onClicked: root.runAction(["--lock-set", "clock_style", "compact"], "Clock -> Compact") }
                                ActionPill { label: "Ring"; active: root.lockGet("clock_style", "minimal") === "ring"; onClicked: root.runAction(["--lock-set", "clock_style", "ring"], "Clock -> Ring") }
                            }
                            RowLayout {
                                spacing: 8
                                Text { text: "Blur & BG:"; color: theme.textMuted; font.family: theme.fontBody; font.pixelSize: 12; width: 90 }
                                ActionPill { label: "Soft"; active: root.lockGet("blur_level", "balanced") === "soft"; onClicked: root.runAction(["--lock-set", "blur_level", "soft"], "Blur -> Soft") }
                                ActionPill { label: "Balanced"; active: root.lockGet("blur_level", "balanced") === "balanced"; onClicked: root.runAction(["--lock-set", "blur_level", "balanced"], "Blur -> Balanced") }
                                ActionPill { label: "Deep"; active: root.lockGet("blur_level", "balanced") === "deep"; onClicked: root.runAction(["--lock-set", "blur_level", "deep"], "Blur -> Deep") }
                                ActionPill { label: "Wallpaper BG"; active: root.lockGet("background", "wallpaper") === "wallpaper"; onClicked: root.runAction(["--lock-set", "background", "wallpaper"], "Lock BG -> Wallpaper") }
                                ActionPill { label: "Blurred Shot"; active: root.lockGet("background", "wallpaper") === "screenshot"; onClicked: root.runAction(["--lock-set", "background", "screenshot"], "Lock BG -> Screenshot") }
                            }

                            SectionTitle { text: "IDLE TIMEOUTS & INHIBITION" }
                            RowLayout {
                                spacing: 8
                                ActionPill { label: "Short (3m Lock)"; active: root.lockGet("idle_preset", "balanced") === "short"; onClicked: root.runAction(["--lock-idle", "short"], "Idle -> Short") }
                                ActionPill { label: "Balanced (5m Lock)"; active: root.lockGet("idle_preset", "balanced") === "balanced"; onClicked: root.runAction(["--lock-idle", "balanced"], "Idle -> Balanced") }
                                ActionPill { label: "Relaxed (10m Lock)"; active: root.lockGet("idle_preset", "balanced") === "relaxed"; onClicked: root.runAction(["--lock-idle", "relaxed"], "Idle -> Relaxed") }
                            }
                            ToggleCard { title: "Inhibit Idle on Fullscreen Window"; checked: Boolean(root.cfgGet("idle", "inhibit_on_fullscreen", true)); onToggled: root.runAction(["--toggle", "idle.inhibit_on_fullscreen"], "Updated idle inhibit") }
                            ToggleCard { title: "Inhibit Idle on Active Media Playback"; checked: Boolean(root.cfgGet("idle", "inhibit_on_media", true)); onToggled: root.runAction(["--toggle", "idle.inhibit_on_media"], "Updated idle inhibit") }

                            SectionTitle { text: "LOCKSCREEN WIDGETS & PRIVACY" }
                            ToggleCard { title: "Show Time-of-Day Greeting"; checked: Boolean(root.lockGet("show_greeting", true)); onToggled: root.runAction(["--lock-toggle", "show_greeting"], "Updated lockscreen") }
                            ToggleCard { title: "Show Now Playing Media Pill"; checked: Boolean(root.lockGet("show_media", true)); onToggled: root.runAction(["--lock-toggle", "show_media"], "Updated lockscreen") }
                            ToggleCard { title: "Show Weather & Notifications"; checked: Boolean(root.lockGet("show_weather", true)); onToggled: root.runAction(["--lock-toggle", "show_weather"], "Updated lockscreen") }
                            ToggleCard { title: "Hide Notification Bodies While Locked"; checked: Boolean(root.lockGet("notif_privacy", false)); onToggled: root.runAction(["--lock-toggle", "notif_privacy"], "Updated lockscreen") }
                            ToggleCard { title: "Strict Privacy (Hide Counts & Next Event)"; checked: Boolean(root.lockGet("strict_privacy", false)); onToggled: root.runAction(["--lock-toggle", "strict_privacy"], "Updated lockscreen") }
                            ToggleCard { title: "Auto-Mute Microphone on Lock"; checked: Boolean(root.lockGet("mute_mic_on_lock", false)); onToggled: root.runAction(["--lock-toggle", "mute_mic_on_lock"], "Updated lockscreen") }
                            ToggleCard { title: "Fingerprint Authentication (when supported)"; checked: Boolean(root.lockGet("fingerprint", true)); onToggled: root.runAction(["--lock-toggle", "fingerprint"], "Updated lockscreen") }
                        }

                        // ====================================================
                        // TAB 5: PRIVACY & CALLS
                        // ====================================================
                        ColumnLayout {
                            visible: root.activeTab === "privacy"
                            Layout.fillWidth: true
                            spacing: 8

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 10
                                ActionPill {
                                    label: root.st.privacy_active ? "󰒃 Meeting Privacy: ACTIVE (Click to Disable)" : "󰒃 Enable Meeting & Screen-Share Privacy"
                                    active: Boolean(root.st.privacy_active)
                                    accentStyle: !root.st.privacy_active
                                    onClicked: root.runAction(["--privacy-toggle"], "Toggled Meeting Privacy")
                                }
                                ActionPill {
                                    label: "󰍬 Fix Video-Call Audio"
                                    accentStyle: true
                                    onClicked: root.runAction(["--fix-call-audio"], "Applied Call Audio fix")
                                }
                            }
                            Rectangle {
                                Layout.fillWidth: true
                                height: 38
                                radius: theme.subRadiusPx
                                color: theme.cardBg
                                border.width: theme.ctrlBorderPx
                                border.color: theme.borderSubtle
                                RowLayout {
                                    anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12; spacing: 14
                                    Text {
                                        text: "Camera Sensor: " + (root.st.privacy_status && root.st.privacy_status.cam ? "IN USE" : "Idle")
                                        color: root.st.privacy_status && root.st.privacy_status.cam ? theme.amber : theme.textMuted
                                        font.family: theme.fontUI; font.pixelSize: 11; font.bold: true
                                    }
                                    Text {
                                        text: "Mic Capture: " + (root.st.privacy_status && root.st.privacy_status.mic ? "ACTIVE" : "Idle")
                                        color: root.st.privacy_status && root.st.privacy_status.mic ? theme.amber : theme.textMuted
                                        font.family: theme.fontUI; font.pixelSize: 11; font.bold: true
                                    }
                                    Text {
                                        text: root.st.privacy_status && root.st.privacy_status.summary ? ("Status: " + root.st.privacy_status.summary) : ""
                                        color: theme.textMuted
                                        font.family: theme.fontUI; font.pixelSize: 11
                                        elide: Text.ElideRight; Layout.fillWidth: true
                                    }
                                }
                            }

                            SectionTitle { text: "AUTOMATION RULES" }
                            ToggleCard { title: "Auto-Enable Privacy on Screen Share"; subtitle: "Activates DND + preview shield when OBS/Browser shares screen"; checked: Boolean(root.cfgGet("privacy", "auto_meeting_on_share", true)); onToggled: root.runAction(["--toggle", "privacy.auto_meeting_on_share"], "Updated privacy") }
                            ToggleCard { title: "Auto-Close Open Popups on Call Start"; checked: Boolean(root.cfgGet("privacy", "auto_close_popups", true)); onToggled: root.runAction(["--toggle", "privacy.auto_close_popups"], "Updated privacy") }
                            ToggleCard { title: "Shield Notification & Clipboard Previews"; checked: Boolean(root.cfgGet("privacy", "shield_previews", true)); onToggled: root.runAction(["--toggle", "privacy.shield_previews"], "Updated privacy") }
                            ToggleCard { title: "Redact Sensitive Apps (Password Managers)"; checked: Boolean(root.cfgGet("privacy", "redact_sensitive_apps", true)); onToggled: root.runAction(["--toggle", "privacy.redact_sensitive_apps"], "Updated privacy") }
                            ToggleCard { title: "Auto-Enable Privacy During Calendar Calls"; checked: Boolean(root.cfgGet("privacy", "auto_on_calendar_meet", false)); onToggled: root.runAction(["--toggle", "privacy.auto_on_calendar_meet"], "Updated privacy") }
                            ToggleCard { title: "Restore Bluetooth Audio After Calls"; checked: Boolean(root.cfgGet("privacy", "bt_auto_restore", true)); onToggled: root.runAction(["--toggle", "privacy.bt_auto_restore"], "Updated privacy") }
                        }

                        // ====================================================
                        // TAB 6: KEYBINDS
                        // ====================================================
                        ColumnLayout {
                            visible: root.activeTab === "keybinds"
                            Layout.fillWidth: true
                            spacing: 10

                            Rectangle {
                                Layout.fillWidth: true
                                height: 40
                                radius: 10
                                color: theme.cardBg
                                border.width: 1
                                border.color: kbFilterInput.activeFocus ? theme.accent : theme.borderSubtle
                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 12
                                    anchors.rightMargin: 12
                                    spacing: 8
                                    Text { text: "󰍉"; color: theme.textMuted; font.family: theme.fontUI; font.pixelSize: 14 }
                                    TextInput {
                                        id: kbFilterInput
                                        Layout.fillWidth: true
                                        color: theme.textPrimary
                                        font.family: theme.fontUI
                                        font.pixelSize: 12
                                        onTextChanged: root.keybindFilter = text.toLowerCase().trim()
                                        Text {
                                            visible: kbFilterInput.text === ""
                                            text: "Filter Hyprland keybindings (e.g. Super, workspace, lock, screenshot)..."
                                            color: theme.textMuted
                                            font.family: theme.fontBody
                                            font.pixelSize: 12
                                        }
                                    }
                                }
                            }

                            Repeater {
                                model: (root.st.keybinds || []).filter(k =>
                                    root.keybindFilter === ""
                                    || k.keys.toLowerCase().includes(root.keybindFilter)
                                    || k.action.toLowerCase().includes(root.keybindFilter)
                                )
                                delegate: Rectangle {
                                    id: kbRow
                                    required property var modelData
                                    Layout.fillWidth: true
                                    height: 38
                                    radius: 10
                                    color: theme.cardBg
                                    border.width: 1
                                    border.color: theme.borderSubtle

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 12
                                        anchors.rightMargin: 12
                                        spacing: 12
                                        Rectangle {
                                            Layout.preferredWidth: 165
                                            height: 24
                                            radius: 6
                                            color: Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.16)
                                            Text {
                                                anchors.centerIn: parent
                                                text: kbRow.modelData.keys
                                                color: theme.accent
                                                font.family: theme.fontUI
                                                font.pixelSize: 11
                                                font.bold: true
                                            }
                                        }
                                        Text {
                                            text: kbRow.modelData.action
                                            color: theme.textPrimary
                                            font.family: theme.fontUI
                                            font.pixelSize: 12
                                            elide: Text.ElideRight
                                            Layout.fillWidth: true
                                        }
                                        ActionPill {
                                            label: "Copy"
                                            onClicked: root.runAction(["--copy-text", kbRow.modelData.keys + " -> " + kbRow.modelData.action], "Copied binding to clipboard")
                                        }
                                    }
                                }
                            }
                        }

                        // ====================================================
                        // TAB 7: SYSTEM & SERVICES
                        // ====================================================
                        ColumnLayout {
                            visible: root.activeTab === "system"
                            Layout.fillWidth: true
                            spacing: 10

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8
                                ActionPill { label: "󰆓 Create Snapshot"; accentStyle: true; onClicked: root.runAction(["--snapshot-create", "manual"], "Created snapshot") }
                                ActionPill { label: "󰆓 Export Backup"; onClicked: root.runAction(["--export-snapshot"], "Exported snapshot to ~/Milkyway-Shell-Backups") }
                                ActionPill { label: "󰚰 Update System & Shell"; onClicked: root.runAction(["--run-update"], "Opened updater terminal") }
                                ActionPill { label: "󰓦 Doctor --lint"; onClicked: root.runAction(["--run-doctor"], "Opened diagnostics terminal") }
                                ActionPill { label: "󰁪 Doctor --fix"; onClicked: root.runAction(["--run-doctor-fix"], "Opened recovery terminal") }
                                ActionPill { label: "󰑓 Restart Target"; onClicked: root.runAction(["--restart-shell"], "Restarted waybar-shell.target") }
                            }

                            SectionTitle { text: "CONFIGURATION SNAPSHOTS" }
                            Repeater {
                                model: root.st.snapshots || []
                                delegate: Rectangle {
                                    id: snapRow
                                    required property var modelData
                                    Layout.fillWidth: true
                                    height: 40
                                    radius: theme.subRadiusPx
                                    color: theme.cardBg
                                    border.width: theme.ctrlBorderPx
                                    border.color: theme.borderSubtle
                                    RowLayout {
                                        anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12; spacing: 10
                                        Text {
                                            text: snapRow.modelData.name
                                            color: theme.textPrimary; font.family: theme.fontUI; font.pixelSize: 12
                                            elide: Text.ElideRight; Layout.fillWidth: true
                                        }
                                        Text {
                                            text: snapRow.modelData.label || "manual"
                                            color: theme.textMuted; font.family: theme.fontUI; font.pixelSize: 11
                                        }
                                        ActionPill {
                                            label: "Restore"
                                            onClicked: root.runAction(["--snapshot-restore", snapRow.modelData.name], "Restored snapshot " + snapRow.modelData.name)
                                        }
                                    }
                                }
                            }

                            SectionTitle { text: "SYSTEMD USER SERVICES" }

                            Repeater {
                                model: root.st.services || []
                                delegate: Rectangle {
                                    id: svcRow
                                    required property var modelData
                                    Layout.fillWidth: true
                                    height: 44
                                    radius: theme.subRadiusPx
                                    color: theme.cardBg
                                    border.width: theme.ctrlBorderPx
                                    border.color: theme.borderSubtle
                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 14
                                        anchors.rightMargin: 14
                                        spacing: 10
                                        Text {
                                            text: svcRow.modelData.name
                                            color: theme.textPrimary
                                            font.family: theme.fontUI
                                            font.pixelSize: 12
                                            Layout.fillWidth: true
                                        }
                                        Text {
                                            text: svcRow.modelData.state
                                            color: svcRow.modelData.active ? theme.green : theme.amber
                                            font.family: theme.fontUI
                                            font.pixelSize: 12
                                            font.bold: true
                                        }
                                        ActionPill {
                                            label: "Restart"
                                            onClicked: root.runAction(["--service-restart", svcRow.modelData.name], "Restarted " + svcRow.modelData.name)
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
