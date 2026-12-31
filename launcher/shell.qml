// shell.qml — Modern animated Raycast/Spotlight glass launcher backed by Hybrid Fuzzy+Semantic daemon.
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets

ShellRoot {
    id: root

    readonly property string launcherDir: Quickshell.env("HOME") + "/.config/launcher"

    property bool isOpen: false
    property bool surfaceShown: false
    property string activeTab: "all"
    property int currentIndex: 0
    property int reqSeq: 0
    property string hintText: "Type math/integral/det/triangle, ? question, :emoji, >cmd"
    property var heroItem: null
    property var results: []
    property string wifiPromptSsid: ""
    property string selectedCodeLang: "python"

    property var tabs: [
        { id: "all",     label: "All",     icon: "󰍉" },
        { id: "ai",      label: "AI",      icon: "󰚩" },
        { id: "code",    label: "Code",    icon: "󰅩" },
        { id: "apps",    label: "Apps",    icon: "󰀻" },
        { id: "files",   label: "Files",   icon: "󰈞" },
        { id: "clip",    label: "Clip",    icon: "󰅍" },
        { id: "emoji",   label: "Emoji",   icon: "󰞅" },
        { id: "windows", label: "Windows", icon: "󱂬" },
        { id: "notes",   label: "Notes",   icon: "󰠮" },
        { id: "tasks",   label: "Tasks",   icon: "󰄲" }
    ]

    Theme { id: theme }

    // Persistent search-engine daemon (zero Python startup latency per keystroke)
    Process {
        id: engineProc
        running: true
        stdinEnabled: true
        command: ["python3", "-u", root.launcherDir + "/search-engine.py", "--daemon"]
        stdout: SplitParser {
            onRead: data => root.handleEngineLine(data)
        }
        onExited: (code, status) => {
            restartTimer.start();
        }
    }

    Timer {
        id: restartTimer
        interval: 400
        repeat: false
        onTriggered: {
            if (!engineProc.running) engineProc.running = true;
        }
    }

    Timer {
        id: queryDebounce
        interval: 16
        repeat: false
        onTriggered: root.sendQuery()
    }

    Timer {
        id: closeTimer
        interval: 175
        repeat: false
        onTriggered: {
            if (!root.isOpen) {
                root.surfaceShown = false;
                root.wifiPromptSsid = "";
            }
        }
    }

    IpcHandler {
        target: "launcher"
        function toggle(): void {
            if (root.isOpen) root.closeLauncher();
            else root.openLauncher("all", "");
        }
        function open(): void {
            root.openLauncher("all", "");
        }
        function close(): void {
            root.closeLauncher();
        }
        function openTab(tabName: string): void {
            root.openLauncher(tabName || "all", "");
        }
    }

    function openLauncher(tabName, initialText) {
        closeTimer.stop();
        root.wifiPromptSsid = "";
        root.activeTab = tabName || "all";
        root.surfaceShown = true;
        root.isOpen = true;
        if (searchInputRef) {
            searchInputRef.text = initialText || "";
            searchInputRef.forceActiveFocus();
        }
        root.sendQuery();
    }

    function closeLauncher() {
        root.isOpen = false;
        closeTimer.restart();
    }

    function sendQuery() {
        if (!engineProc.running) engineProc.running = true;
        root.reqSeq += 1;
        const payload = JSON.stringify({
            cmd: "query",
            seq: root.reqSeq,
            tab: root.activeTab,
            text: searchInputRef ? searchInputRef.text : ""
        });
        engineProc.write(payload + "\n");
    }

    function activeItemPayload(item) {
        if (!item) return "";
        if (item.codeLangs && item.codeLangs[root.selectedCodeLang]) {
            return item.codeLangs[root.selectedCodeLang];
        }
        return item.payload || item.title || "";
    }

    function activateItem(item) {
        if (!item) return;
        root.reqSeq += 1;
        const pay = (item.codeLangs && item.action === "copy") ? activeItemPayload(item) : (item.payload || "");
        const payload = JSON.stringify({
            cmd: "exec",
            seq: root.reqSeq,
            tab: root.activeTab,
            query: searchInputRef ? searchInputRef.text : "",
            action: item.action || "",
            payload: pay
        });
        engineProc.write(payload + "\n");
    }

    function addTaskFromInput() {
        const txt = searchInputRef ? searchInputRef.text.trim() : "";
        if (!txt) {
            root.activeTab = "tasks";
            root.sendQuery();
            if (searchInputRef) searchInputRef.forceActiveFocus();
            return;
        }
        root.activateItem({ action: "add_task", payload: txt });
        if (searchInputRef) searchInputRef.forceActiveFocus();
    }

    function submitWifiPassword(pw) {
        if (!root.wifiPromptSsid) return;
        root.reqSeq += 1;
        const ssid = root.wifiPromptSsid;
        root.wifiPromptSsid = "";
        engineProc.write(JSON.stringify({
            cmd: "exec",
            seq: root.reqSeq,
            tab: root.activeTab,
            query: "",
            action: "wifi_password",
            payload: ssid + "\t" + pw
        }) + "\n");
        if (searchInputRef) searchInputRef.forceActiveFocus();
    }

    function handleEngineLine(raw) {
        const s = raw.trim();
        if (!s) return;
        let obj = null;
        try { obj = JSON.parse(s); } catch (e) { return; }
        if (!obj) return;

        if (obj.close === true) {
            root.closeLauncher();
            return;
        }
        if (obj.needPasswordFor) {
            root.wifiPromptSsid = obj.needPasswordFor;
            if (pwInputRef) {
                pwInputRef.text = "";
                pwInputRef.forceActiveFocus();
            }
            return;
        }
        if (Array.isArray(obj.tabs) && obj.tabs.length > 0) {
            root.tabs = obj.tabs;
        }
        if (obj.tab && obj.tab !== root.activeTab) {
            root.activeTab = obj.tab;
        }
        if (obj.setQuery !== undefined && searchInputRef) {
            searchInputRef.text = obj.setQuery;
        }
        if (obj.items !== undefined) {
            root.results = obj.items;
            root.currentIndex = root.results.length > 0 ? 0 : -1;
            if (listViewRef) listViewRef.positionViewAtBeginning();
        }
        if (obj.hero !== undefined) {
            root.heroItem = obj.hero;
        }
        if (obj.hint !== undefined) {
            root.hintText = obj.hint;
        }
    }

    function cycleTab(step) {
        let idx = 0;
        for (let i = 0; i < tabs.length; i++) {
            if (tabs[i].id === root.activeTab) { idx = i; break; }
        }
        const nextIdx = (idx + step + tabs.length) % tabs.length;
        root.activeTab = tabs[nextIdx].id;
        root.sendQuery();
    }

    property var searchInputRef: null
    property var pwInputRef: null
    property var listViewRef: null

    readonly property var selectedItem: (root.currentIndex >= 0 && root.currentIndex < root.results.length)
        ? root.results[root.currentIndex]
        : null

    onSelectedItemChanged: {
        if (selectedItem && selectedItem.activeLang) {
            root.selectedCodeLang = selectedItem.activeLang;
        }
    }

    PanelWindow {
        id: overlayWin
        visible: root.surfaceShown
        screen: Quickshell.screens.length > 0 ? Quickshell.screens[0] : null
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "quickshell-launcher"
        WlrLayershell.keyboardFocus: root.isOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        onVisibleChanged: {
            if (visible && root.searchInputRef) {
                root.searchInputRef.forceActiveFocus();
            }
        }

        // Animated dimmed backdrop; click outside card to close
        Rectangle {
            anchors.fill: parent
            color: theme.backdropDim
            opacity: root.isOpen ? 1.0 : 0.0
            Behavior on opacity {
                NumberAnimation { duration: 190; easing.type: Easing.OutCubic }
            }
            MouseArea {
                anchors.fill: parent
                onClicked: root.closeLauncher()
            }
        }

        // Centered Glass Launcher Card
        Item {
            id: cardHost
            width: Math.min(860, overlayWin.width - 48)
            height: mainCard.implicitHeight
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            anchors.topMargin: Math.max(48, Math.round((overlayWin.height - 580) * 0.36))

            opacity: root.isOpen ? 1.0 : 0.0
            scale: root.isOpen ? 1.0 : 0.945
            transform: Translate {
                y: root.isOpen ? 0 : 16
                Behavior on y {
                    NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
                }
            }
            Behavior on opacity {
                NumberAnimation { duration: 190; easing.type: Easing.OutCubic }
            }
            Behavior on scale {
                NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
            }

            // Swallow clicks inside the card so backdrop MouseArea doesn't close it
            MouseArea {
                anchors.fill: parent
                onClicked: {}
            }

            Rectangle {
                id: mainCard
                width: parent.width
                implicitHeight: contentCol.implicitHeight + 28
                radius: theme.cardRadiusPx
                color: theme.bgWindow
                border.width: theme.ctrlBorderPx
                border.color: theme.borderAccent
                clip: true

                Behavior on implicitHeight {
                    NumberAnimation { duration: theme.animMs; easing.type: Easing.OutCubic }
                }

                // Subtle top specular sheen for modern glass polish
                Rectangle {
                    visible: !theme.isMinimal && !theme.isHardShadow
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.margins: 1
                    height: 1
                    radius: 1
                    color: Qt.rgba(1, 1, 1, 0.14)
                }

                Column {
                    id: contentCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 14
                    spacing: 10

                    // 1. Search Input Bar
                    Rectangle {
                        id: searchBox
                        width: parent.width
                        height: 52
                        radius: theme.subRadiusPx
                        color: theme.bgInput
                        border.width: theme.ctrlBorderPx
                        border.color: searchInput.activeFocus ? theme.accent : theme.borderSubtle

                        Behavior on border.color {
                            ColorAnimation { duration: theme.animMs }
                        }

                        Row {
                            anchors.fill: parent
                            anchors.leftMargin: 15
                            anchors.rightMargin: 12
                            spacing: 11

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "󰍉"
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 18
                                color: theme.accent
                            }

                            Item {
                                width: root.activeTab === "tasks" ? (parent.width - 186) : (parent.width - 145)
                                height: parent.height

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: parent.width
                                    elide: Text.ElideRight
                                    text: root.activeTab === "tasks"
                                        ? "Type a new task and click + or press Enter..."
                                        : "Milkyway Shell — Search apps, =math, :emoji, >cmd, or ask naturally..."
                                    font.family: "Inter"
                                    font.pixelSize: 14
                                    color: theme.textMuted
                                    visible: searchInput.text.length === 0
                                }

                                TextInput {
                                    id: searchInput
                                    anchors.fill: parent
                                    verticalAlignment: TextInput.AlignVCenter
                                    font.family: "Inter"
                                    font.pixelSize: 15
                                    color: theme.textPrimary
                                    selectionColor: theme.accent
                                    selectedTextColor: theme.onAccent
                                    clip: true
                                    focus: true

                                    Component.onCompleted: root.searchInputRef = searchInput

                                    onTextChanged: {
                                        queryDebounce.restart();
                                    }

                                    Keys.onPressed: event => {
                                        if (event.key === Qt.Key_Escape) {
                                            if (root.wifiPromptSsid) {
                                                root.wifiPromptSsid = "";
                                            } else if (searchInput.text.length > 0 || root.activeTab !== "all") {
                                                searchInput.text = "";
                                                root.activeTab = "all";
                                                root.sendQuery();
                                            } else {
                                                root.closeLauncher();
                                            }
                                            event.accepted = true;
                                        } else if (event.key === Qt.Key_Tab) {
                                            root.cycleTab(1);
                                            event.accepted = true;
                                        } else if (event.key === Qt.Key_Backtab) {
                                            root.cycleTab(-1);
                                            event.accepted = true;
                                        } else if (event.key === Qt.Key_Down || (event.key === Qt.Key_N && (event.modifiers & Qt.ControlModifier))) {
                                            if (root.results.length > 0) {
                                                root.currentIndex = (root.currentIndex + 1) % root.results.length;
                                                listView.positionViewAtIndex(root.currentIndex, ListView.Contain);
                                            }
                                            event.accepted = true;
                                        } else if (event.key === Qt.Key_Up || (event.key === Qt.Key_P && (event.modifiers & Qt.ControlModifier))) {
                                            if (root.results.length > 0) {
                                                root.currentIndex = (root.currentIndex - 1 + root.results.length) % root.results.length;
                                                listView.positionViewAtIndex(root.currentIndex, ListView.Contain);
                                            }
                                            event.accepted = true;
                                        } else if (event.key === Qt.Key_PageDown) {
                                            if (root.results.length > 0) {
                                                root.currentIndex = Math.min(root.results.length - 1, root.currentIndex + 7);
                                                listView.positionViewAtIndex(root.currentIndex, ListView.Contain);
                                            }
                                            event.accepted = true;
                                        } else if (event.key === Qt.Key_PageUp) {
                                            if (root.results.length > 0) {
                                                root.currentIndex = Math.max(0, root.currentIndex - 7);
                                                listView.positionViewAtIndex(root.currentIndex, ListView.Contain);
                                            }
                                            event.accepted = true;
                                        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                            if (root.activeTab === "tasks" && searchInput.text.trim().length > 0 && root.results.length === 0) {
                                                root.addTaskFromInput();
                                            } else if (root.selectedItem) {
                                                root.activateItem(root.selectedItem);
                                            } else if (root.activeTab === "tasks" && searchInput.text.trim().length > 0) {
                                                root.addTaskFromInput();
                                            }
                                            event.accepted = true;
                                        } else if (event.key === Qt.Key_Delete) {
                                            if (root.selectedItem && root.selectedItem.isTask) {
                                                root.activateItem({ action: "del_task", payload: root.selectedItem.taskId });
                                                event.accepted = true;
                                            }
                                        } else if (event.key === Qt.Key_C && (event.modifiers & Qt.ControlModifier) && searchInput.selectedText.length === 0) {
                                            if (root.selectedItem) {
                                                root.activateItem({ action: "copy", payload: root.activeItemPayload(root.selectedItem) });
                                            }
                                            event.accepted = true;
                                        }
                                    }
                                }
                            }

                            // Clear button (smoothly appears when typing)
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 24
                                height: 24
                                radius: 12
                                color: clearMouse.containsMouse ? theme.bgHover : "transparent"
                                opacity: searchInput.text.length > 0 ? 1.0 : 0.0
                                visible: opacity > 0.01
                                Behavior on opacity { NumberAnimation { duration: 120 } }

                                Text {
                                    anchors.centerIn: parent
                                    text: "󰅖"
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 12
                                    color: theme.textSecondary
                                }
                                MouseArea {
                                    id: clearMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        searchInput.text = "";
                                        searchInput.forceActiveFocus();
                                    }
                                }
                            }

                            // + Add Task Button (Tasks tab only)
                            Rectangle {
                                id: addTaskBtn
                                visible: root.activeTab === "tasks"
                                anchors.verticalCenter: parent.verticalCenter
                                readonly property bool readyToAdd: searchInput.text.trim().length > 0
                                readonly property bool highlightPlus: readyToAdd || root.activeTab === "tasks"
                                width: visible ? 28 : 0
                                height: 28
                                radius: 8
                                color: plusMouse.containsMouse
                                    ? theme.accent
                                    : (highlightPlus ? Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.22) : theme.bgElevated)
                                border.width: 1
                                border.color: highlightPlus ? theme.accent : theme.borderSubtle
                                Behavior on color { ColorAnimation { duration: 120 } }

                                Text {
                                    anchors.centerIn: parent
                                    text: "+"
                                    font.family: "Inter"
                                    font.pixelSize: 17
                                    font.weight: Font.Bold
                                    color: plusMouse.containsMouse ? theme.onAccent : (addTaskBtn.highlightPlus ? theme.accent : theme.textSecondary)
                                }

                                MouseArea {
                                    id: plusMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.addTaskFromInput()
                                }
                            }

                            // Mode/Engine pill badge
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: modeTxt.implicitWidth + 16
                                height: 26
                                radius: 8
                                color: theme.bgElevated
                                border.width: 1
                                border.color: theme.borderAccent

                                Text {
                                    id: modeTxt
                                    anchors.centerIn: parent
                                    text: root.activeTab === "all" ? "Fuzzy + AI" : root.activeTab.toUpperCase()
                                    font.family: "Inter"
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                    color: theme.accent
                                }
                            }
                        }
                    }

                    // 2. Animated Category Pill Switcher (scrollable for built-in + custom tabs)
                    Flickable {
                        width: parent.width
                        height: 34
                        clip: true
                        contentWidth: tabRow.implicitWidth
                        contentHeight: 34
                        interactive: contentWidth > width
                        boundsBehavior: Flickable.StopAtBounds

                        Row {
                            id: tabRow
                            height: 34
                            spacing: 6

                            Repeater {
                                model: root.tabs
                                delegate: Rectangle {
                                    readonly property bool active: root.activeTab === modelData.id
                                    height: 32
                                    width: tabInner.implicitWidth + 22
                                    radius: 10
                                    color: active ? theme.bgElevated : (tabMouse.containsMouse ? theme.bgHover : theme.bgCard)
                                    border.width: 1
                                    border.color: active ? theme.borderAccent : "transparent"

                                    Behavior on color { ColorAnimation { duration: 130 } }
                                    Behavior on border.color { ColorAnimation { duration: 130 } }

                                    Row {
                                        id: tabInner
                                        anchors.centerIn: parent
                                        spacing: 6

                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: modelData.icon
                                            font.family: "JetBrainsMono Nerd Font"
                                            font.pixelSize: 12
                                            color: active ? theme.accent : theme.textSecondary
                                        }
                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: modelData.label
                                            font.family: "Inter"
                                            font.pixelSize: 12
                                            font.weight: active ? Font.DemiBold : Font.Medium
                                            color: active ? theme.textPrimary : theme.textSecondary
                                        }
                                    }

                                    MouseArea {
                                        id: tabMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            root.activeTab = modelData.id;
                                            root.sendQuery();
                                            searchInput.forceActiveFocus();
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // 3. Inline Wi-Fi Password Prompt (only shown when connecting to secured SSID)
                    Rectangle {
                        visible: root.wifiPromptSsid.length > 0
                        width: parent.width
                        height: visible ? 50 : 0
                        radius: 12
                        color: theme.bgElevated
                        border.width: 1
                        border.color: theme.accent

                        Row {
                            anchors.fill: parent
                            anchors.margins: 10
                            spacing: 10

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "󰌾  Password for " + root.wifiPromptSsid + ":"
                                font.family: "Inter"
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                                color: theme.accent
                            }

                            TextInput {
                                id: pwInput
                                width: parent.width - 280
                                height: parent.height
                                verticalAlignment: TextInput.AlignVCenter
                                echoMode: TextInput.Password
                                font.family: "Inter"
                                font.pixelSize: 13
                                color: theme.textPrimary
                                clip: true

                                Component.onCompleted: root.pwInputRef = pwInput

                                Keys.onReturnPressed: root.submitWifiPassword(pwInput.text)
                                Keys.onEscapePressed: {
                                    root.wifiPromptSsid = "";
                                    searchInput.forceActiveFocus();
                                }
                            }
                        }
                    }

                    // 4. Instant Hero Answer Card (Math / Unit / Color / Clock while typing)
                    Rectangle {
                        id: heroCard
                        visible: root.heroItem !== null
                        width: parent.width
                        height: visible ? 64 : 0
                        radius: theme.subRadiusPx
                        color: theme.bgElevated
                        border.width: theme.ctrlBorderPx
                        border.color: theme.borderAccent
                        clip: true

                        Behavior on height {
                            NumberAnimation { duration: theme.animMs; easing.type: Easing.OutCubic }
                        }

                        Row {
                            anchors.fill: parent
                            anchors.leftMargin: 16
                            anchors.rightMargin: 16
                            spacing: 14

                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 38
                                height: 38
                                radius: 10
                                color: (root.heroItem && root.heroItem.colorHex) ? Qt.color(root.heroItem.colorHex) : theme.bgInput
                                border.width: 1
                                border.color: theme.borderAccent

                                Text {
                                    visible: !(root.heroItem && root.heroItem.colorHex)
                                    anchors.centerIn: parent
                                    text: (root.heroItem && root.heroItem.glyph) ? root.heroItem.glyph : "󰃬"
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 17
                                    color: theme.accent
                                }
                            }

                            Column {
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width - 140
                                spacing: 2

                                Text {
                                    width: parent.width
                                    elide: Text.ElideRight
                                    text: root.heroItem ? root.heroItem.title : ""
                                    font.family: "Inter"
                                    font.pixelSize: 18
                                    font.weight: Font.Bold
                                    color: theme.textPrimary
                                }
                                Text {
                                    width: parent.width
                                    elide: Text.ElideRight
                                    text: root.heroItem ? root.heroItem.subtitle : ""
                                    font.family: "Inter"
                                    font.pixelSize: 12
                                    color: theme.textSecondary
                                }
                            }

                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: heroTag.implicitWidth + 14
                                height: 24
                                radius: 8
                                color: theme.accent
                                Text {
                                    id: heroTag
                                    anchors.centerIn: parent
                                    text: root.heroItem ? root.heroItem.badge : "Instant"
                                    font.family: "Inter"
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                    color: theme.onAccent
                                }
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: if (root.heroItem) root.activateItem(root.heroItem)
                        }
                    }

                    // 5. Split Main Body: Kinetic Results List + Smooth Interactive ScrollBar + Smart Inspector Card
                    Row {
                        id: splitBody
                        width: parent.width
                        height: 356
                        spacing: 12

                        // Left: List + Animated Gliding Highlight + Interactive Pill ScrollBar
                        Item {
                            id: listContainer
                            width: root.selectedItem ? (parent.width - 262) : parent.width
                            height: parent.height

                            Behavior on width {
                                NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                            }

                            ListView {
                                id: listView
                                anchors.fill: parent
                                anchors.rightMargin: scrollTrack.visible ? 16 : 0
                                clip: true
                                model: root.results
                                currentIndex: root.currentIndex
                                spacing: 4
                                boundsBehavior: Flickable.StopAtBounds
                                highlightFollowsCurrentItem: true
                                highlightMoveDuration: 125
                                highlightResizeDuration: 100

                                Component.onCompleted: root.listViewRef = listView

                                // Gliding selection highlight bar
                                highlight: Rectangle {
                                    radius: theme.subRadiusPx
                                    color: theme.bgElevated
                                    border.width: theme.ctrlBorderPx
                                    border.color: theme.borderAccent
                                }

                                // Smooth empty state
                                Text {
                                    anchors.centerIn: parent
                                    visible: listView.count === 0
                                    text: root.activeTab === "tasks"
                                        ? "No tasks yet — type above and click + (or press Enter) to add one"
                                        : (searchInput.text.length === 0 ? "Type to search apps, files, =math, ? AI, or >cmd" : "No matching results for \"" + searchInput.text + "\"")
                                    font.family: theme.fontBody
                                    font.pixelSize: 13
                                    color: theme.textMuted
                                }

                                delegate: Item {
                                    id: rowItem
                                    readonly property bool isTaskRow: !!modelData.isTask
                                    readonly property bool isTaskDone: !!modelData.taskDone
                                    readonly property bool hasCompHdr: isTaskRow && !!modelData.firstCompleted
                                    width: listView.width
                                    height: hasCompHdr ? 76 : (isTaskRow ? 50 : 48)
                                    readonly property bool isSel: ListView.isCurrentItem

                                    // Optional Completed section divider header above first completed task
                                    Item {
                                        visible: rowItem.hasCompHdr
                                        anchors.top: parent.top
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        height: rowItem.hasCompHdr ? 24 : 0

                                        Row {
                                            anchors.fill: parent
                                            anchors.leftMargin: 6
                                            anchors.rightMargin: 6
                                            spacing: 8

                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: "COMPLETED (" + (modelData.completedCount || 0) + ")"
                                                font.family: "JetBrainsMono Nerd Font"
                                                font.pixelSize: 10
                                                font.weight: Font.Bold
                                                color: theme.accent
                                            }

                                            Rectangle {
                                                anchors.verticalCenter: parent.verticalCenter
                                                width: Math.max(20, parent.width - 170)
                                                height: 1
                                                color: theme.borderSubtle
                                            }

                                            Rectangle {
                                                anchors.verticalCenter: parent.verticalCenter
                                                width: clrLbl.implicitWidth + 12
                                                height: 18
                                                radius: 6
                                                color: clrDoneMouse.containsMouse ? Qt.rgba(0.97, 0.44, 0.44, 0.22) : theme.bgCard
                                                border.width: 1
                                                border.color: clrDoneMouse.containsMouse ? "#f87171" : theme.borderSubtle

                                                Text {
                                                    id: clrLbl
                                                    anchors.centerIn: parent
                                                    text: "Clear Done"
                                                    font.family: "Inter"
                                                    font.pixelSize: 9
                                                    font.weight: Font.Medium
                                                    color: clrDoneMouse.containsMouse ? "#f87171" : theme.textMuted
                                                }
                                                MouseArea {
                                                    id: clrDoneMouse
                                                    anchors.fill: parent
                                                    hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: root.activateItem({ action: "clear_done_tasks", payload: "" })
                                                }
                                            }
                                        }
                                    }

                                    Item {
                                        id: rowBody
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        anchors.bottom: parent.bottom
                                        height: 48

                                        Rectangle {
                                            anchors.fill: parent
                                            radius: 11
                                            color: (!rowItem.isSel && rowHover.containsMouse) ? theme.bgHover : "transparent"
                                            Behavior on color { ColorAnimation { duration: 100 } }
                                        }

                                        MouseArea {
                                            id: rowHover
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onEntered: root.currentIndex = index
                                            onClicked: {
                                                root.currentIndex = index;
                                                root.activateItem(modelData);
                                            }
                                        }

                                        Row {
                                            anchors.fill: parent
                                            anchors.leftMargin: 10
                                            anchors.rightMargin: 10
                                            spacing: 11

                                            // Radio / Tick Button for Tasks OR Icon Box for Normal Items
                                            Item {
                                                anchors.verticalCenter: parent.verticalCenter
                                                width: 32
                                                height: 32

                                                // Radio / Tick Checkbox (Tasks only)
                                                Rectangle {
                                                    visible: rowItem.isTaskRow
                                                    anchors.centerIn: parent
                                                    width: 22
                                                    height: 22
                                                    radius: 11
                                                    color: rowItem.isTaskDone
                                                        ? theme.accent
                                                        : (tickMouse.containsMouse ? Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.16) : "transparent")
                                                    border.width: 2
                                                    border.color: (rowItem.isTaskDone || tickMouse.containsMouse || rowItem.isSel) ? theme.accent : theme.textMuted
                                                    Behavior on color { ColorAnimation { duration: 110 } }
                                                    Behavior on border.color { ColorAnimation { duration: 110 } }

                                                    Text {
                                                        anchors.centerIn: parent
                                                        text: "✓"
                                                        font.family: "Inter"
                                                        font.pixelSize: 12
                                                        font.weight: Font.Bold
                                                        color: rowItem.isTaskDone ? theme.onAccent : theme.accent
                                                        visible: rowItem.isTaskDone || tickMouse.containsMouse
                                                        opacity: rowItem.isTaskDone ? 1.0 : 0.65
                                                    }

                                                    MouseArea {
                                                        id: tickMouse
                                                        anchors.fill: parent
                                                        anchors.margins: -4
                                                        hoverEnabled: true
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: {
                                                            root.currentIndex = index;
                                                            root.activateItem({ action: "toggle_task", payload: modelData.taskId });
                                                        }
                                                    }
                                                }

                                                // Regular App / Swatch / Emoji Box (Non-task items)
                                                Rectangle {
                                                    visible: !rowItem.isTaskRow
                                                    anchors.fill: parent
                                                    radius: 9
                                                    color: modelData.colorHex ? Qt.color(modelData.colorHex) : Qt.rgba(1, 1, 1, 0.04)
                                                    border.width: modelData.colorHex ? 1 : 0
                                                    border.color: theme.borderAccent

                                                    IconImage {
                                                        visible: !modelData.colorHex && !!modelData.icon
                                                        anchors.centerIn: parent
                                                        width: 24
                                                        height: 24
                                                        implicitSize: 24
                                                        mipmap: true
                                                        asynchronous: true
                                                        source: modelData.icon ? Quickshell.iconPath(modelData.icon, "application-x-executable") : ""
                                                    }

                                                    Text {
                                                        visible: !modelData.colorHex && !modelData.icon
                                                        anchors.centerIn: parent
                                                        text: modelData.glyph || "󰍉"
                                                        font.family: modelData.badge === "Emoji" ? "Noto Color Emoji" : "JetBrainsMono Nerd Font"
                                                        font.pixelSize: modelData.badge === "Emoji" ? 18 : 15
                                                        color: rowItem.isSel ? theme.accent : theme.textSecondary
                                                    }
                                                }
                                            }

                                            // Title & Subtitle
                                            Column {
                                                anchors.verticalCenter: parent.verticalCenter
                                                width: rowItem.isTaskRow ? (parent.width - 158) : (parent.width - 122)
                                                spacing: 1
                                                opacity: rowItem.isTaskDone ? 0.62 : 1.0

                                                Text {
                                                    width: parent.width
                                                    elide: Text.ElideRight
                                                    text: modelData.title || ""
                                                    font.family: "Inter"
                                                    font.pixelSize: 13
                                                    font.weight: rowItem.isSel ? Font.DemiBold : Font.Medium
                                                    font.strikeout: rowItem.isTaskDone
                                                    color: rowItem.isTaskDone ? theme.textMuted : (rowItem.isSel ? "#FFFFFF" : theme.textPrimary)
                                                }

                                                Text {
                                                    width: parent.width
                                                    elide: Text.ElideRight
                                                    text: modelData.subtitle || ""
                                                    font.family: "Inter"
                                                    font.pixelSize: 11
                                                    color: theme.textSecondary
                                                }
                                            }

                                            // Right Badge (shows Completed / Task / Semantic Badge)
                                            Rectangle {
                                                anchors.verticalCenter: parent.verticalCenter
                                                width: badgeLbl.implicitWidth + 12
                                                height: 20
                                                radius: 6
                                                color: rowItem.isTaskDone
                                                    ? Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.16)
                                                    : (modelData.matchType === "semantic"
                                                        ? Qt.rgba(theme.accentAlt.r, theme.accentAlt.g, theme.accentAlt.b, 0.22)
                                                        : theme.bgCard)
                                                border.width: 1
                                                border.color: rowItem.isTaskDone
                                                    ? theme.borderAccent
                                                    : (modelData.matchType === "semantic"
                                                        ? Qt.rgba(theme.accentAlt.r, theme.accentAlt.g, theme.accentAlt.b, 0.45)
                                                        : theme.borderSubtle)

                                                Text {
                                                    id: badgeLbl
                                                    anchors.centerIn: parent
                                                    text: modelData.matchType === "semantic" ? (modelData.badge + " · Semantic") : (modelData.badge || "")
                                                    font.family: "Inter"
                                                    font.pixelSize: 10
                                                    font.weight: Font.Medium
                                                    color: rowItem.isTaskDone ? theme.accent : (modelData.matchType === "semantic" ? theme.accentAlt : theme.textMuted)
                                                }
                                            }

                                            // Task Delete Button (Tasks only)
                                            Rectangle {
                                                visible: rowItem.isTaskRow
                                                anchors.verticalCenter: parent.verticalCenter
                                                width: 26
                                                height: 26
                                                radius: 7
                                                color: delMouse.containsMouse ? Qt.rgba(0.97, 0.44, 0.44, 0.22) : theme.bgCard
                                                border.width: 1
                                                border.color: delMouse.containsMouse ? "#f87171" : theme.borderSubtle
                                                Behavior on color { ColorAnimation { duration: 100 } }

                                                Text {
                                                    anchors.centerIn: parent
                                                    text: "󰆴"
                                                    font.family: "JetBrainsMono Nerd Font"
                                                    font.pixelSize: 13
                                                    color: delMouse.containsMouse ? "#f87171" : theme.textMuted
                                                }

                                                MouseArea {
                                                    id: delMouse
                                                    anchors.fill: parent
                                                    hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: {
                                                        root.currentIndex = index;
                                                        root.activateItem({ action: "del_task", payload: modelData.taskId });
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            // Smooth Animated Pill ScrollBar (track click + thumb drag)
                            Rectangle {
                                id: scrollTrack
                                readonly property bool needed: listView.contentHeight > listView.height + 2
                                visible: needed
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.bottom: parent.bottom
                                anchors.topMargin: 2
                                anchors.bottomMargin: 2
                                width: (scrollDrag.containsMouse || scrollDrag.pressed) ? 10 : 7
                                radius: width / 2
                                color: theme.trackBg

                                Behavior on width {
                                    NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
                                }

                                readonly property real thumbFrac: needed ? Math.max(0.10, Math.min(1.0, listView.height / listView.contentHeight)) : 1.0
                                readonly property real maxScroll: Math.max(1, listView.contentHeight - listView.height)
                                readonly property real scrollPos: Math.max(0, Math.min(1.0, listView.contentY / maxScroll))

                                Rectangle {
                                    id: scrollThumb
                                    width: parent.width
                                    height: Math.max(28, parent.height * parent.thumbFrac)
                                    y: parent.scrollPos * (parent.height - height)
                                    radius: width / 2
                                    color: (scrollDrag.containsMouse || scrollDrag.pressed) ? theme.accent : Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.62)

                                    Behavior on color { ColorAnimation { duration: 120 } }
                                }

                                MouseArea {
                                    id: scrollDrag
                                    anchors.fill: parent
                                    anchors.leftMargin: -4
                                    anchors.rightMargin: -4
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor

                                    function jumpToY(mouseY) {
                                        const usable = Math.max(1, scrollTrack.height - scrollThumb.height);
                                        const frac = Math.max(0, Math.min(1, (mouseY - scrollThumb.height * 0.5) / usable));
                                        listView.contentY = frac * scrollTrack.maxScroll;
                                    }
                                    onPressed: mouse => jumpToY(mouse.y)
                                    onPositionChanged: mouse => { if (pressed) jumpToY(mouse.y); }
                                }
                            }
                        }

                        // Right: Context Inspector Card
                        Rectangle {
                            visible: root.selectedItem !== null
                            width: 250
                            height: parent.height
                            radius: theme.subRadiusPx
                            color: theme.bgCard
                            border.width: theme.ctrlBorderPx
                            border.color: theme.borderSubtle
                            clip: true

                            Column {
                                anchors.fill: parent
                                anchors.margins: 14
                                spacing: 10

                                // Preview Icon / Emoji / Swatch
                                Rectangle {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    width: 62
                                    height: 62
                                    radius: 16
                                    color: (root.selectedItem && root.selectedItem.colorHex)
                                        ? Qt.color(root.selectedItem.colorHex)
                                        : theme.bgElevated
                                    border.width: 1
                                    border.color: theme.borderAccent

                                    IconImage {
                                        visible: root.selectedItem && !root.selectedItem.colorHex && !!root.selectedItem.icon
                                        anchors.centerIn: parent
                                        width: 40
                                        height: 40
                                        implicitSize: 40
                                        mipmap: true
                                        source: (root.selectedItem && root.selectedItem.icon)
                                            ? Quickshell.iconPath(root.selectedItem.icon, "application-x-executable")
                                            : ""
                                    }

                                    Text {
                                        visible: root.selectedItem && !root.selectedItem.colorHex && !root.selectedItem.icon
                                        anchors.centerIn: parent
                                        text: (root.selectedItem && root.selectedItem.glyph) ? root.selectedItem.glyph : "󰍉"
                                        font.family: (root.selectedItem && root.selectedItem.badge === "Emoji") ? "Noto Color Emoji" : "JetBrainsMono Nerd Font"
                                        font.pixelSize: (root.selectedItem && root.selectedItem.badge === "Emoji") ? 30 : 24
                                        color: theme.accent
                                    }
                                }

                                Text {
                                    width: parent.width
                                    horizontalAlignment: Text.AlignHCenter
                                    elide: Text.ElideRight
                                    text: root.selectedItem ? root.selectedItem.title : ""
                                    font.family: "Inter"
                                    font.pixelSize: 14
                                    font.weight: Font.DemiBold
                                    color: theme.textPrimary
                                }

                                Rectangle {
                                    width: parent.width
                                    height: 1
                                    color: theme.borderSubtle
                                }

                                // Language Switcher for Code Snippets (C / C++ / Python / Java)
                                Row {
                                    visible: !!(root.selectedItem && root.selectedItem.codeLangs)
                                    width: parent.width
                                    spacing: 4

                                    Repeater {
                                        model: [
                                            { id: "c", label: "C" },
                                            { id: "cpp", label: "C++" },
                                            { id: "python", label: "Python" },
                                            { id: "java", label: "Java" }
                                        ]
                                        delegate: Rectangle {
                                            required property var modelData
                                            height: 24
                                            width: langLbl.implicitWidth + 14
                                            radius: 6
                                            color: root.selectedCodeLang === modelData.id ? theme.accent : theme.bgElevated
                                            border.width: 1
                                            border.color: root.selectedCodeLang === modelData.id ? theme.accent : theme.borderSubtle
                                            Text {
                                                id: langLbl
                                                anchors.centerIn: parent
                                                text: modelData.label
                                                font.family: "Inter"
                                                font.pixelSize: 10
                                                font.weight: Font.DemiBold
                                                color: root.selectedCodeLang === modelData.id ? theme.onAccent : theme.textSecondary
                                            }
                                            MouseArea {
                                                anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: root.selectedCodeLang = modelData.id
                                            }
                                        }
                                    }
                                }

                                Flickable {
                                    width: parent.width
                                    height: (root.selectedItem && root.selectedItem.codeLangs) ? (parent.height - 195) : (parent.height - 135)
                                    contentWidth: (root.selectedItem && root.selectedItem.codeLangs) ? Math.max(width, previewBody.implicitWidth) : width
                                    contentHeight: previewColInner.implicitHeight
                                    clip: true
                                    boundsBehavior: Flickable.StopAtBounds

                                    Column {
                                        id: previewColInner
                                        width: parent.width
                                        spacing: 8

                                        Image {
                                            visible: !!(root.selectedItem && root.selectedItem.plotPath)
                                            width: parent.width
                                            height: 112
                                            fillMode: Image.PreserveAspectFit
                                            source: (root.selectedItem && root.selectedItem.plotPath) ? ("file://" + root.selectedItem.plotPath) : ""
                                        }

                                        Text {
                                            id: previewBody
                                            width: parent.width
                                            wrapMode: (root.selectedItem && root.selectedItem.codeLangs) ? Text.NoWrap : Text.WordWrap
                                            text: {
                                                if (!root.selectedItem) return "";
                                                if (root.selectedItem.codeLangs) {
                                                    const code = root.selectedItem.codeLangs[root.selectedCodeLang] || "";
                                                    return code + "\n// Sample Input:\n" + (root.selectedItem.sampleInput || "") + "\n// Sample Output:\n" + (root.selectedItem.sampleOutput || "");
                                                }
                                                return root.selectedItem.preview || root.selectedItem.subtitle || "";
                                            }
                                            font.family: (root.selectedItem && root.selectedItem.codeLangs) ? "JetBrainsMono Nerd Font" : "Inter"
                                            font.pixelSize: (root.selectedItem && root.selectedItem.codeLangs) ? 10.5 : 12
                                            lineHeight: 1.32
                                            color: theme.textSecondary
                                        }
                                    }
                                }

                                Row {
                                    width: parent.width
                                    spacing: 6

                                    Rectangle {
                                        height: 22
                                        width: enterHint.implicitWidth + 12
                                        radius: 6
                                        color: theme.bgElevated
                                        Text {
                                            id: enterHint
                                            anchors.centerIn: parent
                                            text: (root.selectedItem && root.selectedItem.codeLangs)
                                                ? ("Enter · Copy " + root.selectedCodeLang.toUpperCase())
                                                : ((root.selectedItem && root.selectedItem.isTask) ? (root.selectedItem.taskDone ? "Enter · Reopen" : "Enter · Complete") : "Enter · Activate")
                                            font.family: "Inter"
                                            font.pixelSize: 10
                                            font.weight: Font.Medium
                                            color: theme.accent
                                        }
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: if (root.selectedItem) root.activateItem(root.selectedItem)
                                        }
                                    }
                                    Rectangle {
                                        height: 22
                                        width: copyHint.implicitWidth + 12
                                        radius: 6
                                        color: theme.bgCard
                                        border.width: 1
                                        border.color: theme.borderSubtle
                                        Text {
                                            id: copyHint
                                            anchors.centerIn: parent
                                            text: "Ctrl+C · Copy"
                                            font.family: "Inter"
                                            font.pixelSize: 10
                                            color: theme.textMuted
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // 6. Clean Bottom Status & Shortcuts Bar
                    Row {
                        width: parent.width
                        spacing: 12

                        Text {
                            width: parent.width - rightStatus.implicitWidth - 12
                            elide: Text.ElideRight
                            text: "↑↓ Navigate  ·  Enter Run  ·  Tab Category  ·  Mouse/Drag Scroll  ·  Esc Close"
                            font.family: "Inter"
                            font.pixelSize: 11
                            color: theme.textMuted
                        }

                        Text {
                            id: rightStatus
                            text: root.hintText
                            font.family: "Inter"
                            font.pixelSize: 11
                            font.weight: Font.Medium
                            color: theme.textSecondary
                        }
                    }
                }
            }
        }
    }
}
