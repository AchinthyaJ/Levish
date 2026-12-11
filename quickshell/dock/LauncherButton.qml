// Launcher cell. It opens the existing Levish launcher; no second launcher is built.
// Distinct by shape and glyph, not by a bright accent: a rounded tile with the grid symbol.
import QtQuick
import "../common" as C
import "../common/Theme.js" as Theme
import "../common" as Pal

Item {
    id: btn

    required property var dockState   // DockModel
    required property int iconSize
    property real zoom: Theme.dockZoom
    property string side: "bottom"

    readonly property bool vertical: side === "left" || side === "right"
    width: vertical ? iconSize + 14 : iconSize + Theme.dockCellPad
    height: vertical ? iconSize + Theme.dockCellPad : iconSize + 14

    Rectangle {
        anchors.fill: parent
        anchors.margins: 2
        radius: 14
        color: hover.containsMouse ? Pal.Palette.dockHover : "transparent"
        Behavior on color { ColorAnimation { duration: Theme.dur(160) } }
    }

    Rectangle {
        id: tile
        width: btn.iconSize * 0.9
        height: btn.iconSize * 0.9
        x: btn.vertical ? 4 + (btn.iconSize - width) / 2 : (btn.width - width) / 2
        y: btn.vertical ? (btn.height - height) / 2 : 4 + (btn.iconSize - height) / 2
        radius: width * 0.28
        color: hover.containsMouse ? Qt.rgba(Pal.Palette.ink.r, Pal.Palette.ink.g, Pal.Palette.ink.b, 0.149) : Qt.rgba(Pal.Palette.ink.r, Pal.Palette.ink.g, Pal.Palette.ink.b, 0.086)
        border.color: Pal.Palette.dockEdge
        border.width: Pal.Palette.liquidGlass ? 0 : 1
        C.GlassHighlight { radius: tile.radius; active: Pal.Palette.liquidGlass; ink: Pal.Palette.ink; rimStrength: 0.75; sheenStrength: 0.85 }
        transformOrigin: Item.Center
        C.LiquidBounce {
            id: tileBounce
            trackHover: false
            hovered: hover.containsMouse
            pressed: hover.pressed
            hoverScale: btn.zoom
            pressScaleX: 0.96
            pressScaleY: 0.88
            impulse: 0.055
            maxPull: 0
        }
        transform: [tileBounce.scaleTransform, tileBounce.translateTransform]
        Behavior on color { ColorAnimation { duration: Theme.dur(160) } }

        C.Icon {
            anchors.centerIn: parent
            width: tile.width * 0.5
            height: tile.height * 0.5
            kind: "apps"
            tint: Pal.Palette.text
        }
    }

    MouseArea {
        id: hover
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: btn.dockState.openLauncher()
    }
}
