// Background.qml — Pre-blurred, darkened, theme-tinted, and vignetted wallpaper canvas.
import QtQuick

Item {
    id: root
    required property var theme
    required property string backgroundPath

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

    // Subtle radial depth vignette
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: root.theme.transparent }
            GradientStop { position: 1.0; color: root.theme.vignette }
        }
        opacity: 0.55
    }
}
