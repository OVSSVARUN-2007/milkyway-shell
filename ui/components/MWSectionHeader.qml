// MWSectionHeader.qml — Meridian section title with inline hairline divider rule.
import QtQuick
import QtQuick.Layouts
import "../design-system" as DS

RowLayout {
    id: hdr
    property string title: ""
    property alias text: hdr.title
    property string subtitle: ""
    Layout.fillWidth: true
    spacing: DS.Tokens.spaceSm

    ColumnLayout {
        spacing: 1
        Text {
            text: hdr.title.toUpperCase()
            font.family: DS.Tokens.fontMono
            font.pixelSize: 10
            font.weight: Font.Bold
            font.letterSpacing: 0.9
            color: DS.Tokens.accent
        }
        Text {
            visible: hdr.subtitle !== ""
            text: hdr.subtitle
            font.family: DS.Tokens.fontSans
            font.pixelSize: DS.Tokens.typeXs
            color: DS.Tokens.textMuted
        }
    }

    Rectangle {
        Layout.fillWidth: true
        height: 1
        color: DS.Tokens.borderHairline
    }
}
