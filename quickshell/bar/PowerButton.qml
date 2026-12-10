// Power button: accent power icon, brightens on hover.
import QtQuick
import "../common" as C
import "../common/Theme.js" as Theme
import "../common" as Pal

Rectangle {
    id: btn
    signal clicked()
    implicitWidth: 24; implicitHeight: 24
    radius: 12
    color: ma.containsMouse ? "#33e94560" : Qt.rgba(Pal.Palette.ink.r, Pal.Palette.ink.g, Pal.Palette.ink.b, 0.03)
    C.LiquidBounce {
        id: btnBounce
        hovered: ma.containsMouse
        pressed: ma.pressed
        hoverScale: 1.12
        maxPull: 1.5
    }
    transform: [btnBounce.scaleTransform, btnBounce.translateTransform]
    Behavior on color { ColorAnimation { duration: Theme.dur(160) } }
    C.GlassHighlight { radius: 12; active: Pal.Palette.liquidGlass; ink: Pal.Palette.ink; rimStrength: 0.65; sheenStrength: 0.7 }
    C.Icon {
        anchors.centerIn: parent
        width: 13; height: 13
        kind: "power"
        tint: Pal.Palette.accent
    }
    MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: btn.clicked() }
}
