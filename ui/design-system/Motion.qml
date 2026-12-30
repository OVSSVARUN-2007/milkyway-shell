pragma Singleton
// Motion.qml — Crisp Meridian mechanical transition timings & curves.
import QtQuick

QtObject {
    id: motion

    readonly property int fast: Tokens.animFastMs
    readonly property int hover: Tokens.animHoverMs
    readonly property int nav: Tokens.animNavMs
    readonly property int open: Tokens.animOpenMs
    readonly property int close: Tokens.animCloseMs

    readonly property int easeStandard: Easing.OutCubic
    readonly property int easeSnap: Easing.OutQuad
}
