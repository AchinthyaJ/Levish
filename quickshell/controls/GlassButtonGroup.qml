// Liquid Glass ButtonGroup (verb: Share): related actions in one body of glass.
// The group is the single glass pill ("sm" 32px, "md" 40px, "lg" 48px); items
// inside are plain buttons with no background or glass of their own. Hovering any
// item swells the whole body, pressing grows it, and keyboard focus uses one tab
// stop with Left/Right arrow navigation between items.
pragma ComponentBehavior: Bound
import QtQuick
import "../common" as C
import "../common/Theme.js" as Theme
import "../common" as Pal

Rectangle {
    id: group

    // Model: [{ kind: "prev", act: "previous", label: "Previous", primary: false, disabled: false }, ...]
    property var items: []
    property string size: "md"          // "sm" (32px) | "md" (40px) | "lg" (48px)
    property string material: "tinted"  // "tinted" | "clear"
    property bool loop: true
    property real uiScale: 1.0
    property color tintColor: Pal.Palette.ink

    signal triggered(string act)

    readonly property real baseH: size === "sm" ? 32 : (size === "lg" ? 48 : 40)
    readonly property real groupH: Math.round(baseH * uiScale)
    readonly property real itemW: Math.round((baseH - 4) * uiScale)
    readonly property real padX: Math.round(4 * uiScale)
    readonly property real itemGap: Math.round(2 * uiScale)
    readonly property real iconPx: Math.round((size === "sm" ? 13 : (size === "lg" ? 17 : 15)) * uiScale)

    property int focusIndex: 0
    property int hoveredIndex: -1
    property int pressedIndex: -1
    readonly property bool groupHovered: group.enabled && (hoveredIndex >= 0 || groupHover.hovered)
    readonly property bool anyPressed: group.enabled && pressedIndex >= 0

    function _triggerItem(idx) {
        if (!group.enabled || idx < 0 || idx >= group.items.length) return
        const item = group.items[idx]
        if (!item || item.disabled) return
        group.triggered(item.act)
    }

    function _moveFocus(delta) {
        const n = group.items ? group.items.length : 0
        if (n === 0) return
        let nxt = group.focusIndex + delta
        if (group.loop) {
            nxt = ((nxt % n) + n) % n
        } else {
            nxt = Math.max(0, Math.min(n - 1, nxt))
        }
        group.focusIndex = nxt
    }

    implicitHeight: groupH
    implicitWidth: Math.max(groupH, padX * 2 + (items ? items.length : 0) * itemW + Math.max(0, (items ? items.length : 0) - 1) * itemGap)
    height: implicitHeight
    width: implicitWidth
    radius: height / 2

    activeFocusOnTab: group.enabled && items && items.length > 0

    Keys.onLeftPressed: _moveFocus(-1)
    Keys.onRightPressed: _moveFocus(1)
    Keys.onPressed: (ev) => {
        if (!group.enabled) return
        if (ev.key === Qt.Key_Home) {
            group.focusIndex = 0
            ev.accepted = true
        } else if (ev.key === Qt.Key_End) {
            group.focusIndex = Math.max(0, group.items.length - 1)
            ev.accepted = true
        } else if (ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter || ev.key === Qt.Key_Space) {
            _triggerItem(group.focusIndex)
            ev.accepted = true
        }
    }

    HoverHandler {
        id: groupHover
        enabled: group.enabled
    }

    // One body of clear glass: low interior tint so backdrop blur carries the surface; swells on hover, grows on press
    color: {
        const baseA = group.material === "clear" ? 0.015 : (Pal.Palette.liquidGlass ? 0.025 : 0.06)
        const hoverA = group.material === "clear" ? 0.04 : (Pal.Palette.liquidGlass ? 0.05 : 0.10)
        const pressA = group.material === "clear" ? 0.07 : (Pal.Palette.liquidGlass ? 0.08 : 0.14)
        const a = group.anyPressed ? pressA : (group.groupHovered ? hoverA : baseA)
        return Qt.rgba(group.tintColor.r, group.tintColor.g, group.tintColor.b, a)
    }
    border.width: group.activeFocus ? 1.5 : ((Pal.Palette.liquidGlass || group.material === "clear") ? 0 : 1)
    border.color: group.activeFocus
        ? Pal.Palette.accent
        : Pal.Palette.controlEdge

    C.LiquidBounce {
        id: groupBounce
        active: group.enabled
        hovered: group.groupHovered
        pressed: group.anyPressed
        hoverScale: 1.055
        pressScaleX: 1.11
        pressScaleY: 1.05
        impulse: 0.045
        maxPull: 2.2
    }
    transform: [groupBounce.scaleTransform, groupBounce.translateTransform]
    Behavior on color { ColorAnimation { duration: Theme.dur(120) } }
    Behavior on border.color { ColorAnimation { duration: Theme.dur(120) } }

    C.GlassHighlight {
        radius: group.radius
        active: Pal.Palette.liquidGlass || group.material === "clear"
        ink: Pal.Palette.ink
        rimStrength: group.anyPressed ? 1.15 : (group.groupHovered ? 1.0 : 0.85)
        sheenStrength: group.anyPressed ? 1.15 : (group.groupHovered ? 1.0 : 0.9)
    }

    Row {
        id: itemsRow
        anchors.centerIn: parent
        spacing: group.itemGap

        Repeater {
            model: group.items

            delegate: Item {
                id: slot
                required property var modelData
                required property int index

                readonly property bool itemDisabled: !group.enabled || !!modelData.disabled
                readonly property int iconSize: modelData.primary ? Math.round(group.iconPx * 1.15) : group.iconPx

                width: group.itemW
                height: group.groupH

                // Keyboard focus ring (only shown when navigating the toolbar with Tab/Arrows)
                Rectangle {
                    visible: group.activeFocus && group.focusIndex === slot.index
                    anchors.centerIn: parent
                    width: parent.width - 4
                    height: parent.height - 6
                    radius: height / 2
                    color: "transparent"
                    border.color: Pal.Palette.accent
                    border.width: 1.5
                }

                // Plain icon lying inside the shared glass body (no per-item background)
                C.Icon {
                    anchors.centerIn: parent
                    width: slot.iconSize
                    height: slot.iconSize
                    kind: slot.modelData.kind || ""
                    tint: String(slot.itemDisabled ? Pal.Palette.muted : Pal.Palette.text)
                    opacity: slot.itemDisabled ? 0.42 : (itemMA.pressed ? 0.78 : 1.0)
                    scale: itemMA.pressed && !slot.itemDisabled ? 0.86 : 1.0
                    Behavior on scale { SpringAnimation { spring: Theme.springSnappy.spring; damping: Theme.springSnappy.damping } }
                    Behavior on opacity { NumberAnimation { duration: Theme.dur(100) } }
                }

                MouseArea {
                    id: itemMA
                    anchors.fill: parent
                    enabled: !slot.itemDisabled
                    hoverEnabled: true
                    cursorShape: slot.itemDisabled ? Qt.ArrowCursor : Qt.PointingHandCursor

                    onContainsMouseChanged: {
                        if (containsMouse) group.hoveredIndex = slot.index
                        else if (group.hoveredIndex === slot.index) group.hoveredIndex = -1
                    }
                    onPressed: {
                        group.focusIndex = slot.index
                        group.pressedIndex = slot.index
                    }
                    onReleased: {
                        if (group.pressedIndex === slot.index) group.pressedIndex = -1
                    }
                    onCanceled: {
                        if (group.pressedIndex === slot.index) group.pressedIndex = -1
                    }
                    onClicked: group._triggerItem(slot.index)
                }
            }
        }
    }
}
