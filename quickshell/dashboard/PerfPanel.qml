// Performance dashboard: grows out of the performance island on hover.
// Top: CPU · GPU.  Bottom: Storage · Network · Memory.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import "../common" as C
import "../common/Theme.js" as Theme
import "../common" as Pal

PanelWindow {
    id: panel
    required property var store
    property bool open: false
    property bool hovered: hover.containsMouse
    signal closeRequested()
    // Geometry of the island this panel drops from (screen pixels).
    property real anchorLeft: 0
    property real anchorWidth: 200
    // Floating Islands: a separate rounded panel below the bar, not joined to it.
    property bool floating: false
    property real barHeight: 0

    readonly property real flt: floating ? 0 : Theme.fillet
    readonly property real bodyW: 760

    anchors { top: true; left: true }
    // Margins are measured from the bar's bottom edge (its exclusive zone), so one
    // fillet above that edge puts the curved shoulders beside the island.
    // 16px side and 20px bottom transparent headroom let the liquid spring and warp wave overshoot without clipping.
    margins { top: floating ? 10 : 0; left: anchorLeft - flt - 16 }
    implicitWidth: bodyW + 2 * flt + 32
    implicitHeight: col.implicitHeight + 40 + flt + 20
    color: "transparent"
    exclusiveZone: 0
    WlrLayershell.namespace: "levish-panel"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    visible: open || motion.bodyOpacity > 0.01

    C.LiquidPanelMotion {
        id: motion
        open: panel.open
        collapsedScaleX: Math.max(0.22, panel.anchorWidth / (panel.bodyW + 2 * panel.flt))
        collapsedScaleY: 0.14
    }

    Item {
        id: warpHost
        anchors.fill: parent
        focus: panel.open
        Keys.onEscapePressed: panel.closeRequested()

        MouseArea {
            anchors.fill: parent
            z: -1
            enabled: panel.open
            acceptedButtons: Qt.AllButtons
            onPressed: panel.closeRequested()
        }

        Item {
            id: body
            x: 16; y: 0
        width: panel.bodyW + 2 * panel.flt
        height: col.implicitHeight + 40 + panel.flt
        opacity: motion.bodyOpacity

        MouseArea {
            anchors.fill: parent
            anchors.leftMargin: panel.flt
            anchors.rightMargin: panel.flt
            z: -1
            acceptedButtons: Qt.AllButtons
            onPressed: {}
        }

        // Liquid pour from the island: Y drops down fast while X flares outward with gel rebound.
        transform: [
            Scale {
                origin.x: panel.flt + panel.anchorWidth / 2
                origin.y: 0
                xScale: motion.scaleX
                yScale: motion.scaleY
            },
            Translate { y: motion.offsetY }
        ]

        // Floating: a rounded glass card. Unified: the shape that flows out of the bar.
        Rectangle {
            visible: panel.floating
            anchors.fill: parent
            radius: 22
            color: Pal.Palette.glass
            border.color: Pal.Palette.glassEdge
            border.width: Pal.Palette.liquidGlass ? 0 : 1
            C.GlassHighlight {
                radius: 22; active: Pal.Palette.liquidGlass; ink: Pal.Palette.ink; interactive: false
                rimStrength: 1.0 + motion.crestGlow * 0.9
                sheenStrength: 1.0 + motion.crestGlow * 1.1
            }
        }
        C.DropShape {
            visible: !panel.floating
            anchors.fill: parent
            fillet: panel.flt
            radius: Theme.dropRadius
            fillColor: Pal.Palette.glass
            edgeColor: motion.crestGlow > 0.01
                ? Qt.rgba(Pal.Palette.ink.r, Pal.Palette.ink.g, Pal.Palette.ink.b, Math.min(0.45, Pal.Palette.glassEdge.a + motion.crestGlow * 0.22))
                : Pal.Palette.glassEdge
            morphColor: Pal.Palette.glassMorph
        }

        // Specular liquid crest flash sweeping gently across the curved face as it opens.
        Rectangle {
            anchors.fill: parent
            anchors.leftMargin: panel.flt
            anchors.rightMargin: panel.flt
            radius: panel.floating ? 22 : Theme.dropRadius
            visible: motion.crestGlow > 0.005
            opacity: motion.crestGlow * (Pal.Palette.liquidGlass ? 0.16 : 0.10)
            gradient: Gradient {
                orientation: Gradient.Vertical
                GradientStop { position: 0.0; color: Qt.rgba(Pal.Palette.ink.r, Pal.Palette.ink.g, Pal.Palette.ink.b, 0.9) }
                GradientStop { position: 0.35; color: Qt.rgba(Pal.Palette.ink.r, Pal.Palette.ink.g, Pal.Palette.ink.b, 0.25) }
                GradientStop { position: 1.0; color: "transparent" }
            }
        }

        // The whole panel is one hover target, so moving within it never closes it.
        MouseArea { id: hover; anchors.fill: parent; hoverEnabled: true; propagateComposedEvents: true }

        ColumnLayout {
            id: col
            x: panel.flt + 16; y: panel.flt + 16
            width: panel.bodyW - 32
            spacing: 8
            opacity: motion.contentOpacity
            transform: [
                Scale {
                    origin.x: col.width / 2
                    origin.y: 0
                    xScale: motion.contentScale
                    yScale: motion.contentScale
                },
                Translate { y: motion.contentOffsetY }
            ]

            // ── Top row ────────────────────────────────────────────
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                StatCard {
                    Layout.fillWidth: true
                    kind: "cpu"; title: "CPU"; subtitle: panel.store.cpuModel
                    tint: Pal.Palette.accent
                    value: panel.store.metrics.cpu_percent
                    temp: panel.store.metrics.cpu_temp
                }
                StatCard {
                    Layout.fillWidth: true
                    label: "GPU"; title: "GPU"
                    subtitle: panel.store.metrics.gpu_percent === null ? "No GPU data" : "Graphics"
                    tint: Pal.Palette.accent
                    value: panel.store.metrics.gpu_percent === null ? 0 : panel.store.metrics.gpu_percent
                    temp: panel.store.metrics.gpu_temp
                }
            }

            // ── Bottom row ─────────────────────────────────────────
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                // Storage
                Card {
                    Layout.preferredWidth: 206
                    Layout.preferredHeight: 150
                    RowLayout {
                        anchors.fill: parent
                        spacing: 12
                        C.Ring {
                            Layout.preferredWidth: 84; Layout.preferredHeight: 84
                            value: parseFloat(panel.store.disk) || 0
                            arcColor: Pal.Palette.accent
                            label: Math.round(parseFloat(panel.store.disk) || 0) + "%"
                            caption: "Used"
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            Text { text: "Storage"; color: Pal.Palette.text; font.pixelSize: Theme.fs(12); font.weight: Font.DemiBold }
                            Text { text: panel.store.diskText; color: Pal.Palette.muted; font.pixelSize: Theme.fs(10); wrapMode: Text.WordWrap; Layout.fillWidth: true }
                        }
                    }
                }

                // Network
                Card {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 150
                    ColumnLayout {
                        anchors.fill: parent
                        spacing: 4
                        RowLayout {
                            spacing: 8
                            C.Icon { kind: "network"; tint: Pal.Palette.accent; width: 14; height: 14 }
                            Text { text: "Network"; color: Pal.Palette.accent; font.pixelSize: Theme.fs(12); font.weight: Font.DemiBold }
                        }
                        NetGraph {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 46
                            value: panel.store.metrics.net_down_mbps
                        }
                        NetRow { label: "Download"; value: panel.store.metrics.net_down_mbps.toFixed(2) + " MB/s" }
                        NetRow { label: "Upload";   value: panel.store.metrics.net_up_mbps.toFixed(2) + " MB/s" }
                    }
                }

                // Memory
                Card {
                    Layout.preferredWidth: 170
                    Layout.preferredHeight: 150
                    ColumnLayout {
                        anchors.fill: parent
                        spacing: 4
                        RowLayout {
                            spacing: 8
                            Rectangle {
                                width: ramTag.implicitWidth + 10; height: 16; radius: 5
                                color: Pal.Palette.liquidGlass ? Qt.rgba(Pal.Palette.accent.r, Pal.Palette.accent.g, Pal.Palette.accent.b, 0.10) : "transparent"
                                border.color: Pal.Palette.accent; border.width: 1
                                Text {
                                    id: ramTag
                                    anchors.centerIn: parent
                                    text: "RAM"; color: Pal.Palette.accent
                                    font.pixelSize: Theme.fs(9); font.weight: Font.Bold; font.letterSpacing: 0.6
                                }
                            }
                            Text { text: "Memory"; color: Pal.Palette.text; font.pixelSize: Theme.fs(12); font.weight: Font.DemiBold }
                        }
                        C.Ring {
                            Layout.alignment: Qt.AlignHCenter
                            Layout.preferredWidth: 78; Layout.preferredHeight: 78
                            value: panel.store.metrics.ram_percent
                            arcColor: Pal.Palette.accent
                            label: Math.round(panel.store.metrics.ram_percent) + "%"
                            caption: "Used"
                        }
                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: panel.store.metrics.ram_used_gb.toFixed(1) + " / " + panel.store.metrics.ram_total_gb.toFixed(1) + " GB"
                            color: Pal.Palette.muted; font.pixelSize: Theme.fs(10)
                        }
                    }
                }
            }
        }
    }
    }

    C.LiquidWarpOverlay {
        sourceItem: warpHost
        motion: motion
        anchorX: (16 + panel.flt + panel.anchorWidth / 2) / Math.max(1, warpHost.width)
        anchorY: 0.0
    }
}
