// GlassCard summary tile: 28px corners, clear glassy body, crisp thin rim + diagonal glass sheen + liquid gel hover bounce.
import QtQuick
import "../common" as C
import "../common" as Pal

Rectangle {
    id: card
    default property alias content: inner.data
    property bool hoverable: true
    readonly property bool isDarkTheme: Pal.Palette.ink.r > 0.5
    implicitWidth: 200
    implicitHeight: 100
    radius: 28

    HoverHandler {
        id: cardHH
        enabled: card.hoverable
    }

    C.LiquidBounce {
        id: cardBounce
        active: card.hoverable
        hovered: cardHH.hovered
        hoverScale: 1.009
        impulse: 0.004
        maxPull: 0
        springX: 4.5
        springY: 4.0
        dampingX: 0.36
        dampingY: 0.34
    }
    transform: [cardBounce.scaleTransform, cardBounce.translateTransform]

    z: cardBounce.isHovered ? 2 : 0

    color: Pal.Palette.liquidGlass
        ? (isDarkTheme
            ? Qt.rgba(Pal.Palette.cardBase.r, Pal.Palette.cardBase.g, Pal.Palette.cardBase.b, cardBounce.isHovered ? 0.11 : 0.06)
            : Qt.rgba(1, 1, 1, cardBounce.isHovered ? 0.44 : 0.35))
        : Pal.Palette.card
    border.color: cardBounce.isHovered ? Pal.Palette.glassEdge : Pal.Palette.cardEdge
    // GlassHighlight draws the razor-thin specular rim in liquid glass mode (never double up borders).
    border.width: Pal.Palette.liquidGlass ? 0 : 1

    // Subtle diagonal glass face reflection so the card reads as curved glass without whitish haze.
    Rectangle {
        visible: Pal.Palette.liquidGlass
        anchors.fill: parent
        radius: card.radius
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: Qt.rgba(Pal.Palette.ink.r, Pal.Palette.ink.g, Pal.Palette.ink.b, card.isDarkTheme ? 0.045 : 0.14) }
            GradientStop { position: 0.45; color: Qt.rgba(Pal.Palette.ink.r, Pal.Palette.ink.g, Pal.Palette.ink.b, 0.0) }
            GradientStop { position: 1.0; color: Qt.rgba(Pal.Palette.ink.r, Pal.Palette.ink.g, Pal.Palette.ink.b, card.isDarkTheme ? 0.02 : 0.06) }
        }
    }

    // Liquid Glass: crisp 1.4px specular rim + gentle live light drift + hover boost.
    C.GlassHighlight {
        radius: card.radius
        active: Pal.Palette.liquidGlass
        ink: Pal.Palette.ink
        interactive: card.hoverable
        hovered: card.hoverable && cardBounce.isHovered
        live: card.visible
        rimStrength: (card.hoverable && cardBounce.isHovered) ? 1.38 : 1.05
        sheenStrength: (card.hoverable && cardBounce.isHovered) ? 1.48 : 1.05
    }
    Item { id: inner; anchors.fill: parent; anchors.margins: 12 }
}
