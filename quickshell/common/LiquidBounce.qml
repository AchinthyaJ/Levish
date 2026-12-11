// Liquid Glass gel/droplet hover & press physics.
// Gives buttons and cards a bouncy, area-conserving squash-and-stretch wobble on
// hover/press/release plus a subtle magnetic lean toward the pointer while hovered.
// Attach to any Rectangle/Item via:
//   C.LiquidBounce { id: bounce; hovered: ma.containsMouse; pressed: ma.pressed }
//   transform: [bounce.scaleTransform, bounce.translateTransform]
import QtQuick
import "Theme.js" as Theme
import "." as Pal

Item {
    id: root

    property bool active: true
    property bool trackHover: true
    property bool hovered: false
    property bool pressed: false

    // Tuneable gel parameters (defaults suit buttons; cards override to gentler values)
    property real hoverScale: 1.07
    property real pressScaleX: 0.96
    property real pressScaleY: 0.90
    property real impulse: 0.048
    property real maxPull: 2.4
    property real springX: Theme.springInteractive.spring
    property real springY: Theme.springInteractive.spring
    property real dampingX: Theme.springInteractive.damping
    property real dampingY: Theme.springInteractive.damping

    readonly property bool motionOn: !(Pal.Palette.store && Pal.Palette.store.reducedMotion)
    readonly property bool isHovered: root.active && (root.hovered || (root.trackHover && (hoverMA.containsMouse || hh.hovered)))
    readonly property bool isPressed: root.active && root.pressed

    property real _squish: 0.0

    readonly property real targetX: {
        if (!root.active) return 1.0
        if (root.isPressed) return root.pressScaleX
        if (root.isHovered) return root.hoverScale + root._squish
        return 1.0 + root._squish
    }
    readonly property real targetY: {
        if (!root.active) return 1.0
        if (root.isPressed) return root.pressScaleY
        if (root.isHovered) return root.hoverScale + root._squish * 0.65
        return 1.0 + root._squish * 0.65
    }

    readonly property bool _hasPointerPos: hoverMA.containsMouse || hh.hovered
    readonly property real _ptrX: hoverMA.containsMouse ? hoverMA.mouseX : hh.point.position.x
    readonly property real _ptrY: hoverMA.containsMouse ? hoverMA.mouseY : hh.point.position.y

    readonly property real targetPullX: {
        if (!root.isHovered || !root.motionOn || root.maxPull <= 0 || !root._hasPointerPos || !root.parent || root.parent.width <= 0)
            return 0.0
        const nx = Math.max(-1.0, Math.min(1.0, (root._ptrX - root.parent.width * 0.5) / (root.parent.width * 0.5)))
        return nx * root.maxPull
    }
    readonly property real targetPullY: {
        if (!root.isHovered || !root.motionOn || root.maxPull <= 0 || !root._hasPointerPos || !root.parent || root.parent.height <= 0)
            return 0.0
        const ny = Math.max(-1.0, Math.min(1.0, (root._ptrY - root.parent.height * 0.5) / (root.parent.height * 0.5)))
        return ny * root.maxPull
    }

    anchors.fill: parent
    z: -1

    MouseArea {
        id: hoverMA
        anchors.fill: parent
        visible: root.active && root.trackHover
        enabled: visible
        hoverEnabled: true
        acceptedButtons: Qt.NoButton
        propagateComposedEvents: true
    }

    HoverHandler {
        id: hh
        target: root.parent
        enabled: root.active && root.trackHover
    }

    Timer {
        id: squishReset
        interval: 70
        repeat: false
        onTriggered: root._squish = 0.0
    }

    onIsHoveredChanged: {
        if (!root.motionOn || !root.active) return
        root._squish = root.isHovered ? root.impulse : -root.impulse * 0.55
        squishReset.restart()
    }

    onIsPressedChanged: {
        if (!root.motionOn || !root.active) return
        if (!root.isPressed) {
            root._squish = root.impulse * 1.15
            squishReset.restart()
        }
    }

    readonly property Scale scaleTransform: Scale {
        origin.x: root.parent ? root.parent.width * 0.5 : 0
        origin.y: root.parent ? root.parent.height * 0.5 : 0
        xScale: root.targetX
        yScale: root.targetY
        Behavior on xScale { enabled: root.motionOn; SpringAnimation { spring: root.springX; damping: root.dampingX; epsilon: 0.003 } }
        Behavior on yScale { enabled: root.motionOn; SpringAnimation { spring: root.springY; damping: root.dampingY; epsilon: 0.003 } }
    }

    readonly property Translate translateTransform: Translate {
        x: root.targetPullX
        y: root.targetPullY
        Behavior on x { enabled: root.motionOn; SpringAnimation { spring: Theme.springGentle.spring; damping: Theme.springGentle.damping; epsilon: 0.25 } }
        Behavior on y { enabled: root.motionOn; SpringAnimation { spring: Theme.springGentle.spring; damping: Theme.springGentle.damping; epsilon: 0.25 } }
    }
}
