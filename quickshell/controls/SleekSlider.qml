// Apple-style thick capsule slider: a 26px pill track with solid accent fill,
// embedded left icon, integrated circular thumb, and compact label/readout.
// Uses optimistic local drag state so async backend echoes never make dragging jumpy.
import QtQuick
import QtQuick.Layouts
import "../common" as C
import "../common/Theme.js" as Theme
import "../common" as Pal

ColumnLayout {
    id: s
    property string kind: ""      // Icon kind shown inside the left end of the pill
    property string label: ""
    property real value: 0        // 0..100
    property real lo: 0           // lowest selectable value
    property bool muted: false
    signal moved(real v)

    property real _dragVal: value
    property int _lastSent: -1
    readonly property bool _lockingLocal: ma.pressed || settleTimer.running
    readonly property real shownVal: _lockingLocal ? _dragVal : value
    readonly property real frac: Math.max(0, Math.min(1, (shownVal - lo) / (100 - lo)))

    Timer {
        id: settleTimer
        interval: 500
        repeat: false
    }

    spacing: 5
    Layout.fillWidth: true

    RowLayout {
        Layout.fillWidth: true
        spacing: 8
        Text {
            text: s.label
            color: Pal.Palette.text
            font.pixelSize: Theme.fs(11.5)
            font.family: "JetBrains Mono"
            font.weight: Font.Medium
            elide: Text.ElideRight
            Layout.fillWidth: true
        }
        Text {
            text: (s.muted && !s._lockingLocal) ? "Muted" : Math.round(s.shownVal) + "%"
            color: (s.muted && !s._lockingLocal) ? Pal.Palette.muted : Pal.Palette.textSecondary
            font.pixelSize: Theme.fs(11)
            font.family: "JetBrains Mono"
        }
    }

    Item {
        id: trackWrap
        Layout.fillWidth: true
        implicitHeight: 26
        activeFocusOnTab: true

        Keys.onLeftPressed: {
            const nxt = Math.max(s.lo, Math.round(s.shownVal - 5))
            s._dragVal = nxt
            settleTimer.restart()
            s.moved(nxt)
        }
        Keys.onRightPressed: {
            const nxt = Math.min(100, Math.round(s.shownVal + 5))
            s._dragVal = nxt
            settleTimer.restart()
            s.moved(nxt)
        }

        Rectangle {
            id: track
            anchors.fill: parent
            radius: height / 2
            clip: true
            color: ma.containsMouse || ma.pressed ? Pal.Palette.surfaceHover : Pal.Palette.controlFill
            border.color: trackWrap.activeFocus ? Pal.Palette.accent : (ma.containsMouse || ma.pressed ? Pal.Palette.glassEdge : Pal.Palette.controlEdge)
            border.width: trackWrap.activeFocus ? 1.5 : 1

            readonly property real minFillW: height
            readonly property real targetFillW: Math.max(minFillW, Math.min(width, minFillW + (width - minFillW) * s.frac))

            // Solid Apple-style filled capsule (instant 1:1 with pointer, zero animation drag lag)
            Rectangle {
                id: fillRect
                height: parent.height
                radius: height / 2
                width: track.targetFillW
                color: (s.muted && !s._lockingLocal)
                    ? Qt.rgba(Pal.Palette.muted.r, Pal.Palette.muted.g, Pal.Palette.muted.b, 0.38)
                    : (ma.containsMouse || ma.pressed ? Qt.lighter(Pal.Palette.accent, 1.06) : Pal.Palette.accent)

                // Circular Apple thumb nestled at the right edge of the active fill
                Rectangle {
                    visible: !(s.muted && !s._lockingLocal)
                    width: parent.height - 6
                    height: parent.height - 6
                    radius: height / 2
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.right: parent.right
                    anchors.rightMargin: 3
                    color: Pal.Palette.ink
                    opacity: ma.pressed ? 1.0 : (ma.containsMouse ? 0.96 : 0.88)
                }
            }

            // Embedded left glyph inside the capsule start
            C.Icon {
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.leftMargin: 6
                width: 14; height: 14
                kind: s.kind
                hierarchical: true
                tint: (s.muted && !s._lockingLocal) ? Pal.Palette.text : "#1c1511"
            }
        }

        MouseArea {
            id: ma
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            function emit(mx) {
                const pad = track.height / 2
                const span = Math.max(1, width - track.height)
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
                s._lastSent = -1
                emit(m.x)
            }
            onPositionChanged: (m) => { if (pressed) emit(m.x) }
            onReleased: (m) => {
                emit(m.x)
                settleTimer.restart()
            }
        }
    }
}
