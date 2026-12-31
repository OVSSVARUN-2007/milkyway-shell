// shell.qml — Milkyway Settings Studio v9 (15 logical categories, searchable, Design System v9).
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "design-system" as DS
import "components" as MW

ShellRoot {
    id: root

    readonly property string settingsDir: Quickshell.env("MILKYWAY_SETTINGS_DIR") || (Quickshell.env("HOME") + "/.config/settings")
    property string activeTab: {
        const t = Quickshell.env("MILKYWAY_SETTINGS_TAB") || "appearance";
        if (t === "wallpapers") return "appearance";
        if (t === "lock") return "lockscreen";
        if (t === "keybinds" || t === "general") return "desktop";
        return t;
    }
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
    property var tabHistory: ["appearance"]
    property int tabHistIdx: 0

    function navigateTo(tabId) {
        if (!tabId || tabId === activeTab) return;
        const cut = tabHistory.slice(0, tabHistIdx + 1);
        cut.push(tabId);
        tabHistory = cut;
        tabHistIdx = cut.length - 1;
        activeTab = tabId;
        if (mainFlick) mainFlick.contentY = 0;
    }

    function goBack() {
        if (tabHistIdx > 0) {
            tabHistIdx -= 1;
            activeTab = tabHistory[tabHistIdx];
            if (mainFlick) mainFlick.contentY = 0;
        }
    }

    function goForward() {
        if (tabHistIdx + 1 < tabHistory.length) {
            tabHistIdx += 1;
            activeTab = tabHistory[tabHistIdx];
            if (mainFlick) mainFlick.contentY = 0;
        }
    }

    readonly property var navItems: [
        { id: "appearance",     label: "Appearance",         sub: "Light/Dark scheme, surface translucency, palettes & wallpapers", icon: "󰏘", tint: "#2DD4BF", keywords: "theme palette accent appearance light dark auto clear tinted minimal wallpaper gallery favorites day night radius motion" },
        { id: "desktop",        label: "Desktop & Shelf",    sub: "Command Shelf dock, StandBy widgets & keybindings",              icon: "󰍹", tint: "#E5A95C", keywords: "dock standby widgets overview keybind shortcut super workspace" },
        { id: "waybar",         label: "Status Rail",        sub: "Top/bottom rail height, scale, monitor scope & modules",         icon: "󰕮", tint: "#2DD4BF", keywords: "waybar top bottom height scale font monitor primary modules tray cpu clock weather menu bar" },
        { id: "launcher",       label: "Launcher Tabs",      sub: "Add/remove tabs, Exam-Safe Code isolation & custom tabs",        icon: "󰓩", tint: "#88C0D0", keywords: "launcher spotlight tabs custom exam hide code all ai apps files clip emoji windows notes history hints" },
        { id: "control_center", label: "Console Sheet",      sub: "Popover engine, telemetry OSD & quick controls",                 icon: "󰒓", tint: "#94A3B8", keywords: "control center quickshell eww osd hud timeout codec device quick settings" },
        { id: "notifications",  label: "Notifications",      sub: "OTP extraction, telemetry toasts & muted applications",          icon: "󰂚", tint: "#F87171", keywords: "notifications otp dnd toast volume brightness charger muted apps privacy" },
        { id: "media",          label: "Audio Deck",         sub: "Now Playing cassette controls, timer & synced lyrics",           icon: "󰎈", tint: "#4ADE80", keywords: "media player spotify mpris cava lyrics remaining shuffle repeat sound" },
        { id: "lockscreen",     label: "Lock Screen",        sub: "Wallpaper blur mode, clock layout, avatar & idle timers",        icon: "󰌾", tint: "#E5A95C", keywords: "lockscreen quickshell hyprlock sharp blur clock avatar idle inhibit dpms grace clear" },
        { id: "hardware",       label: "Telemetry & Power",  sub: "Live CPU/RAM/GPU/Battery telemetry, polling, Pomodoro & region", icon: "󰍛", tint: "#4ADE80", keywords: "hardware battery cpu ram gpu temp health polling interval pomodoro focus holiday region telugu" },
        { id: "network",        label: "Wi-Fi & Weather",    sub: "Wi-Fi, Bluetooth, VPN telemetry & live Weather provider",        icon: "󰤨", tint: "#2DD4BF", keywords: "network wifi bluetooth vpn weather city celsius fahrenheit metno openmeteo wttr" },
        { id: "privacy",        label: "Privacy & Security", sub: "Camera/mic sensors, Meeting Shield, PAM stack & unlock audit",   icon: "󰒃", tint: "#E5A95C", keywords: "privacy security camera mic screen share redact bluetooth pam fingerprint fido2 alt+p audit" },
        { id: "intelligence",   label: "Milkyway Intelligence", sub: "DSA Code Engine, 2D plotting, AI providers & Ollama",         icon: "󰚩", tint: "#2DD4BF", keywords: "intelligence ai gemini claude openai ollama code c++ python java math plot ocr contextual" },
        { id: "extensions",     label: "Extensions",         sub: "Manifest-validated plugins & scoped IPC sandbox",                icon: "󰏖", tint: "#E5A95C", keywords: "extension plugin manifest permissions sandbox" },
        { id: "system",         label: "System & Snapshots", sub: "Preview/Apply/Rollback, snapshots, milkywayd & services",        icon: "󰣖", tint: "#94A3B8", keywords: "system snapshot backup restore preview apply cancel rollback service daemon doctor update general" },
        { id: "about",          label: "About Meridian",     sub: "Version v8.0.5, schema & diagnostics paths",                     icon: "󰋼", tint: "#2DD4BF", keywords: "about milkyway version schema kernel hostname repo config diagnostics" }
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
            let t = tabName || "appearance";
            if (t === "wallpapers") t = "appearance";
            else if (t === "lock") t = "lockscreen";
            else if (t === "keybinds" || t === "general") t = "desktop";
            root.activeTab = t;
            root.reloadState();
        }
        function reload(): void { root.reloadState(); }
    }

    Component.onCompleted: reloadState()

    // Reusable clean primitives delegating to Milkyway.Components
    component SectionHeader: MW.MWSectionHeader {}
    component GroupedCard: MW.MWCard {
        default property alias rows: gcol.data
        Layout.fillWidth: true
        implicitHeight: gcol.implicitHeight
        radius: DS.Tokens.radiusCard
        ColumnLayout {
            id: gcol
            anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
            spacing: 0
        }
    }
    component RowDivider: Rectangle {
        Layout.fillWidth: true; Layout.leftMargin: 16; Layout.rightMargin: 16
        height: 1; color: DS.Tokens.borderHairline
    }
    component SettingRow: MW.MWSettingRow {}
    component PillButton: Item {
        id: pwrap
        property string label: ""
        property bool active: false
        property bool primaryStyle: false
        signal clicked()
        implicitWidth: innerBtn.implicitWidth
        implicitHeight: innerBtn.implicitHeight
        MW.MWButton {
            id: innerBtn
            text: pwrap.label
            selected: pwrap.active
            variant: pwrap.primaryStyle ? "primary" : "secondary"
            heightPx: 30
            onClicked: pwrap.clicked()
        }
    }
    component SwitchRow: Rectangle {
        id: swrow
        property string title: ""
        property string subtitle: ""
        property bool checked: false
        signal toggled()
        Layout.fillWidth: true
        implicitHeight: subtitle !== "" ? 58 : 48
        color: swMa.containsMouse ? DS.Tokens.bgHover : "transparent"
        Behavior on color { ColorAnimation { duration: DS.Motion.fast } }
        RowLayout {
            anchors.fill: parent; anchors.leftMargin: 16; anchors.rightMargin: 16; spacing: 16
            ColumnLayout {
                Layout.fillWidth: true; spacing: 2
                Text { text: swrow.title; color: DS.Tokens.textPrimary; font.family: DS.Tokens.fontSans; font.pixelSize: DS.Tokens.typeSm; font.weight: Font.DemiBold; elide: Text.ElideRight; Layout.fillWidth: true }
                Text { visible: swrow.subtitle !== ""; text: swrow.subtitle; color: DS.Tokens.textMuted; font.family: DS.Tokens.fontSans; font.pixelSize: DS.Tokens.typeXs; elide: Text.ElideRight; Layout.fillWidth: true }
            }
            MW.MWSwitch { checked: swrow.checked; onToggled: swrow.toggled() }
        }
        MouseArea { id: swMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: swrow.toggled() }
    }

    FloatingWindow {
        id: win
        title: "Milkyway Settings"
        implicitWidth: 1080
        implicitHeight: 730
        minimumSize: Qt.size(880, 580)
        color: DS.Tokens.bgCanvas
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
                // LEFT MERIDIAN INDEX SIDEBAR
                // -------------------------------------------------------------
                Rectangle {
                    Layout.fillHeight: true
                    Layout.preferredWidth: root.width < 880 ? 184 : 228
                    color: DS.Tokens.bgSunken

                    Rectangle {
                        anchors.right: parent.right; anchors.top: parent.top; anchors.bottom: parent.bottom
                        width: 1; color: DS.Tokens.borderHairline
                    }

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 14
                        spacing: 10

                        // Meridian Console Identity Block
                        RowLayout {
                            Layout.fillWidth: true
                            Layout.topMargin: 2
                            Layout.bottomMargin: 2
                            spacing: 8

                            Item {
                                width: 22; height: 22
                                Image {
                                    id: mwLogoImg
                                    anchors.fill: parent
                                    source: "file://" + ((root.st && root.st.repo_dir) ? (root.st.repo_dir + "/assets/icons/milkyway-settings.svg") : (root.settingsDir + "/../assets/icons/milkyway-settings.svg"))
                                    sourceSize: Qt.size(44, 44)
                                    fillMode: Image.PreserveAspectFit
                                    smooth: true
                                    asynchronous: true
                                }
                            }
                            Text {
                                text: "MERIDIAN"
                                color: DS.Tokens.textPrimary
                                font.family: DS.Tokens.fontMono
                                font.pixelSize: 12
                                font.weight: Font.Bold
                                font.letterSpacing: 1.0
                                Layout.fillWidth: true
                            }
                            MW.MWBadge { text: "v" + (root.st.version || "8.0.5"); monospace: true; tone: "accent" }
                        }

                        // Filter Settings Categories
                        MW.MWTextField {
                            Layout.fillWidth: true
                            placeholder: "Filter sections..."
                            onTextEdited: v => root.navFilter = v.toLowerCase().trim()
                        }

                        // 15 Nav Items with Left Accent Indicator Bar
                        Flickable {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            clip: true
                            contentHeight: navCol.implicitHeight
                            boundsBehavior: Flickable.StopAtBounds

                            ColumnLayout {
                                id: navCol
                                width: parent.width
                                spacing: 2
                                Repeater {
                                    model: root.navItems.filter(it =>
                                        root.navFilter === ""
                                        || it.label.toLowerCase().indexOf(root.navFilter) >= 0
                                        || it.sub.toLowerCase().indexOf(root.navFilter) >= 0
                                        || it.keywords.indexOf(root.navFilter) >= 0
                                    )
                                    delegate: Rectangle {
                                        id: navBtn
                                        required property var modelData
                                        readonly property bool isSel: root.activeTab === modelData.id
                                        Layout.fillWidth: true
                                        height: 32
                                        radius: 4
                                        color: isSel ? DS.Tokens.bgElevated : (navMa.containsMouse ? DS.Tokens.bgHover : "transparent")
                                        border.width: isSel ? 1 : 0
                                        border.color: isSel ? DS.Tokens.borderHairline : "transparent"
                                        Behavior on color { ColorAnimation { duration: DS.Motion.fast } }

                                        Rectangle {
                                            visible: navBtn.isSel
                                            anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom
                                            anchors.topMargin: 5; anchors.bottomMargin: 5
                                            width: 3; radius: 1
                                            color: DS.Tokens.accent
                                        }

                                        RowLayout {
                                            anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10; spacing: 9
                                            Text { text: navBtn.modelData.icon; color: navBtn.isSel ? DS.Tokens.accent : DS.Tokens.textMuted; font.family: DS.Tokens.fontMono; font.pixelSize: 13 }
                                            Text { text: navBtn.modelData.label; color: navBtn.isSel ? DS.Tokens.textPrimary : DS.Tokens.textSecondary; font.family: DS.Tokens.fontSans; font.pixelSize: 12; font.weight: navBtn.isSel ? Font.Bold : Font.Medium; Layout.fillWidth: true; elide: Text.ElideRight }
                                        }

                                        MouseArea { id: navMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.navigateTo(navBtn.modelData.id) }
                                    }
                                }
                            }
                        }

                        // Compact Distro Spec Footer
                        MW.MWCard {
                            Layout.fillWidth: true
                            implicitHeight: 46
                            level: 1
                            ColumnLayout {
                                anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10; anchors.topMargin: 6; anchors.bottomMargin: 6; spacing: 2
                                Text { text: root.st.distro ? root.st.distro.pretty : "Linux"; color: DS.Tokens.textPrimary; font.family: DS.Tokens.fontSans; font.pixelSize: 11; font.weight: Font.Bold; elide: Text.ElideRight; Layout.fillWidth: true }
                                Text { text: (root.st.theme || "meridian") + " · " + (root.st.palette || "minimal-dark"); color: DS.Tokens.accent; font.family: DS.Tokens.fontMono; font.pixelSize: 10; elide: Text.ElideRight; Layout.fillWidth: true }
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

                    // Top Bar + Transactional Preview Controls
                    Rectangle {
                        Layout.fillWidth: true
                        height: 62
                        color: "transparent"
                        Rectangle { anchors.bottom: parent.bottom; anchors.left: parent.left; anchors.right: parent.right; height: 1; color: DS.Tokens.borderHairline }

                        RowLayout {
                            anchors.fill: parent; anchors.leftMargin: 22; anchors.rightMargin: 22; spacing: 8

                            // macOS History Navigation Chevrons (< >)
                            Row {
                                spacing: 4
                                MW.MWButton { iconGlyph: "󰅁"; variant: "secondary"; heightPx: 28; horizontalPad: 8; disabled: root.tabHistIdx <= 0; onClicked: root.goBack() }
                                MW.MWButton { iconGlyph: "󰅂"; variant: "secondary"; heightPx: 28; horizontalPad: 8; disabled: root.tabHistIdx + 1 >= root.tabHistory.length; onClicked: root.goForward() }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true; Layout.leftMargin: 4; spacing: 0
                                Text { text: root.activeNavMeta().label; color: DS.Tokens.textPrimary; font.family: DS.Tokens.fontSans; font.pixelSize: 16; font.weight: Font.Bold }
                                Text { text: root.activeNavMeta().sub; color: DS.Tokens.textMuted; font.family: DS.Tokens.fontSans; font.pixelSize: 11; elide: Text.ElideRight; Layout.fillWidth: true }
                            }

                            MW.MWBadge {
                                visible: root.statusToast !== "" || root.busy
                                text: root.busy ? "Applying..." : root.statusToast
                                tone: "accent"
                            }

                            // Transactional Staging Controls
                            MW.MWButton {
                                visible: !root.st.preview_active
                                text: "Preview Mode"
                                heightPx: 28
                                onClicked: root.runAction(["--studio-preview-start"], "Snapshot staged — changes can be reverted")
                            }
                            MW.MWButton {
                                visible: !!root.st.preview_active
                                text: "Apply"
                                variant: "primary"
                                heightPx: 28
                                onClicked: root.runAction(["--studio-apply"], "Changes applied")
                            }
                            MW.MWButton {
                                visible: !!root.st.preview_active
                                text: "Cancel"
                                variant: "danger"
                                heightPx: 28
                                onClicked: root.runAction(["--studio-cancel"], "Reverted preview changes")
                            }

                            MW.MWButton { iconGlyph: "󰑓"; variant: "ghost"; heightPx: 28; horizontalPad: 8; onClicked: root.reloadState() }
                            MW.MWButton { iconGlyph: "󰅖"; variant: "ghost"; heightPx: 28; horizontalPad: 8; onClicked: Qt.quit() }
                        }
                    }

                    Flickable {
                        id: mainFlick
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        contentWidth: width
                        contentHeight: pageHost.implicitHeight + 44
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds

                        ColumnLayout {
                            id: pageHost
                            y: 18
                            width: Math.min(760, mainFlick.width - 48)
                            anchors.horizontalCenter: parent.horizontalCenter
                            spacing: 12

                            // =================================================
                            // 1. APPEARANCE (Style, Modes, Palettes & Wallpapers)
                            // =================================================
                            ColumnLayout {
                                visible: root.activeTab === "appearance"
                                Layout.fillWidth: true; spacing: 12

                                GroupedCard {
                                    // Meridian Scheme Preview Cards (Auto / Light / Dark)
                                    Item {
                                        Layout.fillWidth: true; implicitHeight: schemeCol.implicitHeight + 22
                                        ColumnLayout {
                                            id: schemeCol; anchors.fill: parent; anchors.margins: 14; spacing: 10
                                            ColumnLayout {
                                                Layout.fillWidth: true; spacing: 2
                                                Text { text: "Color Scheme"; color: DS.Tokens.textPrimary; font.family: DS.Tokens.fontSans; font.pixelSize: DS.Tokens.typeSm; font.weight: Font.DemiBold }
                                                Text { text: "Switch between Auto, Porcelain Light, and Carbon Dark surfaces"; color: DS.Tokens.textMuted; font.family: DS.Tokens.fontSans; font.pixelSize: DS.Tokens.typeXs; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                                            }
                                            Row {
                                                spacing: 12
                                                Repeater {
                                                    model: [
                                                        { id: "auto", label: "Auto" },
                                                        { id: "light", label: "Light" },
                                                        { id: "dark", label: "Dark" }
                                                    ]
                                                    delegate: Column {
                                                        required property var modelData
                                                        readonly property bool isSel: String(root.cfgGet("appearance", "color_scheme", "dark")) === modelData.id
                                                        spacing: 4
                                                        Rectangle {
                                                            width: 78; height: 44; radius: 6; clip: true
                                                            border.width: isSel ? 2 : 1
                                                            border.color: isSel ? DS.Tokens.accent : DS.Tokens.borderHairline
                                                            color: modelData.id === "light" ? "#f3f4f6" : "#111317"
                                                            Rectangle {
                                                                visible: modelData.id === "auto"
                                                                width: parent.width / 2; height: parent.height
                                                                color: "#f3f4f6"
                                                            }
                                                            // Precision top rail accent strip preview
                                                            Rectangle {
                                                                anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right
                                                                height: 7; color: modelData.id === "light" ? "#ffffff" : "#181b21"
                                                                Rectangle { anchors.bottom: parent.bottom; anchors.left: parent.left; width: 24; height: 2; color: DS.Tokens.accent }
                                                            }
                                                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.runAction(["--studio-set", "color_scheme", JSON.stringify(modelData.id)], "Scheme -> " + modelData.label) }
                                                        }
                                                        Text { anchors.horizontalCenter: parent.horizontalCenter; text: modelData.label; color: isSel ? DS.Tokens.accent : DS.Tokens.textMuted; font.family: DS.Tokens.fontSans; font.pixelSize: 11; font.weight: isSel ? Font.Bold : Font.Normal }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                    RowDivider {}
                                    // Surface Translucency Preview Cards
                                    Item {
                                        Layout.fillWidth: true; implicitHeight: finishCol.implicitHeight + 22
                                        ColumnLayout {
                                            id: finishCol; anchors.fill: parent; anchors.margins: 14; spacing: 10
                                            ColumnLayout {
                                                Layout.fillWidth: true; spacing: 2
                                                Text { text: "Surface Finish"; color: DS.Tokens.textPrimary; font.family: DS.Tokens.fontSans; font.pixelSize: DS.Tokens.typeSm; font.weight: Font.DemiBold }
                                                Text { text: "Configure panel translucency vs solid matte finish"; color: DS.Tokens.textMuted; font.family: DS.Tokens.fontSans; font.pixelSize: DS.Tokens.typeXs; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                                            }
                                            Row {
                                                spacing: 12
                                                Repeater {
                                                    model: [
                                                        { id: "clear", label: "Clear", alpha: 0.72 },
                                                        { id: "tinted", label: "Tinted", alpha: 0.85 },
                                                        { id: "minimal", label: "Matte", alpha: 0.96 }
                                                    ]
                                                    delegate: Column {
                                                        required property var modelData
                                                        readonly property bool isSel: String(root.cfgGet("appearance", "glass_variant", "minimal")) === modelData.id
                                                        spacing: 4
                                                        Rectangle {
                                                            width: 78; height: 44; radius: 6; clip: true
                                                            border.width: isSel ? 2 : 1
                                                            border.color: isSel ? DS.Tokens.accent : DS.Tokens.borderHairline
                                                            color: "#181b21"
                                                            Rectangle {
                                                                anchors.fill: parent; anchors.margins: 6; radius: 4
                                                                color: Qt.rgba(0.07, 0.08, 0.10, modelData.alpha)
                                                                border.width: 1; border.color: DS.Tokens.borderHairline
                                                            }
                                                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.runAction(["--studio-set", "glass_variant", JSON.stringify(modelData.id)], "Finish -> " + modelData.label) }
                                                        }
                                                        Text { anchors.horizontalCenter: parent.horizontalCenter; text: modelData.label; color: isSel ? DS.Tokens.accent : DS.Tokens.textMuted; font.family: DS.Tokens.fontSans; font.pixelSize: 11; font.weight: isSel ? Font.Bold : Font.Normal }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                    RowDivider {}
                                    SwitchRow {
                                        title: "Reduced Motion"
                                        subtitle: "Disable transition animations across Meridian surfaces"
                                        checked: Boolean(root.cfgGet("appearance", "reduced_motion", false))
                                        onToggled: root.runAction(["--toggle", "appearance.reduced_motion"], "Toggled Reduced Motion")
                                    }
                                    RowDivider {}
                                    Item {
                                        Layout.fillWidth: true; implicitHeight: radCol.implicitHeight + 22
                                        ColumnLayout {
                                            id: radCol; anchors.fill: parent; anchors.margins: 14; spacing: 8
                                            Text { text: "Panel Corner Radius"; color: DS.Tokens.textPrimary; font.family: DS.Tokens.fontSans; font.pixelSize: DS.Tokens.typeSm; font.weight: Font.DemiBold }
                                            Flow {
                                                Layout.fillWidth: true; spacing: 8
                                                Repeater {
                                                    model: [{ label: "Auto (10px)", val: "" }, { label: "6px", val: "6px" }, { label: "10px", val: "10px" }, { label: "14px", val: "14px" }]
                                                    delegate: PillButton { required property var modelData; label: modelData.label; active: root.cfgGet("appearance", "card_radius", "") === modelData.val; onClicked: root.runAction(["--card-radius", modelData.val], "Radius -> " + modelData.label) }
                                                }
                                            }
                                        }
                                    }
                                    RowDivider {}
                                    // Meridian Palette-Safe Accent Overrides
                                    Item {
                                        Layout.fillWidth: true; implicitHeight: accCol.implicitHeight + 22
                                        ColumnLayout {
                                            id: accCol; anchors.fill: parent; anchors.margins: 14; spacing: 8
                                            Text { text: "Custom Accent Override"; color: DS.Tokens.textPrimary; font.family: DS.Tokens.fontSans; font.pixelSize: DS.Tokens.typeSm; font.weight: Font.DemiBold }
                                            RowLayout {
                                                Layout.fillWidth: true; spacing: 10
                                                PillButton {
                                                    label: "Palette Auto"
                                                    active: String(root.cfgGet("appearance", "accent_override", "")) === ""
                                                    onClicked: root.runAction(["--studio-set", "accent_override", "\"\""], "Accent -> Palette Auto")
                                                }
                                                Repeater {
                                                    model: ["#2DD4BF", "#E5A95C", "#88C0D0", "#4ADE80", "#89B4FA", "#EBBCBA", "#F87171", "#94A3B8"]
                                                    delegate: Rectangle {
                                                        required property string modelData
                                                        readonly property bool isCur: String(root.cfgGet("appearance", "accent_override", "")).toUpperCase() === modelData
                                                        width: 20; height: 20; radius: 10; color: Qt.color(modelData)
                                                        border.width: isCur ? 2 : 1; border.color: isCur ? DS.Tokens.textPrimary : Qt.rgba(0, 0, 0, 0.22)
                                                        Rectangle { visible: isCur; anchors.centerIn: parent; width: 6; height: 6; radius: 3; color: "#ffffff" }
                                                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.runAction(["--studio-set", "accent_override", JSON.stringify(modelData)], "Accent -> " + modelData) }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                    RowDivider {}
                                    SettingRow {
                                        title: "Restore Visual Defaults"
                                        subtitle: "Reset geometry, palette & motion cleanly without affecting other configs"
                                        PillButton { label: "Reset Defaults"; onClicked: root.runAction(["--studio-reset"], "Reset appearance defaults") }
                                    }
                                }

                                RowLayout {
                                    Layout.fillWidth: true; spacing: 8
                                    SectionHeader { text: "COLOR PALETTES"; Layout.fillWidth: true }
                                    PillButton {
                                        label: root.st.wallpaper_mode ? "Wallpaper Sync: On" : "Wallpaper Sync"
                                        active: Boolean(root.st.wallpaper_mode)
                                        onClicked: root.runAction(["--toggle-wallpaper-mode"], "Toggled wallpaper palette sync")
                                    }
                                    PillButton {
                                        label: "Next Palette"
                                        onClicked: {
                                            const plist = root.st.palettes || [];
                                            if (plist.length === 0) return;
                                            let curIdx = plist.findIndex(p => p.id === root.st.palette);
                                            const nxt = plist[(curIdx + 1) % plist.length];
                                            if (nxt) root.runAction(["--set-palette", nxt.id], "Palette -> " + nxt.label);
                                        }
                                    }
                                }

                                Flow {
                                    Layout.fillWidth: true; spacing: 10
                                    Repeater {
                                        model: root.st.palettes || []
                                        delegate: Rectangle {
                                            id: palCard; required property var modelData
                                            readonly property bool isSel: root.st.palette === palCard.modelData.id && !root.st.wallpaper_mode
                                            readonly property int cols: pageHost.width < 580 ? 2 : Math.max(3, Math.floor((pageHost.width + 10) / 206))
                                            width: Math.floor((pageHost.width - (cols - 1) * 10) / cols)
                                            height: 86
                                            radius: DS.Tokens.radiusSub
                                            color: isSel ? DS.Tokens.bgSelected : (palMa.containsMouse ? DS.Tokens.bgHover : DS.Tokens.bgElevated)
                                            border.width: isSel ? 2 : 1
                                            border.color: isSel ? DS.Tokens.borderActive : DS.Tokens.borderHairline
                                            clip: true

                                            ColumnLayout {
                                                anchors.fill: parent; spacing: 0

                                                // Live Mini Preview Strip rendered in this palette's exact tokens
                                                Rectangle {
                                                    Layout.fillWidth: true; Layout.preferredHeight: 32
                                                    color: Qt.color(palCard.modelData.bg || "#111317")

                                                    Rectangle {
                                                        anchors.fill: parent; anchors.margins: 6; radius: 3
                                                        color: Qt.color(palCard.modelData.alt || "#181B21")
                                                        border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.10)

                                                        // Top accent bar inside mini-bar preview
                                                        Rectangle {
                                                            anchors.bottom: parent.bottom; anchors.left: parent.left; anchors.margins: 3
                                                            width: 24; height: 3; radius: 1
                                                            color: Qt.color(palCard.modelData.accent || "#2DD4BF")
                                                        }

                                                        Row {
                                                            anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; anchors.rightMargin: 6; spacing: 4
                                                            Rectangle { width: 8; height: 8; radius: 2; color: Qt.color(palCard.modelData.accent || "#2DD4BF") }
                                                            Rectangle { width: 8; height: 8; radius: 2; color: Qt.color(palCard.modelData.accent2 || palCard.modelData.accent || "#E5A95C") }
                                                            Rectangle { width: 8; height: 8; radius: 2; color: Qt.color(palCard.modelData.green || "#4ADE80") }
                                                        }
                                                    }

                                                    Rectangle {
                                                        anchors.bottom: parent.bottom; anchors.left: parent.left; anchors.right: parent.right
                                                        height: 1; color: DS.Tokens.borderHairline
                                                    }
                                                }

                                                // Palette Title, Mood Tag, Swatch Dots & Active Status
                                                ColumnLayout {
                                                    Layout.fillWidth: true; Layout.fillHeight: true
                                                    Layout.leftMargin: 10; Layout.rightMargin: 10; Layout.topMargin: 6; Layout.bottomMargin: 7
                                                    spacing: 3

                                                    RowLayout {
                                                        Layout.fillWidth: true; spacing: 6
                                                        Text {
                                                            text: palCard.modelData.label
                                                            color: palCard.isSel ? DS.Tokens.accent : DS.Tokens.textPrimary
                                                            font.family: DS.Tokens.fontSans; font.pixelSize: 12; font.weight: Font.DemiBold
                                                            Layout.fillWidth: true; elide: Text.ElideRight
                                                        }
                                                        Rectangle {
                                                            visible: palCard.isSel
                                                            width: activeTxt.implicitWidth + 10; height: 16; radius: 4
                                                            color: DS.Tokens.accent
                                                            Text { id: activeTxt; anchors.centerIn: parent; text: "✓"; color: DS.Tokens.onAccent; font.family: DS.Tokens.fontMono; font.pixelSize: 10; font.weight: Font.Bold }
                                                        }
                                                    }

                                                    RowLayout {
                                                        Layout.fillWidth: true; spacing: 6
                                                        Text {
                                                            text: palCard.modelData.mood || "Curated"
                                                            color: DS.Tokens.textMuted
                                                            font.family: DS.Tokens.fontSans; font.pixelSize: 10
                                                            Layout.fillWidth: true; elide: Text.ElideRight
                                                        }
                                                        Text {
                                                            text: palCard.modelData.accent || ""
                                                            color: palCard.isSel ? DS.Tokens.accent : DS.Tokens.textSecondary
                                                            font.family: DS.Tokens.fontMono; font.pixelSize: 10
                                                        }
                                                    }
                                                }
                                            }
                                            MouseArea { id: palMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.runAction(["--set-palette", palCard.modelData.id], "Palette -> " + palCard.modelData.label) }
                                        }
                                    }
                                }

                                SectionHeader { text: "WALLPAPER & DAY/NIGHT SYNC" }
                                GroupedCard {
                                    Item {
                                        Layout.fillWidth: true; implicitHeight: wpHero.implicitHeight + 24
                                        RowLayout {
                                            id: wpHero; anchors.fill: parent; anchors.margins: 12; spacing: 12
                                            Rectangle {
                                                width: 124; height: 72; radius: 6; clip: true; color: DS.Tokens.bgControl; border.width: 1; border.color: DS.Tokens.borderHairline
                                                Image { anchors.fill: parent; source: root.st.wallpaper_path ? ("file://" + root.st.wallpaper_path) : ""; fillMode: Image.PreserveAspectCrop; asynchronous: false; sourceSize.width: 280; sourceSize.height: 160 }
                                            }
                                            ColumnLayout {
                                                Layout.fillWidth: true; spacing: 6
                                                Text { text: (root.st.wallpaper_path || "").split("/").pop() || "milkyway-default.jpg"; color: DS.Tokens.textPrimary; font.family: DS.Tokens.fontSans; font.pixelSize: 13; font.weight: Font.DemiBold; elide: Text.ElideRight; Layout.fillWidth: true }
                                                Text { text: root.st.wallpaper_path || ""; color: DS.Tokens.textMuted; font.family: DS.Tokens.fontMono; font.pixelSize: 10; elide: Text.ElideMiddle; Layout.fillWidth: true }
                                                RowLayout {
                                                    spacing: 8
                                                    PillButton { label: "Browse..."; primaryStyle: true; onClicked: root.runAction(["--browse-wallpaper"], "Choosing wallpaper...") }
                                                    PillButton { label: "Day/Night Sync"; onClicked: root.runAction(["--run-daynight"], "Applied Day/Night") }
                                                }
                                            }
                                        }
                                    }
                                    RowDivider {}
                                    SwitchRow { title: "Match Accents to Wallpaper"; checked: Boolean(root.st.wallpaper_mode); onToggled: root.runAction(["--toggle-wallpaper-mode"], "Toggled wallpaper accent sync") }
                                    RowDivider {}
                                    SwitchRow { title: "Adaptive Sunrise / Sunset Switching"; checked: Boolean(root.cfgGet("appearance", "adaptive_day_night", false)); onToggled: root.runAction(["--toggle", "appearance.adaptive_day_night"], "Toggled Adaptive Day/Night") }
                                }

                                RowLayout {
                                    Layout.fillWidth: true; spacing: 8
                                    MW.MWTextField { Layout.fillWidth: true; placeholder: "Filter wallpapers..."; onTextEdited: v => root.wpFilter = v.toLowerCase().trim() }
                                    PillButton { label: root.wpFavOnly ? "★ Favorites" : "☆ Favorites"; active: root.wpFavOnly; onClicked: root.wpFavOnly = !root.wpFavOnly }
                                }

                                Flow {
                                    Layout.fillWidth: true; spacing: 10
                                    Repeater {
                                        model: (root.st.wallpapers || []).filter(w => {
                                            const favs = root.st.wallpaper_favorites || [];
                                            if (root.wpFavOnly && favs.indexOf(w.path) < 0) return false;
                                            if (root.wpFilter !== "" && w.label.toLowerCase().indexOf(root.wpFilter) < 0 && w.name.toLowerCase().indexOf(root.wpFilter) < 0) return false;
                                            return true;
                                        })
                                        delegate: Rectangle {
                                            id: wpCard; required property var modelData
                                            readonly property bool isCurrent: (root.st.wallpaper_path || "") === modelData.path
                                            readonly property bool isFav: (root.st.wallpaper_favorites || []).indexOf(modelData.path) >= 0
                                            readonly property int cols: Math.max(2, Math.floor((pageHost.width + 10) / 238))
                                            width: Math.floor((pageHost.width - (cols - 1) * 10) / cols); height: 140; radius: DS.Tokens.radiusSub
                                            color: isCurrent ? DS.Tokens.bgSelected : (wpMa.containsMouse ? DS.Tokens.bgHover : DS.Tokens.bgElevated)
                                            border.width: isCurrent ? 2 : 1; border.color: isCurrent ? DS.Tokens.borderActive : DS.Tokens.borderHairline
                                            ColumnLayout {
                                                anchors.fill: parent; anchors.margins: 6; spacing: 5
                                                Rectangle {
                                                    Layout.fillWidth: true; Layout.fillHeight: true; radius: 6; clip: true; color: DS.Tokens.bgControl
                                                    Image { anchors.fill: parent; source: "file://" + wpCard.modelData.path; fillMode: Image.PreserveAspectCrop; asynchronous: true; sourceSize.width: 480; sourceSize.height: 270 }
                                                }
                                                Text { text: wpCard.modelData.label; color: wpCard.isCurrent ? DS.Tokens.accent : DS.Tokens.textPrimary; font.family: DS.Tokens.fontSans; font.pixelSize: 12; font.weight: wpCard.isCurrent ? Font.DemiBold : Font.Medium; elide: Text.ElideRight; Layout.fillWidth: true; Layout.rightMargin: 24 }
                                            }
                                            MouseArea { id: wpMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.runAction(["--apply-wallpaper", wpCard.modelData.path], "Applied " + wpCard.modelData.label) }
                                            Rectangle {
                                                anchors.bottom: parent.bottom; anchors.right: parent.right; anchors.margins: 6; width: 22; height: 20; radius: 5
                                                color: wpCard.isFav ? DS.Tokens.accent : Qt.rgba(0, 0, 0, 0.55)
                                                Text { anchors.centerIn: parent; text: wpCard.isFav ? "★" : "☆"; color: wpCard.isFav ? DS.Tokens.onAccent : "#ffffff"; font.pixelSize: 11 }
                                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.runAction(["--fav-wallpaper", wpCard.modelData.path], wpCard.isFav ? "Unpinned favorite" : "Pinned favorite") }
                                            }
                                        }
                                    }
                                }
                            }

                            // =================================================
                            // 2. DESKTOP (Dock, StandBy & Keybindings)
                            // =================================================
                            ColumnLayout {
                                visible: root.activeTab === "desktop"
                                Layout.fillWidth: true; spacing: 12

                                SectionHeader { text: "FLOATING DOCK & STANDBY WIDGETS" }
                                GroupedCard {
                                    SwitchRow { title: "Floating Bottom App Dock"; subtitle: "Shows running & pinned apps dock at screen bottom"; checked: Boolean(root.cfgGet("dock", "enabled", false)); onToggled: root.runAction(["--toggle-dock"], "Toggled Floating Dock") }
                                    RowDivider {}
                                    SwitchRow { title: "Unified Desktop Widgets & StandBy Mode"; checked: Boolean(root.cfgGet("desktop", "widgets_enabled", true)); onToggled: root.runAction(["--toggle", "desktop.widgets_enabled"], "Updated Desktop Widgets") }
                                    RowDivider {}
                                    SwitchRow { title: "StandBy: Upcoming Agenda"; checked: Boolean(root.cfgGet("desktop", "standby_show_agenda", true)); onToggled: root.runAction(["--toggle", "desktop.standby_show_agenda"], "Updated StandBy Agenda") }
                                    RowDivider {}
                                    SwitchRow { title: "StandBy: Weather & Battery Card"; checked: Boolean(root.cfgGet("desktop", "standby_show_weather", true)); onToggled: root.runAction(["--toggle", "desktop.standby_show_weather"], "Updated StandBy Weather") }
                                    RowDivider {}
                                    SwitchRow { title: "StandBy: Media Card"; checked: Boolean(root.cfgGet("desktop", "standby_show_media", true)); onToggled: root.runAction(["--toggle", "desktop.standby_show_media"], "Updated StandBy Media") }
                                }

                                SectionHeader { text: "HYPRLAND KEYBINDINGS" }
                                MW.MWTextField { Layout.fillWidth: true; placeholder: "Filter Hyprland keybindings..."; onTextEdited: v => root.keybindFilter = v.toLowerCase().trim() }
                                GroupedCard {
                                    Repeater {
                                        model: (root.st.keybinds || []).filter(k => root.keybindFilter === "" || k.keys.toLowerCase().includes(root.keybindFilter) || k.action.toLowerCase().includes(root.keybindFilter))
                                        delegate: ColumnLayout {
                                            id: kbRow; required property var modelData; required property int index
                                            Layout.fillWidth: true; spacing: 0
                                            RowDivider { visible: kbRow.index > 0 }
                                            Item {
                                                Layout.fillWidth: true; height: 42
                                                RowLayout {
                                                    anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 14; spacing: 12
                                                    MW.MWBadge { text: kbRow.modelData.keys; monospace: true; tone: "accent" }
                                                    Text { text: kbRow.modelData.action; color: DS.Tokens.textPrimary; font.family: DS.Tokens.fontMono; font.pixelSize: 11; elide: Text.ElideRight; Layout.fillWidth: true }
                                                    PillButton { label: "Copy"; onClicked: root.runAction(["--copy-text", kbRow.modelData.keys + " -> " + kbRow.modelData.action], "Copied binding") }
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            // =================================================
                            // 3. WAYBAR
                            // =================================================
                            ColumnLayout {
                                visible: root.activeTab === "waybar"
                                Layout.fillWidth: true; spacing: 12

                                GroupedCard {
                                    SettingRow {
                                        title: "Bar Position"
                                        subtitle: "Anchors Waybar and desktop popups cleanly to top or bottom"
                                        MW.MWSegmentedControl {
                                            implicitWidth: 160
                                            currentId: String(root.cfgGet("appearance", "bar_position", "top"))
                                            items: [{ id: "top", label: "Top" }, { id: "bottom", label: "Bottom" }]
                                            onSelected: id => root.runAction(["--studio-set", "bar_position", JSON.stringify(id)], "Bar -> " + id)
                                        }
                                    }
                                    RowDivider {}
                                    SettingRow {
                                        title: "Bar Height"
                                        Repeater { model: ["28", "32", "38"]; delegate: PillButton { required property string modelData; label: modelData + "px"; active: String(root.cfgGet("appearance", "bar_height", 32)) === modelData; onClicked: root.runAction(["--studio-set", "bar_height", modelData], "Height -> " + modelData + "px") } }
                                    }
                                    RowDivider {}
                                    SettingRow {
                                        title: "Text Scale"
                                        Repeater { model: [{ label: "0.9x", val: "0.9" }, { label: "1.0x", val: "1.0" }, { label: "1.15x", val: "1.15" }]; delegate: PillButton { required property var modelData; label: modelData.label; active: Math.abs(parseFloat(root.cfgGet("appearance", "font_scale", 1.0)) - parseFloat(modelData.val)) < 0.02; onClicked: root.runAction(["--studio-set", "font_scale", modelData.val], "Scale -> " + modelData.label) } }
                                    }
                                    RowDivider {}
                                    SwitchRow {
                                        title: "Show Waybar on Primary Monitor Only"
                                        checked: Boolean(root.cfgGet("appearance", "bar_primary_only", false))
                                        onToggled: root.runAction(["--studio-set", "bar_primary_only", root.cfgGet("appearance", "bar_primary_only", false) ? "false" : "true"], "Updated monitor scope")
                                    }
                                }

                                SectionHeader { text: "VISIBLE WAYBAR MODULES" }
                                Flow {
                                    Layout.fillWidth: true; spacing: 8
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
                            // 4. LAUNCHER (Exam-Safe Code Isolation + Custom Tabs)
                            // =================================================
                            ColumnLayout {
                                visible: root.activeTab === "launcher"
                                Layout.fillWidth: true; spacing: 12

                                Flow {
                                    id: lTabFlow
                                    Layout.fillWidth: true; spacing: 8
                                    readonly property var enabledTabs: root.cfgGet("launcher", "tabs", ["all", "ai", "code", "apps", "files", "clip", "emoji", "windows", "notes"]) || []
                                    readonly property bool codeVisible: enabledTabs.indexOf("code") >= 0
                                    PillButton { label: lTabFlow.codeVisible ? "󰒃 Hide Code Tab (Exam Safe)" : "󰅩 Restore Code Tab"; primaryStyle: lTabFlow.codeVisible; active: !lTabFlow.codeVisible; onClicked: root.runAction(["--launcher-toggle-tab", "code"], lTabFlow.codeVisible ? "Hidden Code tab (Exam Safe)" : "Restored Code tab") }
                                    PillButton { label: "↺ Restore Default Tabs"; onClicked: root.runAction(["--launcher-reset-tabs"], "Restored default built-in tabs") }
                                }

                                GroupedCard {
                                    SwitchRow { title: "Show Search Hints & History"; subtitle: "Displays recent launcher queries when query bar is empty"; checked: Boolean(root.cfgGet("launcher", "show_hints", true)); onToggled: root.runAction(["--toggle", "launcher.show_hints"], "Updated launcher hints") }
                                }

                                SectionHeader { text: "BUILT-IN LAUNCHER TABS" }
                                GroupedCard {
                                    Repeater {
                                        model: (root.st && root.st.launcher_builtin_tabs) ? root.st.launcher_builtin_tabs : []
                                        delegate: ColumnLayout {
                                            id: btRow; required property var modelData; required property int index
                                            readonly property var enabledTabs: root.cfgGet("launcher", "tabs", ["all", "ai", "code", "apps", "files", "clip", "emoji", "windows", "notes"]) || []
                                            readonly property bool isEnabled: btRow.modelData.locked || enabledTabs.indexOf(btRow.modelData.id) >= 0
                                            Layout.fillWidth: true; spacing: 0
                                            RowDivider { visible: btRow.index > 0 }
                                            SwitchRow {
                                                title: btRow.modelData.icon + "  " + btRow.modelData.label + (btRow.modelData.locked ? "  [Always On]" : "")
                                                subtitle: btRow.modelData.sub
                                                checked: btRow.isEnabled
                                                onToggled: { if (!btRow.modelData.locked) root.runAction(["--launcher-toggle-tab", btRow.modelData.id], "Updated tab: " + btRow.modelData.label); }
                                            }
                                        }
                                    }
                                }

                                SectionHeader { text: "CREATE CUSTOM TAB" }
                                GroupedCard {
                                    SettingRow {
                                        title: "Tab Name"
                                        MW.MWTextField { id: customTabNameIn; implicitWidth: 220; showIcon: false; placeholder: "e.g. Study, Work, Docs" }
                                    }
                                    RowDivider {}
                                    SettingRow {
                                        title: "Source Type"
                                        MW.MWSegmentedControl {
                                            implicitWidth: 280
                                            currentId: root.newCustomTabKind
                                            items: [{ id: "apps", label: "Apps" }, { id: "files", label: "Files" }, { id: "links", label: "Web/Cmd" }, { id: "windows", label: "Windows" }]
                                            onSelected: id => root.newCustomTabKind = id
                                        }
                                    }
                                    RowDivider {}
                                    SettingRow {
                                        title: "Icon"
                                        Repeater { model: ["󰀻", "󰖟", "󰈙", "", "󰠮", "󰍛", "󰎈", "󰃀"]; delegate: PillButton { required property string modelData; label: modelData; active: root.newCustomTabIcon === modelData; onClicked: root.newCustomTabIcon = modelData } }
                                    }
                                    RowDivider {}
                                    SettingRow {
                                        title: "Filter / Folder / Targets"
                                        subtitle: root.newCustomTabKind === "links" ? "Name=https://... or cmd:..." : (root.newCustomTabKind === "files" ? "Path like ~/Documents or keyword" : "Keywords (e.g. pdf browser code)")
                                        MW.MWTextField { id: customTabQueryIn; implicitWidth: 240; showIcon: false; monospace: true; placeholder: root.newCustomTabKind === "files" ? "~/Documents" : "terminal code" }
                                        PillButton {
                                            label: "+ Add Tab"; primaryStyle: true
                                            onClicked: {
                                                const lbl = customTabNameIn.text.trim();
                                                if (!lbl) return;
                                                root.runAction(["--launcher-add-custom", lbl, root.newCustomTabIcon, root.newCustomTabKind, customTabQueryIn.text.trim()], "Added tab: " + lbl);
                                                customTabNameIn.text = ""; customTabQueryIn.text = "";
                                            }
                                        }
                                    }
                                }

                                SectionHeader { visible: (root.cfgGet("launcher", "custom_tabs", []) || []).length > 0; text: "YOUR CUSTOM TABS" }
                                GroupedCard {
                                    visible: (root.cfgGet("launcher", "custom_tabs", []) || []).length > 0
                                    Repeater {
                                        model: root.cfgGet("launcher", "custom_tabs", []) || []
                                        delegate: ColumnLayout {
                                            id: ctRow; required property var modelData; required property int index
                                            Layout.fillWidth: true; spacing: 0
                                            RowDivider { visible: ctRow.index > 0 }
                                            SettingRow {
                                                title: (ctRow.modelData.icon || "󰀻") + "  " + (ctRow.modelData.label || "Custom") + "  [" + (ctRow.modelData.kind || "apps") + "]"
                                                subtitle: (ctRow.modelData.query && ctRow.modelData.query !== "") ? ("Filter: " + ctRow.modelData.query) : "Unfiltered"
                                                PillButton { label: Boolean(ctRow.modelData.enabled !== false) ? "Shown" : "Hidden"; active: Boolean(ctRow.modelData.enabled !== false); onClicked: root.runAction(["--launcher-toggle-custom", ctRow.modelData.id], "Toggled " + ctRow.modelData.label) }
                                                PillButton { label: "Remove"; onClicked: root.runAction(["--launcher-del-custom", ctRow.modelData.id], "Removed " + ctRow.modelData.label) }
                                            }
                                        }
                                    }
                                }
                            }

                            // =================================================
                            // 5. CONTROL CENTER & HARDWARE OSD
                            // =================================================
                            ColumnLayout {
                                visible: root.activeTab === "control_center"
                                Layout.fillWidth: true; spacing: 12

                                GroupedCard {
                                    SettingRow {
                                        title: "Popover Engine"
                                        subtitle: "Quickshell Qt6 Control Center (default) or Eww compatibility widgets"
                                        MW.MWSegmentedControl {
                                            implicitWidth: 190
                                            currentId: String(root.cfgGet("ui", "popup_backend", "quickshell"))
                                            items: [{ id: "quickshell", label: "Quickshell" }, { id: "eww", label: "Eww" }]
                                            onSelected: id => root.runAction(["--set", "ui.popup_backend", JSON.stringify(id)], "Popups -> " + id)
                                        }
                                    }
                                    RowDivider {}
                                    SwitchRow { title: "Hardware-Reactive OSD HUD"; subtitle: "Shows volume, brightness, charger & alert overlays"; checked: Boolean(root.cfgGet("osd", "enabled", true)); onToggled: root.runAction(["--toggle", "osd.enabled"], "Updated OSD") }
                                    RowDivider {}
                                    SwitchRow { title: "Show Audio Codec in OSD"; checked: Boolean(root.cfgGet("osd", "show_codec", true)); onToggled: root.runAction(["--toggle", "osd.show_codec"], "Updated OSD codec") }
                                    RowDivider {}
                                    SwitchRow { title: "Show Output Device Name in OSD"; checked: Boolean(root.cfgGet("osd", "show_device", true)); onToggled: root.runAction(["--toggle", "osd.show_device"], "Updated OSD device") }
                                    RowDivider {}
                                    SettingRow {
                                        title: "OSD Auto-Hide Timeout"
                                        Repeater { model: [{ label: "1.5s", val: 1500 }, { label: "2.2s", val: 2200 }, { label: "3.5s", val: 3500 }]; delegate: PillButton { required property var modelData; label: modelData.label; active: Number(root.cfgGet("osd", "timeout_ms", 2200)) === modelData.val; onClicked: root.runAction(["--set", "osd.timeout_ms", String(modelData.val)], "OSD -> " + modelData.label) } }
                                    }
                                }
                            }

                            // =================================================
                            // 6. NOTIFICATIONS
                            // =================================================
                            ColumnLayout {
                                visible: root.activeTab === "notifications"
                                Layout.fillWidth: true; spacing: 12

                                GroupedCard {
                                    SwitchRow { title: "Smart OTP Code Extraction"; subtitle: "Adds 1-click Copy OTP action to verification notifications"; checked: Boolean(root.cfgGet("notifications", "extract_otp", true)); onToggled: root.runAction(["--toggle", "notifications.extract_otp"], "Updated OTP extraction") }
                                    RowDivider {}
                                    SwitchRow { title: "Volume Change Toast"; checked: Boolean(root.cfgGet("transients", "volume", true)); onToggled: root.runAction(["--toggle", "transients.volume"], "Updated volume toast") }
                                    RowDivider {}
                                    SwitchRow { title: "Brightness Change Toast"; checked: Boolean(root.cfgGet("transients", "brightness", true)); onToggled: root.runAction(["--toggle", "transients.brightness"], "Updated brightness toast") }
                                    RowDivider {}
                                    SwitchRow { title: "Charger & Low Battery Toasts"; checked: Boolean(root.cfgGet("transients", "charger", true)); onToggled: root.runAction(["--toggle", "transients.charger"], "Updated charger toast") }
                                    RowDivider {}
                                    SwitchRow { title: "Notification Island Banners"; checked: Boolean(root.cfgGet("transients", "notification", true)); onToggled: root.runAction(["--toggle", "transients.notification"], "Updated alert banners") }
                                }

                                SectionHeader { text: "MUTED APPLICATIONS" }
                                GroupedCard {
                                    SettingRow {
                                        visible: (root.st.notif_muted_apps || []).length === 0
                                        title: "No Muted Apps"
                                        subtitle: "Mute any app stack directly inside Notification Center"
                                    }
                                    Repeater {
                                        model: root.st.notif_muted_apps || []
                                        delegate: ColumnLayout {
                                            id: mRow; required property string modelData; required property int index
                                            Layout.fillWidth: true; spacing: 0
                                            RowDivider { visible: mRow.index > 0 }
                                            SettingRow {
                                                title: mRow.modelData
                                                PillButton { label: "Unmute"; onClicked: root.runAction(["--unmute-notif-app", mRow.modelData], "Unmuted " + mRow.modelData) }
                                            }
                                        }
                                    }
                                }
                            }

                            // =================================================
                            // 7. MEDIA
                            // =================================================
                            ColumnLayout {
                                visible: root.activeTab === "media"
                                Layout.fillWidth: true; spacing: 12

                                GroupedCard {
                                    SettingRow {
                                        title: (root.st.media_summary && root.st.media_summary.title) ? root.st.media_summary.title : "Nothing Playing"
                                        subtitle: (root.st.media_summary && root.st.media_summary.artist) ? (root.st.media_summary.artist + " · Player: " + (root.st.media_summary.player || "Media")) : "Play any MPRIS source to sync Media Pill"
                                        MW.MWBadge { text: (root.st.media_summary && root.st.media_summary.status) ? root.st.media_summary.status : "Stopped"; tone: (root.st.media_summary && root.st.media_summary.status === "Playing") ? "success" : "neutral" }
                                    }
                                    RowDivider {}
                                    SettingRow {
                                        title: "Playback Controls"
                                        PillButton { label: "Prev"; onClicked: root.runAction(["--cc-action", "media-prev"], "Previous track") }
                                        PillButton { label: "Play / Pause"; primaryStyle: true; onClicked: root.runAction(["--cc-action", "media-play-pause"], "Toggled playback") }
                                        PillButton { label: "Next"; onClicked: root.runAction(["--cc-action", "media-next"], "Next track") }
                                    }
                                }
                            }

                            // =================================================
                            // 8. LOCKSCREEN
                            // =================================================
                            ColumnLayout {
                                visible: root.activeTab === "lockscreen"
                                Layout.fillWidth: true; spacing: 12

                                Flow {
                                    Layout.fillWidth: true; spacing: 8
                                    PillButton { label: "󰌾 Preview Lock Screen"; primaryStyle: true; onClicked: root.runAction(["--lock-preview"], "Launching lock preview...") }
                                    PillButton { label: "󰀄 Change Avatar (~/.face)"; onClicked: root.runAction(["--lock-avatar"], "Opening avatar picker...") }
                                    PillButton { label: "↺ Reset Avatar"; onClicked: root.runAction(["--lock-avatar-reset"], "Reset avatar") }
                                }

                                SectionHeader { text: "APPEARANCE (SHARP WALLPAPER BY DEFAULT)" }
                                GroupedCard {
                                    SettingRow {
                                        title: "Lock Backend"
                                        MW.MWSegmentedControl { implicitWidth: 190; currentId: root.lockGet("backend", "quickshell"); items: [{ id: "quickshell", label: "Quickshell" }, { id: "hyprlock", label: "Hyprlock" }]; onSelected: id => root.runAction(["--lock-set", "backend", id], "Backend -> " + id) }
                                    }
                                    RowDivider {}
                                    SettingRow {
                                        title: "Clock Layout"
                                        Repeater { model: ["minimal", "split", "compact", "ring"]; delegate: PillButton { required property string modelData; label: modelData; active: root.lockGet("clock_style", "minimal") === modelData; onClicked: root.runAction(["--lock-set", "clock_style", modelData], "Clock -> " + modelData) } }
                                    }
                                    RowDivider {}
                                    SettingRow {
                                        title: "Wallpaper Clarity"
                                        subtitle: "Sharp full-bleed wallpaper by default with contrast scrim"
                                        Repeater { model: ["sharp", "soft", "balanced", "deep"]; delegate: PillButton { required property string modelData; label: modelData; active: root.lockGet("blur_level", "sharp") === modelData; onClicked: root.runAction(["--lock-set", "blur_level", modelData], "Wallpaper -> " + modelData) } }
                                    }
                                    RowDivider {}
                                    SettingRow {
                                        title: "Background Source"
                                        Repeater { model: [{ label: "Wallpaper", val: "wallpaper" }, { label: "Blurred Shot", val: "screenshot" }]; delegate: PillButton { required property var modelData; label: modelData.label; active: root.lockGet("background", "wallpaper") === modelData.val; onClicked: root.runAction(["--lock-set", "background", modelData.val], "BG -> " + modelData.label) } }
                                    }
                                }

                                SectionHeader { text: "IDLE TIMERS & WIDGETS" }
                                GroupedCard {
                                    SettingRow {
                                        title: "Idle Lock Preset"
                                        Repeater { model: [{ label: "Short (3m)", val: "short" }, { label: "Balanced (5m)", val: "balanced" }, { label: "Relaxed (10m)", val: "relaxed" }]; delegate: PillButton { required property var modelData; label: modelData.label; active: root.lockGet("idle_preset", "balanced") === modelData.val; onClicked: root.runAction(["--lock-idle", modelData.val], "Idle -> " + modelData.label) } }
                                    }
                                    RowDivider {}
                                    SwitchRow { title: "24-Hour Clock Format"; checked: Boolean(root.cfgGet("clock", "format_24h", false)); onToggled: root.runAction(["--toggle", "clock.format_24h"], "Toggled 24h clock") }
                                    RowDivider {}
                                    SwitchRow { title: "Inhibit Idle on Fullscreen"; checked: Boolean(root.cfgGet("idle", "inhibit_on_fullscreen", true)); onToggled: root.runAction(["--toggle", "idle.inhibit_on_fullscreen"], "Updated idle inhibit") }
                                    RowDivider {}
                                    SwitchRow { title: "Inhibit Idle During Media"; checked: Boolean(root.cfgGet("idle", "inhibit_on_media", true)); onToggled: root.runAction(["--toggle", "idle.inhibit_on_media"], "Updated idle inhibit") }
                                    RowDivider {}
                                    SwitchRow { title: "Show Greeting"; checked: Boolean(root.lockGet("show_greeting", true)); onToggled: root.runAction(["--lock-toggle", "show_greeting"], "Updated lockscreen") }
                                    RowDivider {}
                                    SwitchRow { title: "Hide Notification Bodies While Locked"; checked: Boolean(root.lockGet("notif_privacy", false)); onToggled: root.runAction(["--lock-toggle", "notif_privacy"], "Updated lockscreen") }
                                    RowDivider {}
                                    SwitchRow { title: "Auto-Mute Microphone on Lock"; checked: Boolean(root.lockGet("mute_mic_on_lock", false)); onToggled: root.runAction(["--lock-toggle", "mute_mic_on_lock"], "Updated lockscreen") }
                                    RowDivider {}
                                    SettingRow {
                                        title: "Pre-Lock Dim Warning"
                                        Repeater { model: [{ label: "Off", val: 0 }, { label: "12s", val: 12 }, { label: "20s", val: 20 }]; delegate: PillButton { required property var modelData; label: modelData.label; active: Number(root.lockGet("grace_warning_seconds", 12)) === modelData.val; onClicked: root.runAction(["--lock-set", "grace_warning_seconds", String(modelData.val)], "Pre-lock -> " + modelData.label) } }
                                    }
                                    RowDivider {}
                                    SettingRow {
                                        title: "Password Auto-Clear Timeout"
                                        Repeater { model: [10, 15, 30]; delegate: PillButton { required property int modelData; label: modelData + "s"; active: Number(root.lockGet("auto_clear_seconds", 15)) === modelData; onClicked: root.runAction(["--lock-set", "auto_clear_seconds", String(modelData)], "Auto-clear -> " + modelData + "s") } }
                                    }
                                }
                            }

                            // =================================================
                            // 9. HARDWARE & PRODUCTIVITY
                            // =================================================
                            ColumnLayout {
                                visible: root.activeTab === "hardware"
                                Layout.fillWidth: true; spacing: 12

                                GroupedCard {
                                    SettingRow {
                                        title: "Live Telemetry"
                                        subtitle: (root.st.daemon_health && root.st.daemon_health.telemetry && root.st.daemon_health.telemetry.ram_total_mb)
                                            ? ("CPU " + Math.round(root.st.daemon_health.telemetry.cpu_pct || 0) + "% · RAM " + Math.round(root.st.daemon_health.telemetry.ram_pct || 0) + "% (" + root.st.daemon_health.telemetry.ram_used_mb + "/" + root.st.daemon_health.telemetry.ram_total_mb + " MB)")
                                            : "Telemetry engine standby"
                                        MW.MWBadge {
                                            visible: !!(root.st && root.st.daemon_health && root.st.daemon_health.power && root.st.daemon_health.power.present)
                                            text: "Battery " + ((root.st && root.st.daemon_health && root.st.daemon_health.power) ? root.st.daemon_health.power.capacity_pct : 100) + "%"
                                            tone: "success"
                                        }
                                    }
                                    RowDivider {}
                                    SettingRow {
                                        title: "CPU Poll Interval"
                                        Repeater { model: [{ label: "1s", val: 1000 }, { label: "2s", val: 2000 }, { label: "5s", val: 5000 }]; delegate: PillButton { required property var modelData; label: modelData.label; active: Number(root.cfgGet("telemetry", "poll_cpu_ms", 2000)) === modelData.val; onClicked: root.runAction(["--set", "telemetry.poll_cpu_ms", String(modelData.val)], "CPU poll -> " + modelData.label) } }
                                    }
                                    RowDivider {}
                                    SettingRow {
                                        title: "Holiday Region"
                                        Repeater { model: ["IN", "US", "UK", "CA", "AU", "DE", "JP", "SG"]; delegate: PillButton { required property string modelData; readonly property var curList: root.cfgGet("calendar", "holiday_countries", ["IN"]) || []; label: modelData; active: curList.indexOf(modelData) >= 0; onClicked: root.runAction(["--set", "calendar.holiday_countries", JSON.stringify([modelData])], "Holidays -> " + modelData) } }
                                    }
                                    RowDivider {}
                                    SwitchRow { title: "Telugu & Regional Festivals"; checked: Boolean(root.cfgGet("calendar", "holidays_telugu", true)); onToggled: root.runAction(["--toggle", "calendar.holidays_telugu"], "Toggled Telugu festivals") }
                                    RowDivider {}
                                    SwitchRow { title: "Pomodoro Auto-DND"; checked: Boolean(root.cfgGet("pomodoro", "auto_dnd", false)); onToggled: root.runAction(["--toggle", "pomodoro.auto_dnd"], "Toggled Pomodoro Auto-DND") }
                                    RowDivider {}
                                    SettingRow {
                                        title: "Focus Duration (minutes)"
                                        PillButton { label: "-"; onClicked: root.runAction(["--step-pomo", "focus", "-5"], "Updated Pomodoro") }
                                        Text { text: String(root.cfgGet("pomodoro", "focus_min", 25)); color: DS.Tokens.accent; font.family: DS.Tokens.fontMono; font.pixelSize: 13; font.weight: Font.Bold; width: 28; horizontalAlignment: Text.AlignHCenter }
                                        PillButton { label: "+"; onClicked: root.runAction(["--step-pomo", "focus", "5"], "Updated Pomodoro") }
                                    }
                                }
                            }

                            // =================================================
                            // 10. NETWORK & WEATHER
                            // =================================================
                            ColumnLayout {
                                visible: root.activeTab === "network"
                                Layout.fillWidth: true; spacing: 12

                                GroupedCard {
                                    SettingRow {
                                        title: "Quick Radio Controls"
                                        subtitle: "Toggle system Wi-Fi or Bluetooth adapters"
                                        PillButton { label: "Toggle Wi-Fi"; onClicked: root.runAction(["--cc-action", "toggle-wifi"], "Toggled Wi-Fi") }
                                        PillButton { label: "Toggle Bluetooth"; onClicked: root.runAction(["--cc-action", "toggle-bt"], "Toggled Bluetooth") }
                                    }
                                    RowDivider {}
                                    SwitchRow { title: "Fahrenheit Temperature Unit (°F)"; checked: root.cfgGet("weather", "unit", "celsius") === "fahrenheit"; onToggled: root.runAction(["--toggle-weather-unit"], "Updated weather unit") }
                                    RowDivider {}
                                    SettingRow {
                                        title: "Weather Provider"
                                        Repeater { model: ["auto", "metno", "openmeteo", "wttr"]; delegate: PillButton { required property string modelData; label: modelData; active: String(root.cfgGet("weather", "provider", "auto")) === modelData; onClicked: root.runAction(["--set", "weather.provider", JSON.stringify(modelData)], "Weather -> " + modelData) } }
                                    }
                                    RowDivider {}
                                    SettingRow {
                                        title: "Weather City"
                                        MW.MWTextField { id: cityInput; implicitWidth: 220; showIcon: false; text: root.cfgGet("weather", "city", ""); placeholder: "Auto-detect or enter city" }
                                        PillButton { label: "Save"; primaryStyle: true; onClicked: root.runAction(["--set", "weather.city", JSON.stringify(cityInput.text.trim())], "Saved weather city") }
                                    }
                                }
                            }

                            // =================================================
                            // 11. PRIVACY & SECURITY
                            // =================================================
                            ColumnLayout {
                                visible: root.activeTab === "privacy"
                                Layout.fillWidth: true; spacing: 12

                                RowLayout {
                                    Layout.fillWidth: true; spacing: 8
                                    PillButton { label: root.st.privacy_active ? "󰒃 Meeting Privacy: ACTIVE" : "󰒃 Enable Meeting Privacy"; active: Boolean(root.st.privacy_active); primaryStyle: !root.st.privacy_active; onClicked: root.runAction(["--privacy-toggle"], "Toggled Meeting Privacy") }
                                    PillButton { label: "󰍬 Fix Video-Call Audio"; primaryStyle: true; onClicked: root.runAction(["--fix-call-audio"], "Applied Call Audio fix") }
                                }

                                GroupedCard {
                                    SettingRow {
                                        title: "Live Hardware Sensors"
                                        subtitle: "Real-time /dev/video* camera and PipeWire capture monitoring"
                                        MW.MWBadge { text: (root.st.privacy_status && root.st.privacy_status.cam) ? "Cam IN USE" : "Cam Idle"; tone: (root.st.privacy_status && root.st.privacy_status.cam) ? "warning" : "success" }
                                        MW.MWBadge { text: (root.st.privacy_status && root.st.privacy_status.mic) ? "Mic ACTIVE" : "Mic Idle"; tone: (root.st.privacy_status && root.st.privacy_status.mic) ? "warning" : "success" }
                                    }
                                    RowDivider {}
                                    SwitchRow { title: "Auto-Enable Privacy on Screen Share"; checked: Boolean(root.cfgGet("privacy", "auto_meeting_on_share", true)); onToggled: root.runAction(["--toggle", "privacy.auto_meeting_on_share"], "Updated privacy") }
                                    RowDivider {}
                                    SwitchRow { title: "Shield Notification & Clipboard Previews"; checked: Boolean(root.cfgGet("privacy", "shield_previews", true)); onToggled: root.runAction(["--toggle", "privacy.shield_previews"], "Updated privacy") }
                                    RowDivider {}
                                    SwitchRow { title: "Redact Sensitive Apps (Password Managers)"; checked: Boolean(root.cfgGet("privacy", "redact_sensitive_apps", true)); onToggled: root.runAction(["--toggle", "privacy.redact_sensitive_apps"], "Updated privacy") }
                                    RowDivider {}
                                    SwitchRow { title: "Strict Privacy on Lock (Alt+P)"; subtitle: "Conceals avatar, Wi-Fi SSID, notifications, weather & media"; checked: Boolean(root.lockGet("strict_privacy", false)); onToggled: root.runAction(["--lock-toggle", "strict_privacy"], "Updated strict privacy") }
                                }

                                SectionHeader { text: "AUTHENTICATION STACK & AUDIT" }
                                GroupedCard {
                                    SwitchRow { title: "Fingerprint Authentication (fprintd)"; checked: Boolean(root.lockGet("fingerprint", false)); onToggled: root.runAction(["--lock-toggle", "fingerprint"], "Updated fingerprint") }
                                    RowDivider {}
                                    SwitchRow { title: "Hardware Security Key (FIDO2 / U2F)"; checked: Boolean(root.lockGet("fido2", true)); onToggled: root.runAction(["--lock-toggle", "fido2"], "Updated FIDO2") }
                                    RowDivider {}
                                    SwitchRow { title: "Post-Unlock Security Summary"; checked: Boolean(root.lockGet("post_unlock_summary", true)); onToggled: root.runAction(["--lock-toggle", "post_unlock_summary"], "Updated summary") }
                                    RowDivider {}
                                    SettingRow {
                                        title: "Failed Attempts (24h)"
                                        subtitle: (root.st && root.st.lock_security && root.st.lock_security.lastSummary && root.st.lock_security.lastSummary.unlockedAt)
                                            ? ("Last unlock: " + String(root.st.lock_security.lastSummary.unlockedAt) + " (" + String(root.st.lock_security.lastSummary.unlockedBy || "password") + ")")
                                            : "No failed unlock attempts recorded"
                                        MW.MWBadge { text: String((root.st && root.st.lock_security) ? (root.st.lock_security.fails24h || 0) : 0); monospace: true; tone: (root.st && root.st.lock_security && Number(root.st.lock_security.fails24h || 0) > 0) ? "warning" : "success" }
                                        PillButton { label: "Clear Audit"; onClicked: root.runAction(["--lock-audit-clear"], "Cleared audit log") }
                                    }
                                }
                            }

                            // =================================================
                            // 12. INTELLIGENCE
                            // =================================================
                            ColumnLayout {
                                visible: root.activeTab === "intelligence"
                                Layout.fillWidth: true; spacing: 12

                                GroupedCard {
                                    SwitchRow { title: "Offline 4-Language DSA Code Engine"; subtitle: "Isolated strictly inside the Launcher Code tab (never appears in All)"; checked: Boolean(root.cfgGet("intelligence", "code_engine_enabled", true)); onToggled: root.runAction(["--toggle", "intelligence.code_engine_enabled"], "Toggled DSA Code Engine") }
                                    RowDivider {}
                                    SwitchRow { title: "Scientific Engine 2D Plotting"; subtitle: "Render coordinate plots for 'plot <expr>' queries"; checked: Boolean(root.cfgGet("intelligence", "math_plotting", true)); onToggled: root.runAction(["--toggle", "intelligence.math_plotting"], "Toggled Math Plotting") }
                                    RowDivider {}
                                    SwitchRow { title: "Opt-In Contextual Desktop Search"; checked: Boolean(root.cfgGet("intelligence", "contextual_desktop", false)); onToggled: root.runAction(["--toggle", "intelligence.contextual_desktop"], "Toggled Contextual Search") }
                                    RowDivider {}
                                    SwitchRow { title: "Clipboard & Screenshot OCR Context"; checked: Boolean(root.cfgGet("intelligence", "ocr_context", false)); onToggled: root.runAction(["--toggle", "intelligence.ocr_context"], "Toggled OCR Context") }
                                    RowDivider {}
                                    SettingRow {
                                        title: "AI Provider"
                                        Repeater { model: ["auto", "ollama", "gemini", "claude"]; delegate: PillButton { required property string modelData; label: modelData; active: String(root.cfgGet("ai", "provider", "auto")) === modelData; onClicked: root.runAction(["--set", "ai.provider", JSON.stringify(modelData)], "AI -> " + modelData) } }
                                    }
                                    RowDivider {}
                                    SettingRow {
                                        title: "Local Ollama Model"
                                        MW.MWTextField { id: ollamaInput; implicitWidth: 210; showIcon: false; monospace: true; text: String(root.cfgGet("ai", "ollama_model", "qwen2.5:7b")) }
                                        PillButton { label: "Save"; primaryStyle: true; onClicked: root.runAction(["--set", "ai.ollama_model", JSON.stringify(ollamaInput.text.trim() || "qwen2.5:7b")], "Saved model") }
                                    }
                                }
                            }

                            // =================================================
                            // 13. EXTENSIONS
                            // =================================================
                            ColumnLayout {
                                visible: root.activeTab === "extensions"
                                Layout.fillWidth: true; spacing: 12

                                GroupedCard {
                                    SettingRow {
                                        visible: (root.st.extensions || []).length === 0
                                        title: "No Extensions Installed"
                                        subtitle: "Place manifest-validated extensions in extensions/ or ~/.config/waybar-shell/extensions/"
                                    }
                                    Repeater {
                                        model: root.st.extensions || []
                                        delegate: ColumnLayout {
                                            id: extRow; required property var modelData; required property int index
                                            Layout.fillWidth: true; spacing: 0
                                            RowDivider { visible: extRow.index > 0 }
                                            SettingRow {
                                                title: extRow.modelData.name + " (v" + extRow.modelData.version + ")"
                                                subtitle: "[" + extRow.modelData.tier + "] Scopes: " + (extRow.modelData.permissions || []).join(", ")
                                                MW.MWBadge { text: extRow.modelData.valid ? "Valid" : "Invalid"; tone: extRow.modelData.valid ? "success" : "error" }
                                                PillButton { label: "Test"; onClicked: root.runAction(["--run-ext", extRow.modelData.id], "Tested " + extRow.modelData.name) }
                                            }
                                        }
                                    }
                                }
                            }

                            // =================================================
                            // 14. SYSTEM
                            // =================================================
                            ColumnLayout {
                                visible: root.activeTab === "system"
                                Layout.fillWidth: true; spacing: 12

                                Flow {
                                    Layout.fillWidth: true; spacing: 8
                                    PillButton { label: "󰆓 Create Snapshot"; primaryStyle: true; onClicked: root.runAction(["--snapshot-create", "manual"], "Created snapshot") }
                                    PillButton { label: "↺ Config Rollback"; onClicked: root.runAction(["--studio-rollback"], "Rolled back latest backup") }
                                    PillButton { label: "󰆓 Export Backup"; onClicked: root.runAction(["--export-snapshot"], "Exported snapshot") }
                                    PillButton { label: "󰓦 Export Diagnostics"; onClicked: root.runAction(["--export-diagnostics"], "Saved diagnostics-report.txt") }
                                    PillButton { label: "󰚰 Update Shell"; onClicked: root.runAction(["--run-update"], "Opened updater") }
                                    PillButton { label: "󰓦 Doctor --lint"; onClicked: root.runAction(["--run-doctor"], "Opened diagnostics") }
                                    PillButton { label: "󰁪 Doctor --fix"; onClicked: root.runAction(["--run-doctor-fix"], "Opened recovery") }
                                    PillButton { label: "󰑓 Restart Target"; onClicked: root.runAction(["--restart-shell"], "Restarted shell target") }
                                }

                                SectionHeader { text: "CONFIGURATION SNAPSHOTS" }
                                GroupedCard {
                                    Repeater {
                                        model: root.st.snapshots || []
                                        delegate: ColumnLayout {
                                            id: snapRow; required property var modelData; required property int index
                                            Layout.fillWidth: true; spacing: 0
                                            RowDivider { visible: snapRow.index > 0 }
                                            Item {
                                                Layout.fillWidth: true; height: 42
                                                RowLayout {
                                                    anchors.fill: parent; anchors.leftMargin: 16; anchors.rightMargin: 16; spacing: 10
                                                    Text { text: snapRow.modelData.name; color: DS.Tokens.textPrimary; font.family: DS.Tokens.fontMono; font.pixelSize: 12; elide: Text.ElideRight; Layout.fillWidth: true }
                                                    MW.MWBadge { text: snapRow.modelData.label || "manual" }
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
                                            id: svcRow; required property var modelData; required property int index
                                            Layout.fillWidth: true; spacing: 0
                                            RowDivider { visible: svcRow.index > 0 }
                                            Item {
                                                Layout.fillWidth: true; height: 42
                                                RowLayout {
                                                    anchors.fill: parent; anchors.leftMargin: 16; anchors.rightMargin: 16; spacing: 10
                                                    Rectangle { width: 8; height: 8; radius: 4; color: svcRow.modelData.active ? DS.Tokens.success : DS.Tokens.warning }
                                                    Text { text: svcRow.modelData.name; color: DS.Tokens.textPrimary; font.family: DS.Tokens.fontMono; font.pixelSize: 12; Layout.fillWidth: true }
                                                    MW.MWBadge { text: svcRow.modelData.state; tone: svcRow.modelData.active ? "success" : "warning" }
                                                    PillButton { label: "Restart"; onClicked: root.runAction(["--service-restart", svcRow.modelData.name], "Restarted " + svcRow.modelData.name) }
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            // =================================================
                            // 15. ABOUT MILKYWAY
                            // =================================================
                            ColumnLayout {
                                visible: root.activeTab === "about"
                                Layout.fillWidth: true; spacing: 12

                                GroupedCard {
                                    Item {
                                        Layout.fillWidth: true; implicitHeight: 110
                                        RowLayout {
                                            anchors.fill: parent; anchors.margins: 18; spacing: 18
                                            Image {
                                                width: 68; height: 68
                                                source: "file://" + ((root.st && root.st.repo_dir) ? (root.st.repo_dir + "/assets/icons/milkyway-settings.svg") : (root.settingsDir + "/../assets/icons/milkyway-settings.svg"))
                                                sourceSize: Qt.size(136, 136)
                                                fillMode: Image.PreserveAspectFit
                                                smooth: true
                                            }
                                            ColumnLayout {
                                                Layout.fillWidth: true; spacing: 3
                                                Text { text: "Milkyway Shell"; color: DS.Tokens.textPrimary; font.family: DS.Tokens.fontSans; font.pixelSize: 20; font.weight: Font.Bold }
                                                Text { text: "Version " + (root.st.version || "9.0.0") + " · Unified Rust Core & Quickshell Platform"; color: DS.Tokens.accent; font.family: DS.Tokens.fontMono; font.pixelSize: 12 }
                                                Text { text: (root.st.distro ? root.st.distro.pretty : "Linux") + " · Kernel " + (root.st.system_meta ? root.st.system_meta.kernel : ""); color: DS.Tokens.textMuted; font.family: DS.Tokens.fontSans; font.pixelSize: 12 }
                                            }
                                        }
                                    }
                                    RowDivider {}
                                    SettingRow { title: "Configuration Schema"; subtitle: "v" + String(root.cfgGet("", "schema_version", 900) || (root.st.cfg ? root.st.cfg.schema_version : 900)); MW.MWBadge { text: "IPC Protocol v2"; monospace: true; tone: "accent" } }
                                    RowDivider {}
                                    SettingRow { title: "Rust Daemon Runtime"; subtitle: (root.st.daemon_health && root.st.daemon_health.ping && root.st.daemon_health.ping.ok) ? ("milkywayd active (" + (root.st.daemon_health.ping.runtime || "rust") + ")") : "milkywayd offline"; MW.MWBadge { text: (root.st.daemon_health && root.st.daemon_health.ping && root.st.daemon_health.ping.ok) ? "Connected" : "Standby"; tone: (root.st.daemon_health && root.st.daemon_health.ping && root.st.daemon_health.ping.ok) ? "success" : "warning" } }
                                    RowDivider {}
                                    SettingRow { title: "Config File"; subtitle: root.st.system_meta ? root.st.system_meta.cfg_file : "~/.config/waybar-shell/config.json" }
                                    RowDivider {}
                                    SettingRow { title: "Repository"; subtitle: root.st.repo_dir || "" }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
