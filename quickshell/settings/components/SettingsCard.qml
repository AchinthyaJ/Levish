// A titled group of settings rows on one translucent card.
import QtQuick
import QtQuick.Layouts
import "../../common/Theme.js" as Theme
import "../../common" as C
import "../../common" as Pal

Rectangle {
    id: card
    property string title: ""
    property bool hoverable: true
    default property alias content: body.data

    Layout.fillWidth: true
    implicitHeight: body.implicitHeight + 32
    radius: 14
    color: cardBounce.isHovered
        ? Qt.rgba(Pal.Palette.ink.r, Pal.Palette.ink.g, Pal.Palette.ink.b, 0.075)
        : Qt.rgba(Pal.Palette.ink.r, Pal.Palette.ink.g, Pal.Palette.ink.b, 0.055)
    border.color: cardBounce.isHovered ? Pal.Palette.glassEdge : Pal.Palette.surfaceEdge
    border.width: 1
    Behavior on color { ColorAnimation { duration: Theme.dur(140) } }

    HoverHandler {
        id: cardHH
        enabled: card.hoverable
    }

    C.LiquidBounce {
        id: cardBounce
        active: card.hoverable
        hovered: cardHH.hovered
        hoverScale: 1.006
        impulse: 0.003
        maxPull: 0
        springX: 4.5
        springY: 4.0
        dampingX: 0.38
        dampingY: 0.36
    }
    transform: [cardBounce.scaleTransform, cardBounce.translateTransform]
    Behavior on border.color { ColorAnimation { duration: Theme.dur(140) } }
    C.GlassHighlight {
        radius: card.radius; active: Pal.Palette.liquidGlass; ink: Pal.Palette.ink
        hovered: card.hoverable && cardBounce.isHovered
        rimStrength: cardBounce.isHovered ? 1.1 : 0.7
        sheenStrength: cardBounce.isHovered ? 1.15 : 0.75
    }

    // A ColumnLayout, not a Column: children that set Layout.fillWidth (fields, lists) need the card width.
    ColumnLayout {
        id: body
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 16 }
        spacing: 12

        Text {
            visible: card.title !== ""
            text: card.title.toUpperCase()
            color: Pal.Palette.muted
            font.pixelSize: Theme.fs(10)
            font.weight: Font.DemiBold
            font.letterSpacing: 1.2
        }
    }
}
