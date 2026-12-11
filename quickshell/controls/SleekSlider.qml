// Liquid Glass RangeSlider: a crisp white pill thumb at rest that swells into a wide
// clear glass lens while held, revealing the track and fill beneath it and squashing/
// stretching with drag velocity. Uses optimistic local drag state so async backend
// echoes never make dragging jumpy.
import QtQuick
import QtQuick.Layouts
import "../common" as C
import "../common/Theme.js" as Theme
import "../common" as Pal

ColumnLayout {
    id: s
    property string kind: ""          // Default startIcon kind (e.g. "volume", "sun")
    property string startIcon: kind   // Icon at the leading end of the track
    property string endIcon: ""       // Optional icon at the trailing end of the track
    property string label: ""
    property bool showValue: true
    property real value: 0            // lo..100
    property real lo: 0               // lowest selectable value
    property bool muted: false
    property string size: "md"        // "sm" (8px) | "md" (12px) | "lg" (18px) | "xl" (26px)
    property color fillColor: Pal.Palette.accent
    property real restFrost: 1.0      // 1 = white pill at rest, 0 = clear glass at rest
    signal moved(real v)

    readonly property real trackHeight: size === "sm" ? 8
                                      : (size === "lg" ? 18
                                      : (size === "xl" ? 26 : 12))
    readonly property real restThumbW: size === "sm" ? 22
                                     : (size === "lg" ? 34
                                     : (size === "xl" ? 34 : 28))
    readonly property real restThumbH: size === "sm" ? 14
                                     : (size === "lg" ? 24
                                     : (size === "xl" ? 22 : 18))
    readonly property real heldThumbW: size === "sm" ? 36
                                     : (size === "lg" ? 54
                                     : (size === "xl" ? 56 : 46))
    readonly property real heldThumbH: size === "sm" ? 22
                                     : (size === "lg" ? 34
                                     : (size === "xl" ? 36 : 28))

    property real _dragVal: value
    property int _lastSent: -1
    property real _velStretch: 0
    property real _prevDragX: 0
    property double _prevDragTime: 0
    readonly property bool _lockingLocal: ma.pressed || settleTimer.running
    readonly property bool isHovered: ma.containsMouse || ma.pressed
    readonly property real shownVal: _lockingLocal ? _dragVal : value
    readonly property real frac: Math.max(0, Math.min(1, (shownVal - lo) / Math.max(1, 100 - lo)))

    Behavior on _velStretch {
        SpringAnimation { spring: Theme.springSnappy.spring; damping: Theme.springSnappy.damping }
    }

    Timer {
        id: settleTimer
        interval: 500
        repeat: false
    }

    Timer {
        id: stretchDecayTimer
        interval: 60
        repeat: false
        onTriggered: s._velStretch = 0
    }

    spacing: 6
    Layout.fillWidth: true

    // ── Header: label on the leading edge, value on the trailing edge ─────────
    RowLayout {
        visible: s.label !== "" || s.showValue
        Layout.fillWidth: true
        spacing: 8

        Text {
            visible: s.label !== ""
            text: s.label
            color: Pal.Palette.text
            font.pixelSize: Theme.fs(11.5)
            font.family: Pal.Palette.fontFamily
            font.weight: Font.Medium
            elide: Text.ElideRight
            Layout.fillWidth: true
        }
        Item {
            visible: s.label === ""
            Layout.fillWidth: true
        }
        Text {
            visible: s.showValue
            text: (s.muted && !s._lockingLocal) ? "Muted" : Math.round(s.shownVal) + "%"
            color: (s.muted && !s._lockingLocal) ? Pal.Palette.muted : Pal.Palette.textSecondary
            font.pixelSize: Theme.fs(11)
            font.family: Pal.Palette.fontFamily
        }
    }

    // ── Track row with optional start / end icons ─────────────────────────────
    RowLayout {
        Layout.fillWidth: true
        spacing: 10

        C.Icon {
            visible: s.startIcon !== ""
            Layout.preferredWidth: 16
            Layout.preferredHeight: 16
            Layout.alignment: Qt.AlignVCenter
            kind: s.startIcon
            hierarchical: true
            tint: String((s.muted && !s._lockingLocal) ? Pal.Palette.muted : Pal.Palette.textSecondary)
        }

        Item {
            id: trackWrap
            Layout.fillWidth: true
            implicitHeight: Math.max(32, s.heldThumbH + 4)
            activeFocusOnTab: true

            function stepBy(delta) {
                const nxt = Math.max(s.lo, Math.min(100, Math.round(s.shownVal + delta)))
                s._dragVal = nxt
                settleTimer.restart()
                s.moved(nxt)
            }

            Keys.onLeftPressed: (ev) => stepBy((ev.modifiers & Qt.ShiftModifier) ? -10 : -5)
            Keys.onRightPressed: (ev) => stepBy((ev.modifiers & Qt.ShiftModifier) ? 10 : 5)
            Keys.onPressed: (ev) => {
                if (ev.key === Qt.Key_Home) {
                    s._dragVal = s.lo; settleTimer.restart(); s.moved(s.lo); ev.accepted = true
                } else if (ev.key === Qt.Key_End) {
                    s._dragVal = 100; settleTimer.restart(); s.moved(100); ev.accepted = true
                } else if (ev.key === Qt.Key_PageUp) {
                    stepBy(10); ev.accepted = true
                } else if (ev.key === Qt.Key_PageDown) {
                    stepBy(-10); ev.accepted = true
                }
            }

            // Track scene captured by ShaderEffectSource so the held lens actually refracts it
            Item {
                id: trackScene
                anchors.fill: parent

                // Track capsule
                Rectangle {
                    id: track
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    height: s.trackHeight
                    radius: height / 2
                    clip: true
                    color: (ma.containsMouse || ma.pressed)
                        ? Qt.rgba(1, 1, 1, Pal.Palette.liquidGlass ? 0.11 : 0.14)
                        : (Pal.Palette.liquidGlass ? Pal.Palette.controlFill : Pal.Palette.track)
                    border.color: trackWrap.activeFocus ? s.fillColor : ((ma.containsMouse || ma.pressed) ? Qt.rgba(1, 1, 1, 0.28) : Pal.Palette.controlEdge)
                    border.width: trackWrap.activeFocus ? 1.5 : (Pal.Palette.liquidGlass ? 0.75 : 1)
                    Behavior on color { ColorAnimation { duration: Theme.dur(140) } }
                    Behavior on border.color { ColorAnimation { duration: Theme.dur(140) } }

                    // Track center of thumb (inside [restThumbW/2 .. width - restThumbW/2])
                    readonly property real pad: s.restThumbW / 2
                    readonly property real span: Math.max(1, width - s.restThumbW)
                    readonly property real thumbCenter: pad + span * s.frac

                    // Coloured fill beneath the lens
                    Rectangle {
                        id: fillRect
                        height: parent.height
                        radius: height / 2
                        width: Math.max(height, Math.min(parent.width, track.thumbCenter + height / 2))
                        color: (s.muted && !s._lockingLocal)
                            ? Qt.rgba(Pal.Palette.muted.r, Pal.Palette.muted.g, Pal.Palette.muted.b, 0.42)
                            : (ma.containsMouse || ma.pressed ? Qt.lighter(s.fillColor, 1.06) : s.fillColor)
                        Behavior on color { ColorAnimation { duration: Theme.dur(120) } }
                    }
                }
            }

            ShaderEffectSource {
                id: trackSource
                sourceItem: trackScene
                live: thumb.glassy
                hideSource: false
                visible: false
            }

            // Thumb: crisp white pill at rest -> refractive clear glass lens while held
            Rectangle {
                id: thumb
                readonly property bool isHeld: ma.pressed
                readonly property bool glassy: isHeld || s.restFrost < 0.5
                readonly property real targetW: isHeld ? s.heldThumbW : s.restThumbW
                readonly property real targetH: isHeld ? s.heldThumbH : s.restThumbH

                width: targetW
                height: targetH
                radius: height / 2
                anchors.verticalCenter: parent.verticalCenter
                x: Math.max(-4, Math.min(track.width - width + 4, track.thumbCenter - width / 2))

                Behavior on width { SpringAnimation { spring: Theme.springInteractive.spring; damping: Theme.springInteractive.damping } }
                Behavior on height { SpringAnimation { spring: Theme.springInteractive.spring; damping: Theme.springInteractive.damping } }

                // Solid off-white pill at rest; transparent container when refractive lens is active
                color: glassy ? "transparent" : Pal.Palette.text
                opacity: glassy ? 1.0 : (ma.containsMouse ? 1.0 : 0.90)
                border.width: glassy ? 0 : 1
                border.color: Qt.rgba(0, 0, 0, 0.14)

                // Velocity squash & stretch while dragging + liquidy hover bounce
                property real hoverLift: (!thumb.isHeld && ma.containsMouse) ? 1.15 : 1.0
                Behavior on hoverLift { SpringAnimation { spring: Theme.springInteractive.spring; damping: Theme.springInteractive.damping } }

                transform: Scale {
                    origin.x: thumb.width / 2
                    origin.y: thumb.height / 2
                    xScale: thumb.hoverLift * (1.0 + s._velStretch)
                    yScale: thumb.hoverLift / Math.sqrt(1.0 + s._velStretch)
                }

                // Real refractive Liquid Glass lens bending track & fill underneath
                ShaderEffect {
                    id: lensEffect
                    anchors.fill: parent
                    visible: thumb.glassy && trackScene.width > 0 && trackScene.height > 0
                    readonly property var source: trackSource
                    readonly property vector2d size: Qt.vector2d(width, height)
                    readonly property real radius: thumb.radius
                    readonly property vector2d sourceSize: Qt.vector2d(trackScene.width, trackScene.height)
                    readonly property vector2d lensPos: Qt.vector2d(thumb.x, thumb.y)
                    readonly property color tint: Qt.rgba(Pal.Palette.ink.r, Pal.Palette.ink.g, Pal.Palette.ink.b, 0.03)
                    readonly property real refraction: 6.0
                    readonly property real dispersion: 0.14
                    fragmentShader: Qt.resolvedUrl("../common/liquid_lens.frag.qsb")
                }
            }

            MouseArea {
                id: ma
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor

                function emitAt(mx) {
                    const pad = track.pad
                    const span = track.span
                    const p = Math.max(0, Math.min(1, (mx - pad) / span))
                    const exactVal = s.lo + p * (100 - s.lo)
                    s._dragVal = exactVal
                    const rounded = Math.round(exactVal)
                    if (rounded !== s._lastSent) {
                        s._lastSent = rounded
                        s.moved(rounded)
                    }
                }

                onPressed: (m) => {
                    settleTimer.stop()
                    stretchDecayTimer.stop()
                    s._lastSent = -1
                    s._prevDragX = m.x
                    s._prevDragTime = Date.now()
                    s._velStretch = 0
                    emitAt(m.x)
                }

                onPositionChanged: (m) => {
                    if (!pressed) return
                    const now = Date.now()
                    const dt = Math.max(8, now - s._prevDragTime)
                    const vx = (m.x - s._prevDragX) / dt
                    s._prevDragX = m.x
                    s._prevDragTime = now
                    s._velStretch = Math.min(0.22, Math.abs(vx) * 0.14)
                    stretchDecayTimer.restart()
                    emitAt(m.x)
                }

                onReleased: (m) => {
                    emitAt(m.x)
                    s._velStretch = 0
                    stretchDecayTimer.stop()
                    settleTimer.restart()
                }

                onCanceled: {
                    s._velStretch = 0
                    stretchDecayTimer.stop()
                }
            }
        }

        C.Icon {
            visible: s.endIcon !== ""
            Layout.preferredWidth: 16
            Layout.preferredHeight: 16
            Layout.alignment: Qt.AlignVCenter
            kind: s.endIcon
            hierarchical: true
            tint: String((s.muted && !s._lockingLocal) ? Pal.Palette.muted : Pal.Palette.textSecondary)
        }
    }
}
