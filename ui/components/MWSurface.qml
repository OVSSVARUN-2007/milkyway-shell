// MWSurface.qml — Meridian sharp-chamfered floating panel container with crisp hairline border.
import QtQuick
import "../design-system" as DS

Rectangle {
    id: root
    property bool open: true
    property int elevation: 1
    property int cornerRadius: DS.Tokens.radiusPanel

    radius: cornerRadius
    color: DS.Tokens.bgSurface
    border.width: DS.Tokens.borderWidth
    border.color: DS.Tokens.borderColor

    opacity: open ? 1.0 : 0.0
    scale: open ? 1.0 : 0.985
    transformOrigin: Item.Top

    Behavior on opacity { NumberAnimation { duration: open ? DS.Motion.open : DS.Motion.close; easing.type: DS.Motion.easeStandard } }
    Behavior on scale { NumberAnimation { duration: open ? DS.Motion.open : DS.Motion.close; easing.type: DS.Motion.easeStandard } }
}
