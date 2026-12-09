// Notification drop-down: morphs out of the island with the same fillet silhouette as the
// control panel and performance panel. Its own PanelWindow with exclusiveZone 0, so it never
// reserves space or moves windows. Shows only the notification.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import "../common" as C
import "../common/Theme.js" as Theme
import "../common" as Pal

Scope {
    id: root

    property var screen: null
    property bool active: true            // only the primary screen shows the card
    required property var themeStore
    required property var islandState
    property real anchorWidth: 220        // island width: the card grows out of this

    readonly property bool floating: root.themeStore ? root.themeStore.barMode === "islands" : false
    readonly property real flt: floating ? 0 : Theme.fillet
    readonly property real bodyW: 400
    readonly property bool show: root.active && !!root.islandState && root.islandState.mode === "notification"
    readonly property string fontFamily: root.themeStore ? root.themeStore.fontFamily : "JetBrains Mono"

    PanelWindow {
        id: win
        screen: root.screen
        anchors { top: true }
        margins { top: root.floating ? 10 : 0 }
        implicitWidth: root.bodyW + 2 * root.flt
        implicitHeight: body.height
        color: "transparent"
        exclusiveZone: 0
        WlrLayershell.namespace: "levish-island-notif"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        visible: root.show || body.opacity > 0.01

        Item {
            id: body
            width: win.width
            height: col.implicitHeight + 28 + root.flt
            opacity: root.show ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Theme.dur(220); easing.type: Easing.OutCubic } }

            // Morph: starts at the island's width and height 0, opens to the full card.
            transform: Scale {
                origin.x: body.width / 2
                origin.y: 0
                xScale: root.show ? 1.0 : Math.max(0.2, root.anchorWidth / body.width)
                yScale: root.show ? 1.0 : 0.2
                Behavior on xScale { NumberAnimation { duration: Theme.dur(300); easing.type: Easing.OutCubic } }
                Behavior on yScale { NumberAnimation { duration: Theme.dur(300); easing.type: Easing.OutCubic } }
            }

            // Islands mode: rounded glass card.
            Rectangle {
                visible: root.floating
                anchors.fill: parent
                radius: 22
                color: Pal.Palette.glass
                border.color: Pal.Palette.glassEdge
                border.width: 1
            }

            // Unified mode: fillet silhouette flush with the bar (same shape as the control panel).
            // The outline starts on the bar's bottom edge, flows out through the fillets and
            // runs down the sides, so it continues the bar's border line.
            Canvas {
                id: shape
                visible: !root.floating
                anchors.fill: parent
                readonly property real filletPx: root.flt
                readonly property real cornerPx: Theme.dropRadius
                readonly property string fillColor: String(Pal.Palette.glass)
                readonly property string edgeColor: String(Pal.Palette.glassEdge)
                onFillColorChanged: requestPaint()
                onEdgeColorChanged: requestPaint()
                onWidthChanged: requestPaint()
                onHeightChanged: requestPaint()
                onFilletPxChanged: requestPaint()

                onPaint: {
                    const ctx = getContext("2d")
                    ctx.reset()
                    const W = width, H = height
                    if (W <= 0 || H <= 0) return
                    const Fl = filletPx, Rr = Math.min(cornerPx, H - Fl, W / 2)
                    const x0 = Fl, x1 = W - Fl

                    ctx.beginPath()
                    ctx.moveTo(0, 0)
                    ctx.quadraticCurveTo(x0, 0, x0, Fl)
                    ctx.lineTo(x0, H - Rr)
                    ctx.arcTo(x0, H, x0 + Rr, H, Rr)
                    ctx.lineTo(x1 - Rr, H)
                    ctx.arcTo(x1, H, x1, H - Rr, Rr)
                    ctx.lineTo(x1, Fl)
                    ctx.quadraticCurveTo(x1, 0, W, 0)
                    ctx.closePath()
                    ctx.fillStyle = fillColor
                    ctx.fill()

                    ctx.beginPath()
                    ctx.moveTo(0, 0.5)
                    ctx.quadraticCurveTo(x0, 0.5, x0, Fl)
                    ctx.lineTo(x0, H - Rr)
                    ctx.arcTo(x0, H, x0 + Rr, H, Rr)
                    ctx.lineTo(x1 - Rr, H)
                    ctx.arcTo(x1, H, x1, H - Rr, Rr)
                    ctx.lineTo(x1, Fl)
                    ctx.quadraticCurveTo(x1, 0.5, W, 0.5)
                    ctx.strokeStyle = edgeColor
                    ctx.lineWidth = 1
                    ctx.stroke()
                }
            }

            // Click anywhere on the card to dismiss it.
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: if (root.islandState) root.islandState.dismissNotificationBanner()
            }

            ColumnLayout {
                id: col
                x: root.flt + 18
                y: 14
                width: root.bodyW - 36
                spacing: 8

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Image {
                        id: appImg
                        Layout.preferredWidth: 24
                        Layout.preferredHeight: 24
                        source: root.islandState ? root.islandState.notifIcon : ""
                        sourceSize.width: 48; sourceSize.height: 48
                        fillMode: Image.PreserveAspectFit
                        asynchronous: true
                        visible: source !== "" && status === Image.Ready
                    }

                    C.Icon {
                        Layout.preferredWidth: 20
                        Layout.preferredHeight: 20
                        visible: !appImg.visible
                        kind: "bell"
                        tint: Pal.Palette.accent
                    }

                    Text {
                        Layout.fillWidth: true
                        text: root.islandState ? root.islandState.notifApp : ""
                        color: Pal.Palette.accent
                        font.pixelSize: Theme.fs(13)
                        font.family: root.fontFamily
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }

                    Text {
                        text: root.islandState ? root.islandState.notifTime : ""
                        color: Pal.Palette.muted
                        font.pixelSize: Theme.fs(12)
                        font.family: root.fontFamily
                    }
                }

                Text {
                    Layout.fillWidth: true
                    text: root.islandState ? root.islandState.notifSummary : ""
                    color: Pal.Palette.text
                    font.pixelSize: Theme.fs(17)
                    font.family: root.fontFamily
                    font.weight: Font.Bold
                    wrapMode: Text.WordWrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    visible: text !== ""
                }

                Text {
                    Layout.fillWidth: true
                    text: root.islandState ? root.islandState.notifBody : ""
                    color: Pal.Palette.muted
                    font.pixelSize: Theme.fs(14)
                    font.family: root.fontFamily
                    wrapMode: Text.WordWrap
                    maximumLineCount: 3
                    elide: Text.ElideRight
                    visible: text !== ""
                }
            }
        }
    }
}
