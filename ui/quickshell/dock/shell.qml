// Milkyway Meridian v8.0.1 — Bottom-Docked Architectural Command Shelf
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "design-system" as DS

ShellRoot {
    id: root

    readonly property string stateFile: (Quickshell.env("XDG_CACHE_HOME") || (Quickshell.env("HOME") + "/.cache")) + "/waybar-shell/dock-state.json"
    readonly property string dockScript: Quickshell.env("HOME") + "/.config/eww/scripts/dock.sh"
    readonly property string barPos: DS.Tokens.tok.bar_position === "bottom" ? "bottom" : "top"

    property bool dockEnabled: true
    property int iconSize: 36
    property var runningApps: []
    property string hoveredLabel: ""

    property var pinnedItems: [
        { id: "finder",    label: "Files",      icon: "󰉋", action: "files" },
        { id: "terminal",  label: "Terminal",   icon: "", action: "terminal" },
        { id: "browser",   label: "Browser",    icon: "󰈹", action: "browser" },
        { id: "code",      label: "Editor",     icon: "󰨞", action: "editor" }
    ]

    function loadState() {
        try {
            const raw = stateView.text();
            if (!raw) return;
            const d = JSON.parse(raw);
            if (!d || typeof d !== "object") return;
            dockEnabled = d.enabled !== undefined ? !!d.enabled : true;
            if (d.icon_size) iconSize = Math.max(28, Math.min(44, parseInt(d.icon_size, 10) || 36));
            if (Array.isArray(d.apps)) runningApps = d.apps;
        } catch (e) {}
    }

    function runPinned(act) {
        Quickshell.execDetached(["bash", dockScript, "--launch", act]);
    }

    function focusApp(addr) {
        if (!addr) return;
        Quickshell.execDetached(["bash", dockScript, "--focus", addr]);
    }

    function isRunningKey(key) {
        const lk = String(key || "").toLowerCase();
        for (let i = 0; i < runningApps.length; i++) {
            const c = String(runningApps[i].cls || "").toLowerCase();
            if (lk === "finder" && (c.includes("thunar") || c.includes("dolphin") || c.includes("nautilus") || c.includes("files"))) return true;
            if (lk === "terminal" && (c.includes("kitty") || c.includes("alacritty") || c.includes("foot") || c.includes("ghostty") || c.includes("wezterm"))) return true;
            if (lk === "browser" && (c.includes("firefox") || c.includes("chrome") || c.includes("chromium") || c.includes("brave") || c.includes("zen"))) return true;
            if (lk === "code" && (c.includes("code") || c.includes("antigravity") || c.includes("nvim"))) return true;
            if (lk === "settings" && c.includes("milkyway")) return true;
        }
        return false;
    }

    FileView {
        id: stateView
        path: root.stateFile
        blockLoading: true
        watchChanges: true
        onFileChanged: {
            reload();
            root.loadState();
        }
    }

    Component.onCompleted: {
        loadState();
        Quickshell.execDetached(["bash", root.dockScript, "--refresh"]);
    }

    PanelWindow {
        id: dockWin
        visible: root.dockEnabled
        anchors {
            bottom: root.barPos !== "bottom"
            top: root.barPos === "bottom"
        }
        margins {
            bottom: root.barPos !== "bottom" ? 6 : 0
            top: root.barPos === "bottom" ? 6 : 0
        }
        implicitWidth: Math.max(200, shelfBox.implicitWidth + 16)
        implicitHeight: shelfBox.height + 26
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.namespace: "quickshell-dock"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        color: "transparent"

        // Hovered caption tag above shelf
        Rectangle {
            visible: root.hoveredLabel !== ""
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: root.barPos !== "bottom" ? parent.top : undefined
            anchors.bottom: root.barPos === "bottom" ? parent.bottom : undefined
            width: capTxt.implicitWidth + 14
            height: 20
            radius: 4
            color: DS.Tokens.bgCanvas
            border.width: 1
            border.color: DS.Tokens.borderActive
            Text {
                id: capTxt
                anchors.centerIn: parent
                text: root.hoveredLabel
                font.family: DS.Tokens.fontMono
                font.pixelSize: 10
                font.weight: Font.Bold
                color: DS.Tokens.textPrimary
            }
        }

        // Architectural Command Shelf
        Rectangle {
            id: shelfBox
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: root.barPos !== "bottom" ? parent.bottom : undefined
            anchors.top: root.barPos === "bottom" ? parent.top : undefined
            implicitWidth: shelfRow.implicitWidth + 18
            height: root.iconSize + 14
            radius: 8
            color: DS.Tokens.bgSurface
            border.width: 1
            border.color: DS.Tokens.borderColor

            RowLayout {
                id: shelfRow
                anchors.centerIn: parent
                spacing: 6

                // Primary Utility Key: Launcher
                Rectangle {
                    id: launchTile
                    width: root.iconSize
                    height: root.iconSize
                    radius: 5
                    color: launchMa.containsMouse ? DS.Tokens.accent : DS.Tokens.accentSoft
                    border.width: 1
                    border.color: DS.Tokens.borderActive
                    Behavior on color { ColorAnimation { duration: DS.Motion.fast } }
                    Text {
                        anchors.centerIn: parent
                        text: "󰀻"
                        font.family: DS.Tokens.fontMono
                        font.pixelSize: Math.round(root.iconSize * 0.48)
                        color: launchMa.containsMouse ? DS.Tokens.onAccent : DS.Tokens.accent
                    }
                    MouseArea {
                        id: launchMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: root.hoveredLabel = "Launcher"
                        onExited: if (root.hoveredLabel === "Launcher") root.hoveredLabel = ""
                        onClicked: root.runPinned("launcher")
                    }
                }

                Rectangle { width: 1; height: root.iconSize - 8; color: DS.Tokens.borderHairline }

                // Pinned Applications
                Repeater {
                    model: root.pinnedItems
                    delegate: Item {
                        id: pTile
                        required property var modelData
                        readonly property bool isRun: root.isRunningKey(modelData.id)
                        width: root.iconSize
                        height: root.iconSize

                        Rectangle {
                            anchors.fill: parent
                            radius: 5
                            color: pMa.containsMouse ? DS.Tokens.bgHover : (pTile.isRun ? DS.Tokens.bgControl : "transparent")
                            border.width: pTile.isRun || pMa.containsMouse ? 1 : 0
                            border.color: pMa.containsMouse ? DS.Tokens.borderActive : DS.Tokens.borderHairline
                            Behavior on color { ColorAnimation { duration: DS.Motion.fast } }

                            Text {
                                anchors.centerIn: parent
                                text: pTile.modelData.icon
                                font.family: DS.Tokens.fontMono
                                font.pixelSize: Math.round(root.iconSize * 0.48)
                                color: pMa.containsMouse || pTile.isRun ? DS.Tokens.textPrimary : DS.Tokens.textSecondary
                            }
                        }

                        // Sharp architectural active underline mark
                        Rectangle {
                            visible: pTile.isRun
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: -2
                            width: 14
                            height: 2
                            radius: 1
                            color: DS.Tokens.accent
                        }

                        MouseArea {
                            id: pMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: root.hoveredLabel = pTile.modelData.label
                            onExited: if (root.hoveredLabel === pTile.modelData.label) root.hoveredLabel = ""
                            onClicked: root.runPinned(pTile.modelData.action)
                        }
                    }
                }

                // Live non-pinned active windows
                Repeater {
                    model: root.runningApps.filter(a => {
                        const c = String(a.cls || "").toLowerCase();
                        return !(c.includes("thunar") || c.includes("dolphin") || c.includes("nautilus") || c.includes("kitty") || c.includes("alacritty") || c.includes("foot") || c.includes("ghostty") || c.includes("wezterm") || c.includes("firefox") || c.includes("chrome") || c.includes("chromium") || c.includes("brave") || c.includes("code") || c.includes("antigravity") || c.includes("milkyway"));
                    }).slice(0, 5)
                    delegate: Item {
                        id: rTile
                        required property var modelData
                        width: root.iconSize
                        height: root.iconSize

                        Rectangle {
                            anchors.fill: parent
                            radius: 5
                            color: rTile.modelData.focused ? DS.Tokens.accentSoft : (rMa.containsMouse ? DS.Tokens.bgHover : DS.Tokens.bgControl)
                            border.width: 1
                            border.color: rTile.modelData.focused ? DS.Tokens.borderActive : DS.Tokens.borderHairline

                            Text {
                                anchors.centerIn: parent
                                text: rTile.modelData.icon || "󰣆"
                                font.family: DS.Tokens.fontMono
                                font.pixelSize: Math.round(root.iconSize * 0.46)
                                color: rTile.modelData.focused ? DS.Tokens.accent : DS.Tokens.textPrimary
                            }
                        }

                        Rectangle {
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: -2
                            width: rTile.modelData.focused ? 16 : 8
                            height: 2
                            radius: 1
                            color: rTile.modelData.focused ? DS.Tokens.accent : DS.Tokens.textMuted
                        }

                        MouseArea {
                            id: rMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: root.hoveredLabel = rTile.modelData.title || rTile.modelData.cls
                            onExited: if (root.hoveredLabel === (rTile.modelData.title || rTile.modelData.cls)) root.hoveredLabel = ""
                            onClicked: root.focusApp(rTile.modelData.addr)
                        }
                    }
                }

                Rectangle { width: 1; height: root.iconSize - 8; color: DS.Tokens.borderHairline }

                // Settings Key
                Rectangle {
                    width: root.iconSize
                    height: root.iconSize
                    radius: 5
                    color: setMa.containsMouse ? DS.Tokens.bgHover : "transparent"
                    border.width: setMa.containsMouse ? 1 : 0
                    border.color: DS.Tokens.borderHairline
                    Text {
                        anchors.centerIn: parent
                        text: "󰒓"
                        font.family: DS.Tokens.fontMono
                        font.pixelSize: Math.round(root.iconSize * 0.46)
                        color: setMa.containsMouse ? DS.Tokens.accent : DS.Tokens.textSecondary
                    }
                    MouseArea {
                        id: setMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: root.hoveredLabel = "Settings"
                        onExited: if (root.hoveredLabel === "Settings") root.hoveredLabel = ""
                        onClicked: root.runPinned("settings")
                    }
                }
            }
        }
    }
}
