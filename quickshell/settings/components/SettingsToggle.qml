// On/off switch. Commits on click; the value is always the one the config service reports.
import QtQuick
import "../../common/Theme.js" as Theme
import "../../common" as Pal

Rectangle {
    id: sw
    property bool checked: false
    property color accent: Pal.Palette.accent
    signal toggled(bool value)

    width: 44; height: 24; radius: 12
    color: checked
        ? Qt.rgba(accent.r, accent.g, accent.b, swMa.containsMouse ? 0.95 : 0.85)
        : (swMa.containsMouse ? Pal.Palette.surfaceHover : Pal.Palette.controlEdge)
    border.color: checked ? accent : (swMa.containsMouse ? Pal.Palette.glassEdge : Pal.Palette.controlEdge)
    border.width: 1
    Pal.LiquidBounce {
        id: swBounce
        hovered: swMa.containsMouse
        pressed: swMa.pressed
        hoverScale: 1.08
        pressScaleX: 0.94
        pressScaleY: 0.88
        maxPull: 1.2
    }
    transform: [swBounce.scaleTransform, swBounce.translateTransform]
    Behavior on color { ColorAnimation { duration: Theme.dur(120) } }
    Behavior on border.color { ColorAnimation { duration: Theme.dur(120) } }
    Pal.GlassHighlight { radius: 12; active: Pal.Palette.liquidGlass; ink: Pal.Palette.ink; hovered: swMa.containsMouse }

    Rectangle {
        width: 18; height: 18; radius: 9
        y: 3
        x: sw.checked ? sw.width - width - 3 : 3
        color: Pal.Palette.textPrimary
        Behavior on x { SpringAnimation { spring: Theme.springSnappy.spring; damping: Theme.springSnappy.damping } }
    }

    MouseArea {
        id: swMa
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: sw.toggled(!sw.checked)
    }
}
