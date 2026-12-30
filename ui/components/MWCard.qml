// MWCard.qml — Meridian architectural instrument card (level 0 = sunken track, level 1 = raised hairline plate).
import QtQuick
import "../design-system" as DS

Rectangle {
    id: card
    property int level: 1
    property bool interactive: false
    property bool hovered: false
    property bool pressed: false
    property bool selected: false
    property bool errorState: false
    property bool accentStripe: false

    radius: DS.Tokens.radiusCard
    color: errorState
           ? DS.Tokens.dangerSoft
           : (selected ? DS.Tokens.accentSoft : (level === 0 ? DS.Tokens.bgSunken : (hovered && interactive ? DS.Tokens.bgHover : DS.Tokens.bgElevated)))
    border.width: DS.Tokens.borderWidth
    border.color: errorState
                  ? DS.Tokens.danger
                  : (selected ? DS.Tokens.borderActive : (hovered && interactive ? DS.Tokens.borderActive : DS.Tokens.borderHairline))

    Behavior on color { ColorAnimation { duration: DS.Motion.hover } }
    Behavior on border.color { ColorAnimation { duration: DS.Motion.hover } }

    Rectangle {
        visible: card.accentStripe && (card.selected || card.errorState)
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.topMargin: 6
        anchors.bottomMargin: 6
        width: 2
        radius: 1
        color: card.errorState ? DS.Tokens.danger : DS.Tokens.accent
    }
}
