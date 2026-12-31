// Milkyway Meridian v8.0.5 — Rebuilt Two-Pane Calendar, Planner, Feeds & Tasks Popover
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "design-system" as DS
import "components" as MW

ShellRoot {
    id: root

    readonly property string repoDir: {
        const p = String(Qt.resolvedUrl(".")).replace(/^file:\/\//, "");
        return p.replace(/\/ui\/quickshell\/calendar\/?$/, "");
    }
    readonly property string calScript: repoDir + "/eww/scripts/calendar.sh"
    readonly property string prodScript: repoDir + "/eww/scripts/productivity.sh"
    readonly property string stateDir: (Quickshell.env("XDG_CACHE_HOME") || (Quickshell.env("HOME") + "/.cache")) + "/waybar-shell"
    readonly property string ctlFile: stateDir + "/qs-calendar.json"
    readonly property string calStateFile: stateDir + "/cal-state.json"
    readonly property string barPos: DS.Tokens.tok.bar_position === "bottom" ? "bottom" : "top"

    property bool panelOpen: false
    property string activeTab: "planner" // planner | sync | tasks
    property bool busy: false
    property string selectedItemFilter: "all"
    property bool monthMenuOpen: false
    property bool yearMenuOpen: false

    readonly property var monthNames: ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
    readonly property var shortMonths: ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
    readonly property var yearList: {
        const arr = [];
        for (let y = 1900; y <= 2100; y++) arr.push(y);
        return arr;
    }

    property var cal: ({
        ym: "",
        year: 2026,
        month: 12,
        month_name: "December",
        title: "December 2026",
        today: "",
        selected_date: "",
        selected_label: "Today",
        weeks: [],
        day_items: [],
        agenda: [],
        next_label: "",
        next_url: "",
        next_ts: 0,
        next_in_min: -1,
        sync_status: "",
        sources: [],
        holiday_countries: [],
        holidays_telugu: false,
        extra_countries: [],
        tasks: [],
        stats: { month_events: 0, month_holidays: 0, open_tasks: 0, done_tasks: 0 }
    })

    readonly property var pendingTasks: {
        const list = Array.isArray(cal.tasks) ? cal.tasks : [];
        return list.filter(t => !t.done);
    }
    readonly property var completedTasks: {
        const list = Array.isArray(cal.tasks) ? cal.tasks : [];
        return list.filter(t => !!t.done);
    }
    readonly property bool viewingToday: {
        if (!cal.today || !cal.selected_date) return true;
        return cal.selected_date === cal.today && cal.ym === cal.today.slice(0, 7);
    }
    readonly property var flatDays: {
        const w = Array.isArray(cal.weeks) ? cal.weeks : [];
        const out = [];
        for (let r = 0; r < w.length; r++) {
            const row = Array.isArray(w[r]) ? w[r] : [];
            for (let c = 0; c < row.length; c++) out.push(row[c]);
        }
        return out;
    }
    readonly property var presetCountries: ([
        { code: "IN", label: "India" },
        { code: "US", label: "US" },
        { code: "GB", label: "UK" },
        { code: "CA", label: "CA" },
        { code: "AU", label: "AU" },
        { code: "DE", label: "DE" },
        { code: "JP", label: "JP" },
        { code: "SG", label: "SG" }
    ])

    function readCtl() {
        try {
            const raw = ctlView.text();
            if (!raw) return;
            const obj = JSON.parse(raw);
            if (!obj || typeof obj !== "object") return;
            const wantOpen = !!obj.open;
            if (obj.tab && ["planner", "sync", "tasks"].indexOf(String(obj.tab)) !== -1) {
                activeTab = String(obj.tab);
            }
            const becameOpen = wantOpen && !panelOpen;
            panelOpen = wantOpen;
            if (becameOpen) {
                readCalState();
                runCal(["--refresh-local"]);
            }
        } catch (e) {}
    }

    function readCalState() {
        try {
            const raw = calStateView.text();
            if (!raw) return;
            const obj = JSON.parse(raw);
            if (obj && typeof obj === "object" && obj.weeks) {
                cal = obj;
            }
        } catch (e) {}
    }

    function openCalendar(tabName) {
        if (tabName && ["planner", "sync", "tasks"].indexOf(String(tabName)) !== -1) {
            activeTab = String(tabName);
        }
        panelOpen = true;
        calStateView.reload();
        readCalState();
        runCal(["--refresh-local"]);
    }

    function hideCalendar() {
        monthMenuOpen = false;
        yearMenuOpen = false;
        panelOpen = false;
    }

    function setYearMonth(y, m) {
        const yy = Math.max(1, Math.min(9999, parseInt(y, 10) || 2026));
        const mm = Math.max(1, Math.min(12, parseInt(m, 10) || 1));
        const yStr = String(yy).padStart(4, "0");
        const mStr = (mm < 10 ? "0" : "") + String(mm);
        runCal(["--set-ym", yStr + "-" + mStr]);
    }

    function openYearMenu() {
        monthMenuOpen = false;
        yearMenuOpen = !yearMenuOpen;
        if (yearMenuOpen) {
            const curY = parseInt(cal.year || 2026, 10) || 2026;
            const idx = Math.max(0, Math.min(yearList.length - 1, curY - 1900));
            Qt.callLater(() => {
                yearListView.positionViewAtIndex(idx, ListView.Center);
            });
        }
    }

    IpcHandler {
        target: "calendar"
        function toggle(): void {
            if (root.panelOpen) root.hideCalendar();
            else root.openCalendar("planner");
        }
        function open(): void {
            root.openCalendar("planner");
        }
        function close(): void {
            root.hideCalendar();
        }
        function openTab(tabName: string): void {
            root.openCalendar(tabName || "planner");
        }
        function isOpen(): bool {
            return root.panelOpen;
        }
    }

    property var cmdQueue: []
    function runCmd(cmdArgs) {
        if (!cmdArgs || cmdArgs.length === 0) return;
        if (actionProc.running) {
            cmdQueue = cmdQueue.concat([cmdArgs]);
            return;
        }
        busy = true;
        actionProc.command = cmdArgs;
        actionProc.running = true;
    }

    function runCal(args) {
        runCmd(["bash", calScript].concat(args));
    }

    function runProd(args) {
        runCmd(["bash", prodScript].concat(args));
    }

    function submitNewEvent() {
        const txt = String(eventInput.text || "").trim();
        if (!txt) return;
        eventInput.text = "";
        runCal(["--add-event", txt]);
    }

    function submitNewIcs() {
        const txt = String(icsInput.text || "").trim();
        if (!txt) return;
        icsInput.text = "";
        runCal(["--save-ics", txt]);
    }

    function submitNewTask() {
        const txt = String(taskInput.text || "").trim();
        if (!txt) return;
        taskInput.text = "";
        runProd(["--task-add", txt]);
    }

    function prependTimePrefix(prefix) {
        let cur = String(eventInput.text || "").trim();
        cur = cur.replace(/^\d{1,2}:\d{2}\s*/, "");
        eventInput.text = prefix ? (prefix + (cur ? " " + cur : " ")) : cur;
    }

    function prependTaskTag(tag) {
        let cur = String(taskInput.text || "").trim();
        cur = cur.replace(/^@(?:today|tomorrow|\d{4}-\d{2}-\d{2})(?:\s+\d{1,2}:\d{2})?\s*/i, "");
        taskInput.text = tag + (cur ? " " + cur : " ");
    }

    function hasCountry(code) {
        const list = Array.isArray(cal.holiday_countries) ? cal.holiday_countries : [];
        return list.indexOf(code) !== -1;
    }

    function kindColor(kind) {
        if (kind === "holiday") return DS.Tokens.accentAlt;
        if (kind === "ics" || kind === "khal" || kind === "gcalcli") return DS.Tokens.accentBright;
        if (kind === "task") return DS.Tokens.green;
        return DS.Tokens.accent;
    }

    function kindLabel(kind, fallbackTime) {
        if (kind === "holiday") return "HOLIDAY";
        if (kind === "task") return "TASK";
        return String(fallbackTime || "EVENT").toUpperCase();
    }

    FileView {
        id: ctlView
        path: root.ctlFile
        blockLoading: true
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.readCtl()
    }

    FileView {
        id: calStateView
        path: root.calStateFile
        blockLoading: true
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.readCalState()
    }

    Process {
        id: actionProc
        onExited: {
            root.busy = false;
            calStateView.reload();
            if (root.cmdQueue.length > 0) {
                const nextCmd = root.cmdQueue[0];
                root.cmdQueue = root.cmdQueue.slice(1);
                root.runCmd(nextCmd);
            }
        }
    }

    Component.onCompleted: {
        readCalState();
        readCtl();
        if (!cal.weeks || cal.weeks.length === 0) {
            runCal(["--refresh-local"]);
        }
    }

    PanelWindow {
        id: win
        visible: root.panelOpen
        anchors {
            top: root.barPos !== "bottom"
            bottom: root.barPos === "bottom"
        }
        margins {
            top: root.barPos !== "bottom" ? 42 : 0
            bottom: root.barPos === "bottom" ? 42 : 0
        }
        implicitWidth: 728
        implicitHeight: Math.min(640, Math.max(502, mainCol.implicitHeight + 28))
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "quickshell-control-center"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
        color: "transparent"

        FocusScope {
            id: keyScope
            anchors.fill: parent
            focus: root.panelOpen
            Keys.onEscapePressed: {
                if (root.monthMenuOpen || root.yearMenuOpen) {
                    root.monthMenuOpen = false;
                    root.yearMenuOpen = false;
                } else {
                    root.hideCalendar();
                }
            }

            MW.MWSurface {
                id: panelSurface
                anchors.fill: parent
                open: root.panelOpen
                cornerRadius: DS.Tokens.radiusPanel

                ColumnLayout {
                    id: mainCol
                    anchors.fill: parent
                    anchors.margins: 14
                    spacing: 12

                    // 1. Top Header Bar
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        // Calendar Emblem + Month Title
                        Rectangle {
                            width: 34
                            height: 34
                            radius: DS.Tokens.radiusSub
                            color: DS.Tokens.accentSoft
                            border.width: 1
                            border.color: DS.Tokens.borderActive
                            Layout.alignment: Qt.AlignVCenter

                            Text {
                                anchors.centerIn: parent
                                text: "󰃭"
                                font.family: DS.Tokens.fontMono
                                font.pixelSize: 16
                                color: DS.Tokens.accent
                            }
                        }

                        ColumnLayout {
                            spacing: 1
                            Layout.alignment: Qt.AlignVCenter
                            Text {
                                text: String(root.cal.title || "Calendar")
                                font.family: DS.Tokens.fontSans
                                font.pixelSize: DS.Tokens.typeLg
                                font.weight: Font.Bold
                                color: DS.Tokens.textPrimary
                            }
                            Text {
                                text: {
                                    const st = root.cal.stats || {};
                                    return (root.cal.selected_label || "Planner") + " · " + (st.open_tasks || 0) + " open tasks";
                                }
                                font.family: DS.Tokens.fontSans
                                font.pixelSize: DS.Tokens.typeXs
                                color: DS.Tokens.textMuted
                            }
                        }

                        Item { Layout.fillWidth: true }

                        MW.MWSegmentedControl {
                            Layout.alignment: Qt.AlignVCenter
                            currentId: root.activeTab
                            items: [
                                { id: "planner", label: "Planner", icon: "󰃰" },
                                { id: "sync", label: "Feeds", icon: "󰑐" },
                                { id: "tasks", label: "Tasks (" + root.pendingTasks.length + ")", icon: "󰄲" }
                            ]
                            onSelected: id => root.activeTab = id
                        }

                        MW.MWButton {
                            Layout.alignment: Qt.AlignVCenter
                            text: "Today"
                            iconGlyph: "󰃯"
                            selected: !root.viewingToday
                            heightPx: 30
                            horizontalPad: 9
                            onClicked: {
                                root.monthMenuOpen = false;
                                root.yearMenuOpen = false;
                                root.runCal(["--today"]);
                            }
                        }

                        MW.MWButton {
                            Layout.alignment: Qt.AlignVCenter
                            iconGlyph: root.busy ? "󰦖" : "󰑐"
                            heightPx: 30
                            horizontalPad: 8
                            disabled: root.busy
                            onClicked: root.runCal(["--sync"])
                        }

                        MW.MWButton {
                            Layout.alignment: Qt.AlignVCenter
                            iconGlyph: "󰖟"
                            heightPx: 30
                            horizontalPad: 8
                            onClicked: {
                                root.hideCalendar();
                                root.runCal(["--open"]);
                            }
                        }

                        MW.MWButton {
                            Layout.alignment: Qt.AlignVCenter
                            iconGlyph: "󰅖"
                            variant: "ghost"
                            heightPx: 30
                            horizontalPad: 8
                            onClicked: root.hideCalendar()
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        height: 1
                        color: DS.Tokens.borderHairline
                    }

                    // 2. Two-Pane Workspace (Left Month Matrix + Right Contextual Inspector)
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        spacing: 12

                        // LEFT PANE: Always-Visible Month Matrix + Telemetry Strip
                        MW.MWCard {
                            Layout.preferredWidth: 304
                            Layout.fillHeight: true
                            Layout.minimumHeight: leftCol.implicitHeight + 20
                            level: 0

                            ColumnLayout {
                                id: leftCol
                                anchors.fill: parent
                                anchors.margins: 10
                                spacing: 8
                                readonly property int cellW: Math.max(32, Math.floor((width - 24) / 7))

                                // Month & Year Stepper + Dropdowns
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 5

                                    MW.MWButton {
                                        iconGlyph: "󰅁"
                                        heightPx: 28
                                        horizontalPad: 7
                                        onClicked: {
                                            root.monthMenuOpen = false;
                                            root.yearMenuOpen = false;
                                            root.runCal(["--prev"]);
                                        }
                                    }

                                    // Month Dropdown Trigger
                                    Rectangle {
                                        Layout.fillWidth: true
                                        implicitHeight: 28
                                        radius: DS.Tokens.radiusControl
                                        color: root.monthMenuOpen ? DS.Tokens.accentSoft : (monthBtnMa.containsMouse ? DS.Tokens.bgHover : DS.Tokens.bgControl)
                                        border.width: 1
                                        border.color: root.monthMenuOpen ? DS.Tokens.accent : DS.Tokens.borderHairline

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 9
                                            anchors.rightMargin: 7
                                            spacing: 4
                                            Text {
                                                Layout.fillWidth: true
                                                text: String(root.cal.month_name || "December")
                                                font.family: DS.Tokens.fontSans
                                                font.pixelSize: DS.Tokens.typeXs
                                                font.weight: Font.Bold
                                                color: root.monthMenuOpen ? DS.Tokens.accent : DS.Tokens.textPrimary
                                                elide: Text.ElideRight
                                            }
                                            Text {
                                                text: root.monthMenuOpen ? "󰅃" : "󰅀"
                                                font.family: DS.Tokens.fontMono
                                                font.pixelSize: 11
                                                color: root.monthMenuOpen ? DS.Tokens.accent : DS.Tokens.textMuted
                                            }
                                        }

                                        MouseArea {
                                            id: monthBtnMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                root.yearMenuOpen = false;
                                                root.monthMenuOpen = !root.monthMenuOpen;
                                            }
                                        }
                                    }

                                    // Year Dropdown Trigger
                                    Rectangle {
                                        implicitWidth: 74
                                        implicitHeight: 28
                                        radius: DS.Tokens.radiusControl
                                        color: root.yearMenuOpen ? DS.Tokens.accentSoft : (yearBtnMa.containsMouse ? DS.Tokens.bgHover : DS.Tokens.bgControl)
                                        border.width: 1
                                        border.color: root.yearMenuOpen ? DS.Tokens.accent : DS.Tokens.borderHairline

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 8
                                            anchors.rightMargin: 6
                                            spacing: 3
                                            Text {
                                                Layout.fillWidth: true
                                                text: String(root.cal.year || 2026)
                                                font.family: DS.Tokens.fontMono
                                                font.pixelSize: DS.Tokens.typeXs
                                                font.weight: Font.Bold
                                                color: root.yearMenuOpen ? DS.Tokens.accent : DS.Tokens.textPrimary
                                            }
                                            Text {
                                                text: root.yearMenuOpen ? "󰅃" : "󰅀"
                                                font.family: DS.Tokens.fontMono
                                                font.pixelSize: 11
                                                color: root.yearMenuOpen ? DS.Tokens.accent : DS.Tokens.textMuted
                                            }
                                        }

                                        MouseArea {
                                            id: yearBtnMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.openYearMenu()
                                        }
                                    }

                                    MW.MWButton {
                                        iconGlyph: "󰅂"
                                        heightPx: 28
                                        horizontalPad: 7
                                        onClicked: {
                                            root.monthMenuOpen = false;
                                            root.yearMenuOpen = false;
                                            root.runCal(["--next"]);
                                        }
                                    }
                                }

                                // Weekday Strip
                                Row {
                                    Layout.fillWidth: true
                                    spacing: 4

                                    Repeater {
                                        model: ["SUN", "MON", "TUE", "WED", "THU", "FRI", "SAT"]
                                        delegate: Item {
                                            required property string modelData
                                            required property int index
                                            width: leftCol.cellW
                                            height: 18
                                            Text {
                                                anchors.centerIn: parent
                                                text: modelData
                                                font.family: DS.Tokens.fontMono
                                                font.pixelSize: 10
                                                font.weight: Font.Bold
                                                font.letterSpacing: 0.5
                                                color: (index === 0 || index === 6) ? DS.Tokens.accentAlt : DS.Tokens.textMuted
                                            }
                                        }
                                    }
                                }

                                // 6x7 Interactive Day Matrix
                                Grid {
                                    Layout.fillWidth: true
                                    columns: 7
                                    columnSpacing: 4
                                    rowSpacing: 4

                                    Repeater {
                                        model: root.flatDays
                                        delegate: Rectangle {
                                            id: dayCell
                                            required property var modelData
                                            readonly property bool inMonth: !!modelData.in_month
                                            readonly property bool isToday: !!modelData.is_today
                                            readonly property bool isSelected: !!modelData.is_selected
                                            readonly property bool hasHoliday: !!modelData.is_holiday
                                            readonly property bool hasEvent: !!modelData.has_event && ((Number(modelData.event_count || 0) > 0) || !hasHoliday)
                                            readonly property bool hasTask: !!modelData.has_task

                                            width: leftCol.cellW
                                            height: 38
                                            radius: DS.Tokens.radiusControl + 2
                                            opacity: inMonth ? 1.0 : 0.34

                                            color: {
                                                if (isToday && isSelected) return DS.Tokens.accent;
                                                if (isSelected) return DS.Tokens.accentSoft;
                                                if (cellMa.containsMouse) return DS.Tokens.bgHover;
                                                if (isToday) return DS.Tokens.bgElevated;
                                                return DS.Tokens.bgSurface;
                                            }
                                            border.width: 1
                                            border.color: {
                                                if (isToday || isSelected) return DS.Tokens.accent;
                                                if (cellMa.containsMouse) return DS.Tokens.borderActive;
                                                return DS.Tokens.borderHairline;
                                            }

                                            Behavior on color { ColorAnimation { duration: DS.Motion.fast } }
                                            Behavior on border.color { ColorAnimation { duration: DS.Motion.fast } }

                                            // Tiny top-right dot when Today is not active selection
                                            Rectangle {
                                                visible: dayCell.isToday && !dayCell.isSelected
                                                anchors.top: parent.top
                                                anchors.right: parent.right
                                                anchors.topMargin: 4
                                                anchors.rightMargin: 4
                                                width: 4
                                                height: 4
                                                radius: 2
                                                color: DS.Tokens.accent
                                            }

                                            ColumnLayout {
                                                anchors.centerIn: parent
                                                spacing: 3

                                                Text {
                                                    Layout.alignment: Qt.AlignHCenter
                                                    text: String(dayCell.modelData.day || "")
                                                    font.family: DS.Tokens.fontSans
                                                    font.pixelSize: 13
                                                    font.weight: (dayCell.isToday || dayCell.isSelected) ? Font.Bold : Font.Medium
                                                    color: (dayCell.isToday && dayCell.isSelected) ? DS.Tokens.onAccent : (dayCell.isToday ? DS.Tokens.accent : DS.Tokens.textPrimary)
                                                }

                                                Item {
                                                    Layout.alignment: Qt.AlignHCenter
                                                    implicitWidth: dotsRow.implicitWidth
                                                    implicitHeight: 4

                                                    Row {
                                                        id: dotsRow
                                                        anchors.centerIn: parent
                                                        spacing: 3
                                                        Rectangle {
                                                            visible: dayCell.hasEvent || dayCell.hasTask
                                                            width: 10
                                                            height: 3
                                                            radius: 1.5
                                                            color: (dayCell.isToday && dayCell.isSelected) ? DS.Tokens.onAccent : (dayCell.hasTask ? DS.Tokens.green : DS.Tokens.accent)
                                                        }
                                                        Rectangle {
                                                            visible: dayCell.hasHoliday
                                                            width: 4
                                                            height: 4
                                                            radius: 2
                                                            color: (dayCell.isToday && dayCell.isSelected) ? DS.Tokens.onAccent : DS.Tokens.accentAlt
                                                        }
                                                    }
                                                }
                                            }

                                            MouseArea {
                                                id: cellMa
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: root.runCal(["--select-day", String(dayCell.modelData.date || "")])
                                            }
                                        }
                                    }
                                }

                                Item { Layout.fillHeight: true }

                                // Legend + Monthly Telemetry Footer
                                Rectangle {
                                    Layout.fillWidth: true
                                    implicitHeight: 46
                                    radius: DS.Tokens.radiusSub
                                    color: DS.Tokens.bgElevated
                                    border.width: 1
                                    border.color: DS.Tokens.borderHairline

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 10
                                        anchors.rightMargin: 10
                                        spacing: 8

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 1
                                            Row {
                                                spacing: 4
                                                Rectangle { width: 8; height: 3; radius: 1.5; color: DS.Tokens.accent; anchors.verticalCenter: parent.verticalCenter }
                                                Text {
                                                    text: "EVENTS"
                                                    font.family: DS.Tokens.fontMono
                                                    font.pixelSize: 9
                                                    font.weight: Font.Bold
                                                    color: DS.Tokens.textMuted
                                                }
                                            }
                                            Text {
                                                text: String((root.cal.stats && root.cal.stats.month_events) || 0)
                                                font.family: DS.Tokens.fontMono
                                                font.pixelSize: 13
                                                font.weight: Font.Bold
                                                color: DS.Tokens.textPrimary
                                            }
                                        }

                                        Rectangle { width: 1; height: 24; color: DS.Tokens.borderHairline }

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 1
                                            Row {
                                                spacing: 4
                                                Rectangle { width: 5; height: 5; radius: 2.5; color: DS.Tokens.accentAlt; anchors.verticalCenter: parent.verticalCenter }
                                                Text {
                                                    text: "HOLIDAYS"
                                                    font.family: DS.Tokens.fontMono
                                                    font.pixelSize: 9
                                                    font.weight: Font.Bold
                                                    color: DS.Tokens.textMuted
                                                }
                                            }
                                            Text {
                                                text: String((root.cal.stats && root.cal.stats.month_holidays) || 0)
                                                font.family: DS.Tokens.fontMono
                                                font.pixelSize: 13
                                                font.weight: Font.Bold
                                                color: DS.Tokens.accentAlt
                                            }
                                        }

                                        Rectangle { width: 1; height: 24; color: DS.Tokens.borderHairline }

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 1
                                            Row {
                                                spacing: 4
                                                Rectangle { width: 8; height: 3; radius: 1.5; color: DS.Tokens.green; anchors.verticalCenter: parent.verticalCenter }
                                                Text {
                                                    text: "OPEN"
                                                    font.family: DS.Tokens.fontMono
                                                    font.pixelSize: 9
                                                    font.weight: Font.Bold
                                                    color: DS.Tokens.textMuted
                                                }
                                            }
                                            Text {
                                                text: String((root.cal.stats && root.cal.stats.open_tasks) || 0)
                                                font.family: DS.Tokens.fontMono
                                                font.pixelSize: 13
                                                font.weight: Font.Bold
                                                color: DS.Tokens.green
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // RIGHT PANE: Contextual Inspector
                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            spacing: 10

                            // Next Meeting Spotlight Banner
                            MW.MWCard {
                                visible: String(root.cal.next_label || "") !== ""
                                Layout.fillWidth: true
                                implicitHeight: 38
                                selected: true
                                accentStripe: true

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 8
                                    spacing: 8

                                    Text {
                                        text: "󰥔"
                                        font.family: DS.Tokens.fontMono
                                        font.pixelSize: 14
                                        color: DS.Tokens.accent
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        text: String(root.cal.next_label || "")
                                        font.family: DS.Tokens.fontSans
                                        font.pixelSize: DS.Tokens.typeXs
                                        font.weight: Font.DemiBold
                                        color: DS.Tokens.textPrimary
                                        elide: Text.ElideRight
                                    }
                                    MW.MWButton {
                                        visible: String(root.cal.next_url || "") !== ""
                                        text: "Join"
                                        iconGlyph: "󰍫"
                                        variant: "primary"
                                        heightPx: 24
                                        horizontalPad: 8
                                        onClicked: root.runCal(["--open-url", String(root.cal.next_url || "")])
                                    }
                                }
                            }

                            // TAB 1: PLANNER (Selected Date + Quick Composer + 7-Day Agenda)
                            ColumnLayout {
                                visible: root.activeTab === "planner"
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                spacing: 8

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8
                                    Text {
                                        Layout.fillWidth: true
                                        text: String(root.cal.selected_label || "Selected Day")
                                        font.family: DS.Tokens.fontSans
                                        font.pixelSize: DS.Tokens.typeMd
                                        font.weight: Font.Bold
                                        color: DS.Tokens.textPrimary
                                        elide: Text.ElideRight
                                    }
                                    MW.MWBadge {
                                        readonly property int cnt: Array.isArray(root.cal.day_items) ? root.cal.day_items.length : 0
                                        text: cnt === 0 ? "CLEAR" : (cnt + (cnt === 1 ? " ITEM" : " ITEMS"))
                                        tone: cnt > 0 ? "accent" : "neutral"
                                        monospace: true
                                    }
                                }

                                // Quick Event Composer + Preset Time Chips
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 6

                                    MW.MWTextField {
                                        id: eventInput
                                        Layout.fillWidth: true
                                        leadingIcon: "󰃰"
                                        placeholder: "14:30 Standup, Dentist, Reminder..."
                                        onAccepted: root.submitNewEvent()
                                    }
                                    MW.MWButton {
                                        iconGlyph: "󰐕"
                                        text: "Add"
                                        variant: "primary"
                                        heightPx: 34
                                        horizontalPad: 10
                                        onClicked: root.submitNewEvent()
                                    }
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 5
                                    Text {
                                        text: "QUICK TIME"
                                        font.family: DS.Tokens.fontMono
                                        font.pixelSize: 9
                                        font.weight: Font.Bold
                                        color: DS.Tokens.textMuted
                                    }
                                    Repeater {
                                        model: ["09:00", "14:00", "18:00"]
                                        delegate: MW.MWButton {
                                            required property string modelData
                                            text: modelData
                                            heightPx: 22
                                            horizontalPad: 7
                                            onClicked: root.prependTimePrefix(modelData)
                                        }
                                    }
                                    MW.MWButton {
                                        text: "All day"
                                        heightPx: 22
                                        horizontalPad: 7
                                        onClicked: root.prependTimePrefix("")
                                    }
                                    Item { Layout.fillWidth: true }
                                }

                                // Day Items List (auto-fits when short, scrolls cleanly when packed)
                                Flickable {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: Math.min(180, Math.max(54, dayCol.implicitHeight))
                                    contentHeight: dayCol.implicitHeight
                                    clip: true
                                    boundsBehavior: Flickable.StopAtBounds

                                    ColumnLayout {
                                        id: dayCol
                                        width: parent.width
                                        spacing: 6

                                        MW.MWCard {
                                            visible: !Array.isArray(root.cal.day_items) || root.cal.day_items.length === 0
                                            Layout.fillWidth: true
                                            level: 0
                                            implicitHeight: 54
                                            Row {
                                                anchors.centerIn: parent
                                                spacing: 8
                                                Text {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: "󰃯"
                                                    font.family: DS.Tokens.fontMono
                                                    font.pixelSize: 15
                                                    color: DS.Tokens.textMuted
                                                }
                                                Text {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: "Clear schedule on this date — add an event above"
                                                    font.family: DS.Tokens.fontSans
                                                    font.pixelSize: DS.Tokens.typeXs
                                                    color: DS.Tokens.textMuted
                                                }
                                            }
                                        }

                                        Repeater {
                                            model: Array.isArray(root.cal.day_items) ? root.cal.day_items : []
                                            delegate: MW.MWCard {
                                                id: itemCard
                                                required property var modelData
                                                readonly property string kind: String(modelData.kind || "local")
                                                Layout.fillWidth: true
                                                implicitHeight: Math.max(42, itemRow.implicitHeight + 12)

                                                // Kind indicator stripe on left
                                                Rectangle {
                                                    anchors.left: parent.left
                                                    anchors.top: parent.top
                                                    anchors.bottom: parent.bottom
                                                    anchors.topMargin: 6
                                                    anchors.bottomMargin: 6
                                                    width: 3
                                                    radius: 1.5
                                                    color: root.kindColor(itemCard.kind)
                                                }

                                                RowLayout {
                                                    id: itemRow
                                                    anchors.fill: parent
                                                    anchors.leftMargin: 12
                                                    anchors.rightMargin: 8
                                                    anchors.topMargin: 6
                                                    anchors.bottomMargin: 6
                                                    spacing: 8

                                                    ColumnLayout {
                                                        Layout.fillWidth: true
                                                        spacing: 2

                                                        RowLayout {
                                                            Layout.fillWidth: true
                                                            spacing: 6
                                                            Text {
                                                                text: root.kindLabel(itemCard.kind, itemCard.modelData.time_str)
                                                                font.family: DS.Tokens.fontMono
                                                                font.pixelSize: 10
                                                                font.weight: Font.Bold
                                                                color: root.kindColor(itemCard.kind)
                                                            }
                                                            Text {
                                                                visible: String(itemCard.modelData.loc || "") !== ""
                                                                text: "· " + String(itemCard.modelData.loc || "")
                                                                font.family: DS.Tokens.fontSans
                                                                font.pixelSize: 10
                                                                color: DS.Tokens.textMuted
                                                                elide: Text.ElideRight
                                                                Layout.fillWidth: true
                                                            }
                                                        }

                                                        Text {
                                                            Layout.fillWidth: true
                                                            text: String(itemCard.modelData.title || "")
                                                            font.family: DS.Tokens.fontSans
                                                            font.pixelSize: DS.Tokens.typeSm
                                                            font.weight: Font.Medium
                                                            color: DS.Tokens.textPrimary
                                                            wrapMode: Text.Wrap
                                                        }
                                                    }

                                                    MW.MWButton {
                                                        visible: String(itemCard.modelData.url || "") !== ""
                                                        text: "Join"
                                                        variant: "primary"
                                                        heightPx: 24
                                                        horizontalPad: 8
                                                        onClicked: root.runCal(["--open-url", String(itemCard.modelData.url || "")])
                                                    }

                                                    MW.MWButton {
                                                        visible: itemCard.kind === "task"
                                                        iconGlyph: "󰄲"
                                                        heightPx: 24
                                                        horizontalPad: 6
                                                        onClicked: root.runProd(["--task-toggle", String(itemCard.modelData.id || "")])
                                                    }

                                                    MW.MWButton {
                                                        visible: itemCard.kind === "local"
                                                        iconGlyph: "󰆴"
                                                        variant: "danger"
                                                        heightPx: 24
                                                        horizontalPad: 6
                                                        onClicked: root.runCal(["--delete-event", String(itemCard.modelData.id || "")])
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }

                                // 7-Day Agenda Preview Strip
                                MW.MWSectionHeader {
                                    title: "Next 7 Days"
                                    subtitle: (Array.isArray(root.cal.agenda) ? root.cal.agenda.length : 0) + " upcoming"
                                }

                                Flickable {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    Layout.minimumHeight: 88
                                    contentHeight: agCol.implicitHeight
                                    clip: true
                                    boundsBehavior: Flickable.StopAtBounds

                                    ColumnLayout {
                                        id: agCol
                                        width: parent.width
                                        spacing: 4

                                        Text {
                                            visible: !Array.isArray(root.cal.agenda) || root.cal.agenda.length === 0
                                            text: "No upcoming events in the next 7 days."
                                            font.family: DS.Tokens.fontSans
                                            font.pixelSize: DS.Tokens.typeXs
                                            color: DS.Tokens.textMuted
                                        }

                                        Repeater {
                                            model: Array.isArray(root.cal.agenda) ? root.cal.agenda : []
                                            delegate: Rectangle {
                                                id: agRow
                                                required property var modelData
                                                readonly property string agKind: String(modelData.kind || "local")
                                                Layout.fillWidth: true
                                                implicitHeight: 30
                                                radius: DS.Tokens.radiusControl
                                                color: agMa.containsMouse ? DS.Tokens.bgHover : DS.Tokens.bgSunken
                                                border.width: 1
                                                border.color: agMa.containsMouse ? DS.Tokens.borderActive : DS.Tokens.borderHairline

                                                RowLayout {
                                                    anchors.fill: parent
                                                    anchors.leftMargin: 8
                                                    anchors.rightMargin: 8
                                                    spacing: 8

                                                    Rectangle {
                                                        width: 6
                                                        height: 6
                                                        radius: 3
                                                        color: root.kindColor(agRow.agKind)
                                                    }
                                                    Text {
                                                        text: String(agRow.modelData.when || agRow.modelData.date || "")
                                                        font.family: DS.Tokens.fontMono
                                                        font.pixelSize: 10
                                                        color: DS.Tokens.textSecondary
                                                    }
                                                    Text {
                                                        Layout.fillWidth: true
                                                        text: String(agRow.modelData.title || "")
                                                        font.family: DS.Tokens.fontSans
                                                        font.pixelSize: DS.Tokens.typeXs
                                                        font.weight: Font.Medium
                                                        color: DS.Tokens.textPrimary
                                                        elide: Text.ElideRight
                                                    }
                                                }

                                                MouseArea {
                                                    id: agMa
                                                    anchors.fill: parent
                                                    hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: {
                                                        if (agRow.modelData.date) {
                                                            root.runCal(["--select-day", String(agRow.modelData.date)]);
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            // TAB 2: FEEDS & HOLIDAYS
                            ColumnLayout {
                                visible: root.activeTab === "sync"
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                spacing: 10

                                MW.MWCard {
                                    Layout.fillWidth: true
                                    implicitHeight: 42
                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 10
                                        anchors.rightMargin: 8
                                        spacing: 8
                                        Rectangle {
                                            width: 8
                                            height: 8
                                            radius: 4
                                            color: root.busy ? DS.Tokens.warning : DS.Tokens.green
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            text: String(root.cal.sync_status || "Ready")
                                            font.family: DS.Tokens.fontSans
                                            font.pixelSize: DS.Tokens.typeXs
                                            color: DS.Tokens.textPrimary
                                            elide: Text.ElideRight
                                        }
                                        MW.MWButton {
                                            text: root.busy ? "Syncing..." : "Sync Now"
                                            iconGlyph: "󰑐"
                                            variant: "primary"
                                            heightPx: 26
                                            disabled: root.busy
                                            onClicked: root.runCal(["--sync"])
                                        }
                                    }
                                }

                                MW.MWSectionHeader { title: "Public & Regional Holidays" }

                                Flow {
                                    Layout.fillWidth: true
                                    spacing: 6

                                    Repeater {
                                        model: root.presetCountries
                                        delegate: MW.MWButton {
                                            required property var modelData
                                            readonly property bool on: root.hasCountry(modelData.code)
                                            text: modelData.label
                                            iconGlyph: on ? "󰄬" : ""
                                            selected: on
                                            heightPx: 28
                                            horizontalPad: 10
                                            onClicked: root.runCal(["--toggle-country", modelData.code])
                                        }
                                    }

                                    MW.MWButton {
                                        text: "Telugu Festivals"
                                        iconGlyph: !!root.cal.holidays_telugu ? "󰄬" : "󰖩"
                                        selected: !!root.cal.holidays_telugu
                                        heightPx: 28
                                        horizontalPad: 10
                                        onClicked: root.runCal(["--toggle-telugu"])
                                    }

                                    Repeater {
                                        model: Array.isArray(root.cal.extra_countries) ? root.cal.extra_countries : []
                                        delegate: MW.MWButton {
                                            required property string modelData
                                            text: modelData + " ×"
                                            selected: true
                                            heightPx: 28
                                            horizontalPad: 10
                                            onClicked: root.runCal(["--toggle-country", modelData])
                                        }
                                    }
                                }

                                MW.MWSectionHeader {
                                    title: "External .ics & Custom Country"
                                    subtitle: (Array.isArray(root.cal.sources) ? root.cal.sources.length : 0) + " feeds"
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 6

                                    MW.MWTextField {
                                        id: icsInput
                                        Layout.fillWidth: true
                                        leadingIcon: "󰌷"
                                        placeholder: "Paste https://.../basic.ics or 2-letter ISO (e.g. AE)"
                                        onAccepted: root.submitNewIcs()
                                    }
                                    MW.MWButton {
                                        text: "Save"
                                        variant: "primary"
                                        heightPx: 34
                                        horizontalPad: 12
                                        onClicked: root.submitNewIcs()
                                    }
                                }

                                Flickable {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    contentHeight: srcCol.implicitHeight
                                    clip: true
                                    boundsBehavior: Flickable.StopAtBounds

                                    ColumnLayout {
                                        id: srcCol
                                        width: parent.width
                                        spacing: 6

                                        Text {
                                            visible: !Array.isArray(root.cal.sources) || root.cal.sources.length === 0
                                            text: "No external .ics calendars connected. Add a Google Calendar secret iCal link or webcal:// URL above."
                                            font.family: DS.Tokens.fontSans
                                            font.pixelSize: DS.Tokens.typeXs
                                            color: DS.Tokens.textMuted
                                            wrapMode: Text.Wrap
                                            Layout.fillWidth: true
                                        }

                                        Repeater {
                                            model: Array.isArray(root.cal.sources) ? root.cal.sources : []
                                            delegate: MW.MWCard {
                                                id: srcCard
                                                required property var modelData
                                                Layout.fillWidth: true
                                                implicitHeight: 42
                                                RowLayout {
                                                    anchors.fill: parent
                                                    anchors.leftMargin: 10
                                                    anchors.rightMargin: 8
                                                    spacing: 8
                                                    Text {
                                                        text: "󰃭"
                                                        font.family: DS.Tokens.fontMono
                                                        font.pixelSize: 14
                                                        color: DS.Tokens.accent
                                                    }
                                                    ColumnLayout {
                                                        Layout.fillWidth: true
                                                        spacing: 0
                                                        Text {
                                                            Layout.fillWidth: true
                                                            text: String(srcCard.modelData.label || "Calendar")
                                                            font.family: DS.Tokens.fontSans
                                                            font.pixelSize: DS.Tokens.typeSm
                                                            font.weight: Font.Medium
                                                            color: DS.Tokens.textPrimary
                                                            elide: Text.ElideRight
                                                        }
                                                        Text {
                                                            Layout.fillWidth: true
                                                            text: String(srcCard.modelData.url || "")
                                                            font.family: DS.Tokens.fontMono
                                                            font.pixelSize: 10
                                                            color: DS.Tokens.textMuted
                                                            elide: Text.ElideMiddle
                                                        }
                                                    }
                                                    MW.MWButton {
                                                        iconGlyph: "󰆴"
                                                        variant: "danger"
                                                        heightPx: 26
                                                        horizontalPad: 8
                                                        onClicked: root.runCal(["--remove-ics", String(srcCard.modelData.url || "")])
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            // TAB 3: TASKS (Unified with Launcher & Productivity Tasks)
                            ColumnLayout {
                                visible: root.activeTab === "tasks"
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                spacing: 8

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 6

                                    MW.MWTextField {
                                        id: taskInput
                                        Layout.fillWidth: true
                                        leadingIcon: "󰄲"
                                        placeholder: "Add task (optional @today 15:00)"
                                        onAccepted: root.submitNewTask()
                                    }
                                    MW.MWButton {
                                        iconGlyph: "󰐕"
                                        text: "Add"
                                        variant: "primary"
                                        heightPx: 34
                                        horizontalPad: 10
                                        onClicked: root.submitNewTask()
                                    }
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 5
                                    Text {
                                        text: "SCHEDULE"
                                        font.family: DS.Tokens.fontMono
                                        font.pixelSize: 9
                                        font.weight: Font.Bold
                                        color: DS.Tokens.textMuted
                                    }
                                    MW.MWButton {
                                        text: "@today"
                                        heightPx: 22
                                        horizontalPad: 7
                                        onClicked: root.prependTaskTag("@today")
                                    }
                                    MW.MWButton {
                                        text: "@tomorrow"
                                        heightPx: 22
                                        horizontalPad: 7
                                        onClicked: root.prependTaskTag("@tomorrow")
                                    }
                                    MW.MWButton {
                                        visible: String(root.cal.selected_date || "") !== ""
                                        text: "@" + String(root.cal.selected_date || "").slice(5)
                                        heightPx: 22
                                        horizontalPad: 7
                                        onClicked: root.prependTaskTag("@" + String(root.cal.selected_date || ""))
                                    }
                                    Item { Layout.fillWidth: true }
                                }

                                Flickable {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    contentHeight: tasksCol.implicitHeight
                                    clip: true
                                    boundsBehavior: Flickable.StopAtBounds

                                    ColumnLayout {
                                        id: tasksCol
                                        width: parent.width
                                        spacing: 6

                                        MW.MWCard {
                                            visible: root.pendingTasks.length === 0 && root.completedTasks.length === 0
                                            Layout.fillWidth: true
                                            level: 0
                                            implicitHeight: 60
                                            Text {
                                                anchors.centerIn: parent
                                                text: "No tasks yet. Type a task above or click + in Launcher Tasks."
                                                font.family: DS.Tokens.fontSans
                                                font.pixelSize: DS.Tokens.typeXs
                                                color: DS.Tokens.textMuted
                                            }
                                        }

                                        Repeater {
                                            model: root.pendingTasks
                                            delegate: MW.MWCard {
                                                id: ptCard
                                                required property var modelData
                                                Layout.fillWidth: true
                                                implicitHeight: Math.max(38, ptRow.implicitHeight + 10)

                                                RowLayout {
                                                    id: ptRow
                                                    anchors.fill: parent
                                                    anchors.leftMargin: 10
                                                    anchors.rightMargin: 8
                                                    anchors.topMargin: 5
                                                    anchors.bottomMargin: 5
                                                    spacing: 8

                                                    // Circular Radio/Tick Check Button
                                                    Rectangle {
                                                        width: 18
                                                        height: 18
                                                        radius: 9
                                                        color: ptTickMa.containsMouse ? DS.Tokens.accentSoft : "transparent"
                                                        border.width: 1.5
                                                        border.color: ptTickMa.containsMouse ? DS.Tokens.accent : DS.Tokens.textMuted
                                                        Text {
                                                            visible: ptTickMa.containsMouse
                                                            anchors.centerIn: parent
                                                            text: "󰄬"
                                                            font.family: DS.Tokens.fontMono
                                                            font.pixelSize: 10
                                                            color: DS.Tokens.accent
                                                        }
                                                        MouseArea {
                                                            id: ptTickMa
                                                            anchors.fill: parent
                                                            hoverEnabled: true
                                                            cursorShape: Qt.PointingHandCursor
                                                            onClicked: root.runProd(["--task-toggle", String(ptCard.modelData.id || "")])
                                                        }
                                                    }

                                                    Text {
                                                        Layout.fillWidth: true
                                                        text: String(ptCard.modelData.text || "")
                                                        font.family: DS.Tokens.fontSans
                                                        font.pixelSize: DS.Tokens.typeSm
                                                        color: DS.Tokens.textPrimary
                                                        wrapMode: Text.Wrap
                                                    }

                                                    MW.MWButton {
                                                        visible: String(ptCard.modelData.badge || "") !== ""
                                                        text: String(ptCard.modelData.badge || "")
                                                        heightPx: 22
                                                        horizontalPad: 6
                                                        onClicked: {
                                                            if (ptCard.modelData.due_date) {
                                                                root.runCal(["--select-day", String(ptCard.modelData.due_date)]);
                                                            }
                                                        }
                                                    }

                                                    MW.MWButton {
                                                        iconGlyph: "󰆴"
                                                        variant: "danger"
                                                        heightPx: 24
                                                        horizontalPad: 6
                                                        onClicked: root.runProd(["--task-delete", String(ptCard.modelData.id || "")])
                                                    }
                                                }
                                            }
                                        }

                                        // COMPLETED SECTION WITH STRIKETHROUGH
                                        ColumnLayout {
                                            visible: root.completedTasks.length > 0
                                            Layout.fillWidth: true
                                            Layout.topMargin: 6
                                            spacing: 5

                                            RowLayout {
                                                Layout.fillWidth: true
                                                Text {
                                                    text: "COMPLETED (" + root.completedTasks.length + ")"
                                                    font.family: DS.Tokens.fontMono
                                                    font.pixelSize: 10
                                                    font.weight: Font.Bold
                                                    font.letterSpacing: 0.8
                                                    color: DS.Tokens.textMuted
                                                }
                                                Item { Layout.fillWidth: true }
                                                MW.MWButton {
                                                    text: "Clear Done"
                                                    iconGlyph: "󰃢"
                                                    heightPx: 22
                                                    horizontalPad: 8
                                                    onClicked: root.runProd(["--task-clear-done"])
                                                }
                                            }

                                            Repeater {
                                                model: root.completedTasks
                                                delegate: MW.MWCard {
                                                    id: dtCard
                                                    required property var modelData
                                                    level: 0
                                                    Layout.fillWidth: true
                                                    implicitHeight: Math.max(36, dtRow.implicitHeight + 8)
                                                    opacity: 0.72

                                                    RowLayout {
                                                        id: dtRow
                                                        anchors.fill: parent
                                                        anchors.leftMargin: 10
                                                        anchors.rightMargin: 8
                                                        anchors.topMargin: 4
                                                        anchors.bottomMargin: 4
                                                        spacing: 8

                                                        Rectangle {
                                                            width: 18
                                                            height: 18
                                                            radius: 9
                                                            color: DS.Tokens.green
                                                            Text {
                                                                anchors.centerIn: parent
                                                                text: "󰄬"
                                                                font.family: DS.Tokens.fontMono
                                                                font.pixelSize: 11
                                                                font.weight: Font.Bold
                                                                color: DS.Tokens.onAccent
                                                            }
                                                            MouseArea {
                                                                anchors.fill: parent
                                                                cursorShape: Qt.PointingHandCursor
                                                                onClicked: root.runProd(["--task-toggle", String(dtCard.modelData.id || "")])
                                                            }
                                                        }

                                                        Text {
                                                            Layout.fillWidth: true
                                                            text: String(dtCard.modelData.text || "")
                                                            font.family: DS.Tokens.fontSans
                                                            font.pixelSize: DS.Tokens.typeSm
                                                            font.strikeout: true
                                                            color: DS.Tokens.textMuted
                                                            wrapMode: Text.Wrap
                                                        }

                                                        MW.MWButton {
                                                            iconGlyph: "󰆴"
                                                            variant: "danger"
                                                            heightPx: 24
                                                            horizontalPad: 6
                                                            onClicked: root.runProd(["--task-delete", String(dtCard.modelData.id || "")])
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

                // Backdrop click catcher for open dropdowns
                MouseArea {
                    visible: root.monthMenuOpen || root.yearMenuOpen
                    anchors.fill: parent
                    z: 70
                    onClicked: {
                        root.monthMenuOpen = false;
                        root.yearMenuOpen = false;
                    }
                }

                // Month Selector Dropdown Popover
                Rectangle {
                    id: monthDropdown
                    visible: root.monthMenuOpen
                    z: 80
                    x: 24
                    y: 108
                    width: 284
                    height: monthDropCol.implicitHeight + 18
                    radius: DS.Tokens.radiusCard
                    color: DS.Tokens.bgElevated
                    border.width: 1
                    border.color: DS.Tokens.borderActive

                    MouseArea { anchors.fill: parent }

                    ColumnLayout {
                        id: monthDropCol
                        anchors.fill: parent
                        anchors.margins: 9
                        spacing: 8

                        RowLayout {
                            Layout.fillWidth: true
                            Text {
                                text: "SELECT MONTH"
                                font.family: DS.Tokens.fontMono
                                font.pixelSize: 10
                                font.weight: Font.Bold
                                font.letterSpacing: 0.7
                                color: DS.Tokens.accent
                            }
                            Item { Layout.fillWidth: true }
                            Text {
                                text: String(root.cal.year || 2026)
                                font.family: DS.Tokens.fontMono
                                font.pixelSize: 10
                                font.weight: Font.Bold
                                color: DS.Tokens.textMuted
                            }
                        }

                        Grid {
                            Layout.fillWidth: true
                            columns: 3
                            columnSpacing: 6
                            rowSpacing: 6

                            Repeater {
                                model: root.monthNames
                                delegate: Rectangle {
                                    required property string modelData
                                    required property int index
                                    readonly property bool isCur: (index + 1) === Number(root.cal.month || 1)
                                    width: Math.floor((monthDropCol.width - 12) / 3)
                                    height: 30
                                    radius: DS.Tokens.radiusControl
                                    color: isCur ? DS.Tokens.accent : (mItemMa.containsMouse ? DS.Tokens.bgHover : DS.Tokens.bgControl)
                                    border.width: 1
                                    border.color: isCur ? DS.Tokens.accent : (mItemMa.containsMouse ? DS.Tokens.borderActive : DS.Tokens.borderHairline)

                                    Text {
                                        anchors.centerIn: parent
                                        text: root.shortMonths[index]
                                        font.family: DS.Tokens.fontSans
                                        font.pixelSize: DS.Tokens.typeSm
                                        font.weight: isCur ? Font.Bold : Font.Medium
                                        color: isCur ? DS.Tokens.onAccent : DS.Tokens.textPrimary
                                    }

                                    MouseArea {
                                        id: mItemMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            root.monthMenuOpen = false;
                                            root.setYearMonth(root.cal.year || 2026, index + 1);
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // Year Selector Dropdown Popover (1900..2100 + Custom Year Input)
                Rectangle {
                    id: yearDropdown
                    visible: root.yearMenuOpen
                    z: 80
                    x: 138
                    y: 108
                    width: 170
                    height: 274
                    radius: DS.Tokens.radiusCard
                    color: DS.Tokens.bgElevated
                    border.width: 1
                    border.color: DS.Tokens.borderActive

                    MouseArea { anchors.fill: parent }

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 9
                        spacing: 7

                        RowLayout {
                            Layout.fillWidth: true
                            Text {
                                text: "SELECT YEAR"
                                font.family: DS.Tokens.fontMono
                                font.pixelSize: 10
                                font.weight: Font.Bold
                                font.letterSpacing: 0.7
                                color: DS.Tokens.accent
                            }
                            Item { Layout.fillWidth: true }
                            Text {
                                text: "1900–2100"
                                font.family: DS.Tokens.fontMono
                                font.pixelSize: 9
                                color: DS.Tokens.textMuted
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 4
                            MW.MWTextField {
                                id: customYearInput
                                Layout.fillWidth: true
                                implicitHeight: 28
                                showIcon: false
                                monospace: true
                                placeholder: "Jump year..."
                                onAccepted: value => {
                                    const yv = parseInt(String(value || "").trim(), 10);
                                    if (!isNaN(yv) && yv >= 1 && yv <= 9999) {
                                        customYearInput.text = "";
                                        root.yearMenuOpen = false;
                                        root.setYearMonth(yv, root.cal.month || 1);
                                    }
                                }
                            }
                            MW.MWButton {
                                text: "Go"
                                variant: "primary"
                                heightPx: 28
                                horizontalPad: 8
                                onClicked: {
                                    const yv = parseInt(String(customYearInput.text || "").trim(), 10);
                                    if (!isNaN(yv) && yv >= 1 && yv <= 9999) {
                                        customYearInput.text = "";
                                        root.yearMenuOpen = false;
                                        root.setYearMonth(yv, root.cal.month || 1);
                                    }
                                }
                            }
                        }

                        ListView {
                            id: yearListView
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            clip: true
                            spacing: 3
                            boundsBehavior: Flickable.StopAtBounds
                            model: root.yearList

                            delegate: Rectangle {
                                required property int modelData
                                readonly property bool isCurY: modelData === Number(root.cal.year || 2026)
                                width: yearListView.width
                                height: 28
                                radius: DS.Tokens.radiusControl
                                color: isCurY ? DS.Tokens.accent : (yItemMa.containsMouse ? DS.Tokens.bgHover : DS.Tokens.bgSunken)
                                border.width: 1
                                border.color: isCurY ? DS.Tokens.accent : (yItemMa.containsMouse ? DS.Tokens.borderActive : DS.Tokens.borderHairline)

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    Text {
                                        text: String(modelData)
                                        font.family: DS.Tokens.fontMono
                                        font.pixelSize: DS.Tokens.typeSm
                                        font.weight: isCurY ? Font.Bold : Font.Medium
                                        color: isCurY ? DS.Tokens.onAccent : DS.Tokens.textPrimary
                                    }
                                    Item { Layout.fillWidth: true }
                                    Text {
                                        visible: modelData === Number(String(root.cal.today || "2026").slice(0, 4))
                                        text: "NOW"
                                        font.family: DS.Tokens.fontMono
                                        font.pixelSize: 9
                                        font.weight: Font.Bold
                                        color: isCurY ? DS.Tokens.onAccent : DS.Tokens.accent
                                    }
                                }

                                MouseArea {
                                    id: yItemMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        root.yearMenuOpen = false;
                                        root.setYearMonth(modelData, root.cal.month || 1);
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
