// MWSettingRow.qml — Standardized setting item with label, subtitle, and right-aligned control slot.
import QtQuick
import QtQuick.Layouts
import "../design-system" as DS

Rectangle {
    id: rowRoot
    property string title: ""
    property string subtitle: ""
    property bool showDivider: true
    default property alias controlSlot: slot.data

    Layout.fillWidth: true
    implicitHeight: Math.max(46, mainRow.implicitHeight + 14)
    color: "transparent"

    RowLayout {
        id: mainRow
        anchors.fill: parent
        anchors.leftMargin: DS.Tokens.spaceMd
        anchors.rightMargin: DS.Tokens.spaceMd
        spacing: DS.Tokens.spaceMd

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2
            Text {
                text: rowRoot.title
                font.family: DS.Tokens.fontSans
                font.pixelSize: DS.Tokens.typeSm
                font.weight: Font.DemiBold
                color: DS.Tokens.textPrimary
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
            Text {
                visible: rowRoot.subtitle !== ""
                text: rowRoot.subtitle
                font.family: DS.Tokens.fontSans
                font.pixelSize: DS.Tokens.typeXs
                color: DS.Tokens.textMuted
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }
        }

        RowLayout {
            id: slot
            spacing: DS.Tokens.spaceSm
        }
    }

    Rectangle {
        visible: rowRoot.showDivider
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: DS.Tokens.spaceMd
        anchors.rightMargin: DS.Tokens.spaceMd
        height: 1
        color: DS.Tokens.borderHairline
    }
}
