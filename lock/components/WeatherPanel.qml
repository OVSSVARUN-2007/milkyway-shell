// WeatherPanel.qml — Top-right interactive cached Weather & multi-day Forecast drawer (zero network calls).
import QtQuick
import QtQuick.Effects

Item {
    id: root
    required property var theme
    required property real screenH
    required property real screenW
    required property bool open
    property string weatherIcon: "󰖐"
    property string weatherTemp: "--°C"
    property string weatherCity: ""
    property string weatherFeels: ""
    property string weatherHumidity: ""
    property string weatherWind: ""
    property string weatherDesc: ""
    property string weatherAqi: ""
    property string weatherUv: ""
    property string weatherRain: ""
    property string weatherSun: ""
    property string weatherUpdated: ""
    property var forecast: []

    signal closeRequested()

    readonly property real panelW: Math.max(264, Math.round(root.screenW * 0.20))
    readonly property real edgeMargin: Math.round(root.screenH * 0.03)
    readonly property real pillH: Math.max(32, Math.round(root.screenH * 0.038))
    readonly property real cornerR: root.theme.isWaybar ? Math.max(0, root.theme.px(root.theme.cardRadiusPx, root.screenH)) : (root.theme.isBlue ? Math.max(10, root.theme.px(12, root.screenH)) : Math.max(14, root.theme.px(18, root.screenH)))
    readonly property real fontPx: Math.max(12, Math.round(root.screenH * 0.0135))
    readonly property real smallPx: Math.max(10, Math.round(root.screenH * 0.0115))

    anchors.top: parent.top
    anchors.right: parent.right
    anchors.topMargin: root.edgeMargin + root.pillH + root.theme.grid(1.5, root.screenH)
    anchors.rightMargin: root.edgeMargin
    width: panelW
    height: visible ? panelCard.implicitHeight : 0
    visible: opacity > 0.01
    opacity: root.open ? 1.0 : 0.0
    scale: root.open ? 1.0 : 0.96
    transformOrigin: Item.TopRight

    Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
    Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

    MouseArea {
        anchors.fill: parent
        onClicked: {}
    }

    MultiEffect {
        source: panelCard
        anchors.fill: panelCard
        visible: root.theme.isPurple
        shadowEnabled: true
        shadowColor: root.theme.glow
        shadowBlur: 0.95
    }

    Rectangle {
        id: panelCard
        width: root.panelW
        implicitHeight: col.implicitHeight + root.theme.grid(3, root.screenH)
        radius: root.cornerR
        color: root.theme.panelBg
        border.width: root.theme.isWaybar ? Math.max(0, root.theme.borderWidthPx) : 1
        border.color: root.theme.border

        Column {
            id: col
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: root.theme.grid(1.5, root.screenH)
            spacing: root.theme.grid(1.25, root.screenH)

            // Header: Weather icon + condition + Close
            Item {
                width: parent.width
                height: Math.max(26, Math.round(root.screenH * 0.028))

                Row {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: root.theme.grid(1, root.screenH)

                    Text {
                        text: root.weatherIcon
                        color: root.theme.accentBright
                        font.family: root.theme.fontMono
                        font.pixelSize: Math.max(16, Math.round(root.screenH * 0.019))
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Text {
                        text: (!root.theme.strictPrivacy && root.weatherCity !== "") ? root.weatherCity : "Weather"
                        color: root.theme.text
                        font.family: root.theme.fontSans
                        font.pixelSize: Math.max(13, Math.round(root.screenH * 0.0145))
                        font.weight: Font.DemiBold
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }

                Item {
                    width: Math.max(24, Math.round(root.screenH * 0.026))
                    height: width
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter

                    Rectangle {
                        anchors.fill: parent
                        radius: width / 2
                        color: closeMa.containsMouse ? root.theme.surfaceHover : root.theme.surfaceLight
                        border.width: 1
                        border.color: root.theme.border
                    }
                    Text {
                        anchors.centerIn: parent
                        text: "󰅖"
                        color: root.theme.textDim
                        font.family: root.theme.fontMono
                        font.pixelSize: root.smallPx
                    }
                    MouseArea {
                        id: closeMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.closeRequested()
                    }
                }
            }

            // Current summary card
            Rectangle {
                width: parent.width
                height: summaryCol.implicitHeight + root.theme.grid(2, root.screenH)
                radius: Math.max(8, Math.round(root.cornerR * 0.68))
                color: root.theme.surfaceLight
                border.width: 1
                border.color: root.theme.border

                Column {
                    id: summaryCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.margins: root.theme.grid(1.2, root.screenH)
                    spacing: root.theme.grid(0.6, root.screenH)

                    Row {
                        width: parent.width
                        spacing: root.theme.grid(1, root.screenH)

                        Text {
                            text: root.weatherTemp
                            color: root.theme.text
                            font.family: root.theme.fontDisplay
                            font.pixelSize: Math.max(22, Math.round(root.screenH * 0.028))
                            font.weight: Font.Bold
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Text {
                            text: root.weatherDesc !== "" ? root.weatherDesc : "Cached conditions"
                            color: root.theme.textDim
                            font.family: root.theme.fontSans
                            font.pixelSize: root.fontPx
                            elide: Text.ElideRight
                            width: Math.max(60, parent.width - 78)
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    Row {
                        visible: root.weatherFeels !== "" || root.weatherHumidity !== "" || root.weatherWind !== ""
                        spacing: root.theme.grid(1.5, root.screenH)

                        Text {
                            visible: root.weatherFeels !== ""
                            text: "Feels " + root.weatherFeels
                            color: root.theme.textMuted
                            font.family: root.theme.fontSans
                            font.pixelSize: root.smallPx
                        }
                        Text {
                            visible: root.weatherHumidity !== ""
                            text: "󰖎 " + root.weatherHumidity
                            color: root.theme.textMuted
                            font.family: root.theme.fontMono
                            font.pixelSize: root.smallPx
                        }
                        Text {
                            visible: root.weatherWind !== ""
                            text: "󰖝 " + root.weatherWind
                            color: root.theme.textMuted
                            font.family: root.theme.fontMono
                            font.pixelSize: root.smallPx
                        }
                    }

                    Row {
                        visible: (!root.theme.strictPrivacy) && (root.weatherAqi !== "" || root.weatherUv !== "" || root.weatherRain !== "")
                        spacing: root.theme.grid(1.2, root.screenH)

                        Text {
                            visible: root.weatherRain !== "" && root.weatherRain !== "--"
                            text: "󰖗 " + root.weatherRain
                            color: root.theme.accentBright
                            font.family: root.theme.fontMono
                            font.pixelSize: Math.max(9, root.smallPx - 1)
                        }
                        Text {
                            visible: root.weatherUv !== "" && root.weatherUv !== "UV --"
                            text: root.weatherUv
                            color: root.theme.textMuted
                            font.family: root.theme.fontSans
                            font.pixelSize: Math.max(9, root.smallPx - 1)
                        }
                        Text {
                            visible: root.weatherAqi !== "" && root.weatherAqi !== "--"
                            text: root.weatherAqi
                            color: root.theme.textMuted
                            font.family: root.theme.fontSans
                            font.pixelSize: Math.max(9, root.smallPx - 1)
                        }
                    }

                    Text {
                        visible: (!root.theme.strictPrivacy) && (root.weatherSun !== "" || root.weatherUpdated !== "")
                        text: (root.weatherSun !== "" ? root.weatherSun : "") + (root.weatherSun !== "" && root.weatherUpdated !== "" ? " · " : "") + (root.weatherUpdated || "")
                        color: root.theme.textMuted
                        font.family: root.theme.fontSans
                        font.pixelSize: Math.max(9, root.smallPx - 1)
                    }
                }
            }

            // Forecast rows
            Column {
                visible: root.forecast && root.forecast.length > 0
                width: parent.width
                spacing: root.theme.grid(0.65, root.screenH)

                Repeater {
                    model: root.forecast || []
                    delegate: Rectangle {
                        required property var modelData
                        width: parent.width
                        height: Math.max(28, Math.round(root.screenH * 0.030))
                        radius: Math.max(6, Math.round(root.cornerR * 0.45))
                        color: root.theme.surface
                        border.width: 1
                        border.color: root.theme.border

                        Item {
                            anchors.fill: parent
                            anchors.leftMargin: root.theme.grid(1.2, root.screenH)
                            anchors.rightMargin: root.theme.grid(1.2, root.screenH)

                            Text {
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                text: modelData.day || ""
                                color: root.theme.textDim
                                font.family: root.theme.fontSans
                                font.pixelSize: root.smallPx
                                font.weight: Font.Medium
                            }

                            Text {
                                anchors.centerIn: parent
                                text: modelData.icon || "󰖐"
                                color: root.theme.accentBright
                                font.family: root.theme.fontMono
                                font.pixelSize: Math.max(13, Math.round(root.screenH * 0.015))
                            }

                            Text {
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                text: (modelData.high || "--") + " / " + (modelData.low || "--")
                                color: root.theme.text
                                font.family: root.theme.fontSans
                                font.pixelSize: root.smallPx
                                font.weight: Font.Medium
                            }
                        }
                    }
                }
            }
        }
    }
}
