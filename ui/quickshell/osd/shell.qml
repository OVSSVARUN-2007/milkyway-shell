// Milkyway Meridian v8.0.5 — Horizontal Precision Telemetry OSD Toast
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "design-system" as DS
import "components" as MW

ShellRoot {
    id: root

    readonly property string stateFile: (Quickshell.env("XDG_CACHE_HOME") || (Quickshell.env("HOME") + "/.cache")) + "/waybar-shell/qs-osd.json"
    property bool osdVisible: false
    property string osdIcon: "󰕾"
    property string osdTitle: "Volume"
    property string osdBody: ""
    property int osdProgress: -1
    property string osdUrgency: "normal"
    property string barPos: "top"
    property int timeoutMs: 2200

    function loadOsd() {
        try {
            const raw = osdView.text();
            if (!raw) return;
            const d = JSON.parse(raw);
            if (!d || typeof d !== "object") return;
            osdIcon = String(d.icon || "󰂚");
            osdTitle = String(d.title || "Notice");
            osdBody = String(d.body || "");
            osdProgress = d.progress !== undefined ? parseInt(d.progress, 10) : -1;
            osdUrgency = String(d.urgency || "normal");
            barPos = (d.bar_position === "bottom") ? "bottom" : "top";
            timeoutMs = Math.max(900, Math.min(6000, parseInt(d.timeout_ms || 2200, 10) || 2200));
            osdVisible = !!d.visible;
            if (osdVisible) {
                hideTimer.interval = timeoutMs;
                hideTimer.restart();
            }
        } catch (e) {}
    }

    Timer {
        id: hideTimer
        repeat: false
        onTriggered: root.osdVisible = false
    }

    FileView {
        id: osdView
        path: root.stateFile
        blockLoading: true
        watchChanges: true
        onFileChanged: {
            reload();
            root.loadOsd();
        }
    }

    Component.onCompleted: loadOsd()

    PanelWindow {
        id: win
        visible: root.osdVisible
        anchors.top: root.barPos !== "bottom"
        anchors.bottom: root.barPos === "bottom"
        margins.top: root.barPos !== "bottom" ? 44 : 0
        margins.bottom: root.barPos === "bottom" ? 68 : 0
        implicitWidth: 320
        implicitHeight: 54
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "quickshell-osd"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        color: "transparent"

        readonly property color catColor: root.osdUrgency === "critical" ? DS.Tokens.danger : (root.osdTitle.indexOf("Brightness") >= 0 ? DS.Tokens.warning : DS.Tokens.accent)

        MW.MWSurface {
            anchors.fill: parent
            open: root.osdVisible
            cornerRadius: 8
            elevation: 1

            Rectangle {
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.margins: 6
                width: 3
                radius: 2
                color: win.catColor
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 16
                anchors.rightMargin: 12
                spacing: 10

                Rectangle {
                    width: 32
                    height: 32
                    radius: 4
                    color: DS.Tokens.bgSunken
                    border.width: 1
                    border.color: DS.Tokens.borderHairline
                    Text {
                        anchors.centerIn: parent
                        text: root.osdIcon
                        font.family: DS.Tokens.fontMono
                        font.pixelSize: 15
                        color: win.catColor
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        Text {
                            text: root.osdTitle
                            font.family: DS.Tokens.fontSans
                            font.pixelSize: 12
                            font.weight: Font.Bold
                            color: DS.Tokens.textPrimary
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                        Text {
                            visible: root.osdProgress >= 0
                            text: root.osdProgress + "%"
                            font.family: DS.Tokens.fontMono
                            font.pixelSize: 11
                            font.weight: Font.Bold
                            color: win.catColor
                        }
                    }

                    Rectangle {
                        visible: root.osdProgress >= 0
                        Layout.fillWidth: true
                        height: 4
                        radius: 2
                        color: DS.Tokens.bgSunken
                        Rectangle {
                            width: Math.max(4, parent.width * Math.max(0, Math.min(1, root.osdProgress / 100.0)))
                            height: parent.height
                            radius: 2
                            color: win.catColor
                            Behavior on width { NumberAnimation { duration: 75 } }
                        }
                    }

                    Text {
                        visible: root.osdBody !== ""
                        text: root.osdBody
                        font.family: DS.Tokens.fontSans
                        font.pixelSize: 10
                        color: DS.Tokens.textSecondary
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }
            }
        }
    }
}
