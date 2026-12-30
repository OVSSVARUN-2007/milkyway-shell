// MWSlider.qml — Precision Meridian studio fader (slim sunken channel + crisp vertical fader cap).
import QtQuick
import "../design-system" as DS

FocusScope {
    id: sl
    property real value: 50
    property real minimumValue: 0
    property real maximumValue: 100
    property real stepSize: 5
    property color fillColor: DS.Tokens.accent
    property bool disabled: false
    signal moved(real newValue)
    signal committed(real newValue)

    readonly property real norm: Math.max(0.0, Math.min(1.0, (value - minimumValue) / Math.max(0.0001, maximumValue - minimumValue)))

    implicitHeight: 22
    implicitWidth: 160
    opacity: disabled ? DS.Tokens.disabledOpacity : 1.0
    activeFocusOnTab: !disabled

    function valueAtX(px) {
        const ratio = Math.max(0.0, Math.min(1.0, px / Math.max(1, width)));
        return Math.round(minimumValue + ratio * (maximumValue - minimumValue));
    }

    Keys.onPressed: event => {
        if (disabled) return;
        if (event.key === Qt.Key_Left || event.key === Qt.Key_Down) {
            event.accepted = true;
            const nv = Math.max(minimumValue, value - stepSize);
            moved(nv);
            committed(nv);
        } else if (event.key === Qt.Key_Right || event.key === Qt.Key_Up) {
            event.accepted = true;
            const nv = Math.min(maximumValue, value + stepSize);
            moved(nv);
            committed(nv);
        }
    }

    Rectangle {
        id: track
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        height: 6
        radius: 3
        color: DS.Tokens.bgSunken
        border.width: sl.activeFocus ? 1.5 : 1
        border.color: sl.activeFocus ? DS.Tokens.borderFocus : DS.Tokens.borderHairline

        Rectangle {
            width: Math.max(4, parent.width * sl.norm)
            height: parent.height
            radius: 3
            color: sl.fillColor
            Behavior on width { enabled: !ma.pressed; NumberAnimation { duration: DS.Motion.fast; easing.type: DS.Motion.easeSnap } }
        }
    }

    // Crisp hardware fader thumb block
    Rectangle {
        id: thumb
        width: (ma.containsMouse || ma.pressed) ? 10 : 8
        height: (ma.containsMouse || ma.pressed) ? 16 : 14
        radius: 2
        x: Math.max(0, Math.min(parent.width - width, parent.width * sl.norm - width / 2))
        anchors.verticalCenter: parent.verticalCenter
        color: DS.Tokens.isLight ? DS.Tokens.bgCanvas : "#eef1f7"
        border.width: 1
        border.color: sl.fillColor
        Behavior on width { NumberAnimation { duration: DS.Motion.fast } }
        Behavior on height { NumberAnimation { duration: DS.Motion.fast } }
        Behavior on x { enabled: !ma.pressed; NumberAnimation { duration: DS.Motion.fast; easing.type: DS.Motion.easeSnap } }
    }

    MouseArea {
        id: ma
        anchors.fill: parent
        enabled: !sl.disabled
        hoverEnabled: true
        cursorShape: sl.disabled ? Qt.ArrowCursor : Qt.PointingHandCursor
        onPressed: m => sl.moved(sl.valueAtX(m.x))
        onPositionChanged: m => { if (pressed) sl.moved(sl.valueAtX(m.x)); }
        onReleased: m => sl.committed(sl.valueAtX(m.x))
        onWheel: w => {
            const delta = w.angleDelta.y > 0 ? sl.stepSize : -sl.stepSize;
            const nv = Math.max(sl.minimumValue, Math.min(sl.maximumValue, sl.value + delta));
            sl.moved(nv);
            sl.committed(nv);
        }
    }
}
