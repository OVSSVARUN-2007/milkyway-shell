// Background.qml — Pre-blurred, darkened, theme-tinted, and vignetted wallpaper canvas.
import QtQuick

Item {
    id: root
    required property var theme
    required property string backgroundPath
    property bool activeState: false

    anchors.fill: parent

    // Angled blue gradient / dark purple fallback when no image exists or while decoding
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: root.theme.isBlue ? root.theme.bgStart : root.theme.vignette }
            GradientStop { position: 1.0; color: root.theme.isBlue ? root.theme.bgEnd : root.theme.bgTint }
        }
    }

    Image {
        id: bgImg
        anchors.fill: parent
        source: root.backgroundPath ? ("file://" + root.backgroundPath) : ""
        fillMode: Image.PreserveAspectCrop
        asynchronous: false
        smooth: true
        cache: false
        visible: status === Image.Ready
    }

    // Subtle radial depth vignette (deepens gently when typing or opening lock panels)
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: root.theme.transparent }
            GradientStop { position: 1.0; color: root.theme.vignette }
        }
        opacity: root.activeState ? 0.70 : 0.48
        Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
    }
}
