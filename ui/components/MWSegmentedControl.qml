// MWSegmentedControl.qml — Recessed Meridian track with razor underline indicator on active segment.
import QtQuick
import QtQuick.Layouts
import "../design-system" as DS

Rectangle {
    id: seg
    property var items: []
    property string currentId: ""
    property bool disabled: false
    signal selected(string id)

    implicitHeight: 30
    implicitWidth: row.implicitWidth + 6
    radius: DS.Tokens.radiusControl + 2
    color: DS.Tokens.bgSunken
    border.width: DS.Tokens.borderWidth
    border.color: DS.Tokens.borderHairline
    opacity: disabled ? DS.Tokens.disabledOpacity : 1.0

    RowLayout {
        id: row
        anchors.fill: parent
        anchors.margins: 2
        spacing: 2

        Repeater {
            model: seg.items
            delegate: Rectangle {
                id: itemRect
                required property var modelData
                readonly property string itemId: typeof modelData === "string" ? modelData : String(modelData.id)
                readonly property string itemLabel: typeof modelData === "string" ? modelData : String(modelData.label)
                readonly property string itemIcon: (typeof modelData === "object" && modelData.icon) ? String(modelData.icon) : ""
                readonly property bool isActive: seg.currentId === itemId

                Layout.fillWidth: true
                Layout.fillHeight: true
                implicitWidth: inner.implicitWidth + 18
                radius: DS.Tokens.radiusControl
                color: isActive ? DS.Tokens.bgElevated : (ima.containsMouse && !seg.disabled ? DS.Tokens.bgHover : "transparent")
                border.width: isActive ? 1 : 0
                border.color: isActive ? DS.Tokens.borderHairline : "transparent"

                Behavior on color { ColorAnimation { duration: DS.Motion.fast } }

                Rectangle {
                    visible: itemRect.isActive
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.leftMargin: 6
                    anchors.rightMargin: 6
                    height: 2
                    radius: 1
                    color: DS.Tokens.accent
                }

                Row {
                    id: inner
                    anchors.centerIn: parent
                    spacing: 5
                    Text {
                        visible: itemRect.itemIcon !== ""
                        anchors.verticalCenter: parent.verticalCenter
                        text: itemRect.itemIcon
                        font.family: DS.Tokens.fontMono
                        font.pixelSize: DS.Tokens.iconXs
                        color: itemRect.isActive ? DS.Tokens.accent : DS.Tokens.textMuted
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: itemRect.itemLabel
                        font.family: DS.Tokens.fontSans
                        font.pixelSize: DS.Tokens.typeXs
                        font.weight: itemRect.isActive ? Font.Bold : Font.Medium
                        color: itemRect.isActive ? DS.Tokens.textPrimary : DS.Tokens.textMuted
                    }
                }

                MouseArea {
                    id: ima
                    anchors.fill: parent
                    enabled: !seg.disabled
                    hoverEnabled: true
                    cursorShape: seg.disabled ? Qt.ArrowCursor : Qt.PointingHandCursor
                    onClicked: seg.selected(itemRect.itemId)
                }
            }
        }
    }
}
