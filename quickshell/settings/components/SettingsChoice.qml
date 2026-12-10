// Segmented choice: one of a fixed list of options.
import QtQuick
import "../../common/Theme.js" as Theme
import "../../common" as Pal

Row {
    id: c
    property var options: []      // [{ value, label }]
    property var current
    property color accent: Pal.Palette.accent
    signal picked(var value)
    spacing: 4

    Repeater {
        model: c.options
        delegate: Rectangle {
            required property var modelData
            readonly property bool selected: c.current === modelData.value
            height: 28
            width: Math.max(64, label.implicitWidth + 24)
            radius: 8
            color: selected ? Qt.rgba(c.accent.r, c.accent.g, c.accent.b, 0.22) : (ma.containsMouse ? Pal.Palette.surfaceEdge : Pal.Palette.controlFill)
            border.color: selected ? c.accent : Pal.Palette.controlEdge
            border.width: 1

            Pal.LiquidBounce {
                id: choiceBounce
                hovered: ma.containsMouse
                pressed: ma.pressed
                hoverScale: 1.06
                maxPull: 1.6
            }
            transform: [choiceBounce.scaleTransform, choiceBounce.translateTransform]
            Behavior on color { ColorAnimation { duration: Theme.dur(120) } }
            Pal.GlassHighlight { radius: 8; active: Pal.Palette.liquidGlass && (selected || ma.containsMouse); ink: Pal.Palette.ink }

            Text {
                id: label
                anchors.centerIn: parent
                text: modelData.label
                color: selected ? Pal.Palette.text : Pal.Palette.muted
                font.pixelSize: Theme.fs(12)
                font.weight: selected ? Font.DemiBold : Font.Normal
            }
            MouseArea {
                id: ma
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: c.picked(modelData.value)
            }
        }
    }
}
