// Liquid Glass Card (verb: Hold): a small frosted surface of content over colour,
// imagery or motion (a weather widget, a now-playing card, a summary).
// Swells with a liquid gel bounce on hover when `hoverable` is true, with a 28px
// default radius, a dark or light backdrop tint, and a subtle hairline rim on dark glass.
import QtQuick
import "../common" as C
import "../common/Theme.js" as Theme
import "../common" as Pal

Rectangle {
    id: card

    property string material: "clear"   // "clear" | "tinted"
    property real tint: -1              // -1 = auto (0.62 dark, 0.85 light) or 0..1 override
    property color tintColor: Pal.Palette.cardBase
    property bool live: false           // true only when content moves behind the card
    property bool hoverable: true       // light liquid hover swell and rim boost

    readonly property bool isDarkTheme: Pal.Palette.ink.r > 0.5
    readonly property real effectiveTint: card.tint >= 0
        ? Math.max(0, Math.min(1, card.tint))
        : (card.isDarkTheme ? 0.28 : 0.65)
    readonly property color clearBaseColor: card.isDarkTheme
        ? Qt.rgba(card.tintColor.r, card.tintColor.g, card.tintColor.b, card.effectiveTint)
        : Qt.rgba(1, 1, 1, card.effectiveTint)

    radius: 28
    color: card.material === "tinted" ? card.tintColor : card.clearBaseColor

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

    // GlassHighlight supplies the razor-thin edge in liquid glass mode; only fall back to 1px border when off.
    border.width: (Pal.Palette.liquidGlass && card.material === "clear") ? 0 : 1
    border.color: cardBounce.isHovered
        ? Qt.rgba(1, 1, 1, card.isDarkTheme ? 0.16 : 0.28)
        : (card.isDarkTheme ? Qt.rgba(1, 1, 1, 0.11) : Qt.rgba(0, 0, 0, 0.08))
    Behavior on border.color { ColorAnimation { duration: Theme.dur(150) } }

    // Extremely light whitish hover tint (brighter highlights stay on the specular rim spots)
    Rectangle {
        z: -1
        anchors.fill: parent
        radius: card.radius
        color: Qt.rgba(1, 1, 1, (card.hoverable && cardBounce.isHovered) ? (card.isDarkTheme ? 0.032 : 0.09) : 0.0)
        Behavior on color { ColorAnimation { duration: Theme.dur(150) } }
    }

    // Subtle glossy glass face sheen
    Rectangle {
        z: -1
        visible: Pal.Palette.liquidGlass && card.material === "clear"
        anchors.fill: parent
        radius: card.radius
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: Qt.rgba(Pal.Palette.ink.r, Pal.Palette.ink.g, Pal.Palette.ink.b, card.isDarkTheme ? 0.045 : 0.14) }
            GradientStop { position: 0.45; color: Qt.rgba(Pal.Palette.ink.r, Pal.Palette.ink.g, Pal.Palette.ink.b, 0.0) }
            GradientStop { position: 1.0; color: Qt.rgba(Pal.Palette.ink.r, Pal.Palette.ink.g, Pal.Palette.ink.b, card.isDarkTheme ? 0.02 : 0.06) }
        }
    }

    // Crisp 1.4px specular glass rim highlight with bouncy hover boost
    C.GlassHighlight {
        z: -1
        radius: card.radius
        active: Pal.Palette.liquidGlass && card.material === "clear"
        ink: Pal.Palette.ink
        interactive: card.hoverable
        hovered: card.hoverable && cardBounce.isHovered
        live: card.live
        rimStrength: cardBounce.isHovered ? 1.42 : 1.0
        sheenStrength: cardBounce.isHovered ? 1.52 : 1.05
    }
}
