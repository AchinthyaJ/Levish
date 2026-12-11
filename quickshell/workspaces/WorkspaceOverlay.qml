// Workspace Overview Overlay: instant (0 ms) 3-card stacked coverflow of Hyprland
// workspaces (active card in front, prev/next cards tucked behind on each side,
// nothing behind them). Stays open while Super is held and closes immediately on release.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import "../common" as C
import "../common/Theme.js" as Theme
import "../common" as Pal
import "../hypr/HyprCompat.js" as HyprCompat

PanelWindow {
    id: win

    required property var dockState
    property var themeStore: null
    property bool open: false
    property bool autoHideMode: false
    // 0 = stay open until Super is released (or clicked / Escape); > 0 = optional ms timeout.
    property int autoHideMs: 0
    property int pulse: 0

    signal closeRequested()
    signal workspacePicked()
    signal workspaceStepped(int delta)

    visible: open || stage.stageOpacity > 0.01
    anchors { top: true; bottom: true; left: true; right: true }
    exclusiveZone: 0
    color: "transparent"
    WlrLayershell.namespace: "levish-workspaces"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    mask: win.open ? fullMask : emptyMask
    Region { id: fullMask; item: rootCatcher }
    Region { id: emptyMask }

    // Optional fallback timer only when autoHideMs > 0
    Timer {
        id: autoHideTimer
        interval: Math.max(1, win.autoHideMs)
        onTriggered: {
            if (win.autoHideMode && win.autoHideMs > 0 && !stageHover.hovered) {
                win.closeRequested()
            }
        }
    }

    function kickAutoHide() {
        if (win.open && win.autoHideMode && win.autoHideMs > 0) {
            autoHideTimer.restart()
        } else {
            autoHideTimer.stop()
        }
    }

    onPulseChanged: kickAutoHide()
    onOpenChanged: {
        if (open) {
            Hyprland.refreshWorkspaces()
            Hyprland.refreshToplevels()
            focusScope.forceActiveFocus()
            kickAutoHide()
        } else {
            autoHideTimer.stop()
        }
    }
    onAutoHideModeChanged: kickAutoHide()

    // Trackpad scroll debounce
    property real _scrollAccum: 0
    Timer {
        id: scrollReset
        interval: 120
        onTriggered: win._scrollAccum = 0
    }

    // ── Hyprland data helpers ────────────────────────────────────────────
    function listOf(m) {
        return m && m.values !== undefined ? m.values : (m || [])
    }

    function wsIdOf(ws) {
        return ws && typeof ws.id === "number" ? ws.id : Number(ws && ws.id !== undefined ? ws.id : -1)
    }

    readonly property var workspacesList: {
        const raw = listOf(Hyprland.workspaces)
        const out = []
        for (let i = 0; i < raw.length; i++) {
            const ws = raw[i]
            if (wsIdOf(ws) > 0) out.push(ws)
        }
        out.sort((a, b) => wsIdOf(a) - wsIdOf(b))
        return out
    }

    readonly property int activeIndex: {
        for (let i = 0; i < workspacesList.length; i++) {
            if (workspacesList[i].focused) return i
        }
        for (let i = 0; i < workspacesList.length; i++) {
            if (workspacesList[i].active) return i
        }
        return 0
    }

    readonly property var allToplevels: listOf(Hyprland.toplevels)

    function windowsInWorkspace(wsId) {
        const out = []
        for (let i = 0; i < allToplevels.length; i++) {
            const t = allToplevels[i]
            const ipc = t.lastIpcObject
            if (!ipc) continue
            const tws = ipc.workspace ? Number(ipc.workspace.id) : (t.workspace ? wsIdOf(t.workspace) : -1)
            if (tws === wsId) out.push(t)
        }
        out.sort((a, b) => {
            const fa = a.lastIpcObject && typeof a.lastIpcObject.focusHistoryID === "number" ? a.lastIpcObject.focusHistoryID : 999
            const fb = b.lastIpcObject && typeof b.lastIpcObject.focusHistoryID === "number" ? b.lastIpcObject.focusHistoryID : 999
            return fb - fa
        })
        return out
    }

    function monitorBoundsFor(ws) {
        const fallback = { x: 0, y: 0, w: Math.max(1, win.screen ? win.screen.width : 1920), h: Math.max(1, win.screen ? win.screen.height : 1080) }
        const mon = ws && ws.monitor ? ws.monitor : null
        const ipc = mon && mon.lastIpcObject ? mon.lastIpcObject : null
        if (ipc && ipc.width > 0 && ipc.height > 0) {
            const sc = (ipc.scale && ipc.scale > 0) ? ipc.scale : 1
            const rotated = (ipc.transform === 1 || ipc.transform === 3 || ipc.transform === 5 || ipc.transform === 7)
            const lw = (rotated ? ipc.height : ipc.width) / sc
            const lh = (rotated ? ipc.width : ipc.height) / sc
            return { x: ipc.x || 0, y: ipc.y || 0, w: Math.max(1, lw), h: Math.max(1, lh) }
        }
        if (mon && mon.width > 0 && mon.height > 0) {
            return { x: mon.x || 0, y: mon.y || 0, w: mon.width, h: mon.height }
        }
        return fallback
    }

    function switchWorkspace(wsId) {
        Hyprland.dispatch(HyprCompat.dispatchFocusWorkspace(wsId))
    }

    function addWorkspace() {
        let maxId = 0
        for (let i = 0; i < workspacesList.length; i++) {
            const id = wsIdOf(workspacesList[i])
            if (id > maxId) maxId = id
        }
        switchWorkspace(maxId + 1)
    }

    function focusWindow(addr) {
        if (!addr) return
        const normalized = addr.indexOf("0x") === 0 ? addr : ("0x" + addr)
        Hyprland.dispatch(HyprCompat.dispatchFocusWindow(normalized))
        win.workspacePicked()
        win.closeRequested()
    }

    function closeWindow(addr) {
        if (!addr) return
        const normalized = addr.indexOf("0x") === 0 ? addr : ("0x" + addr)
        Hyprland.dispatch(HyprCompat.dispatchCloseWindow(normalized))
        Hyprland.refreshToplevels()
    }

    function appIconFor(cls) {
        const entry = win.dockState ? win.dockState.entryForClass(cls) : null
        const iconName = entry && entry.icon ? entry.icon : cls
        return Quickshell.iconPath(iconName, "application-x-executable")
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (win.open) Hyprland.refreshToplevels()
        }
    }

    MouseArea {
        id: rootCatcher
        anchors.fill: parent
        onClicked: win.closeRequested()
    }

    // ── Compact 3-Card Stacked Coverflow Stage (NO container box, 0 ms response) ──
    readonly property int cardW: 256
    readonly property int cardPreviewH: 140
    readonly property int cardH: cardPreviewH + 36
    readonly property int sideOffset: 158

    Item {
        id: stage
        property real stageOpacity: win.open ? 1 : 0
        property real stageScale: win.open ? 1.0 : 0.93
        Behavior on stageOpacity { NumberAnimation { duration: Theme.dur(120); easing.type: Easing.OutCubic } }
        Behavior on stageScale { NumberAnimation { duration: Theme.dur(150); easing.type: Easing.OutCubic } }

        width: win.cardW + 2 * win.sideOffset + 24
        height: win.cardH + 16
        anchors.centerIn: parent
        opacity: stageOpacity
        scale: stageScale

        HoverHandler {
            id: stageHover
            onHoveredChanged: {
                if (hovered) autoHideTimer.stop()
                else win.kickAutoHide()
            }
        }

        WheelHandler {
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: (event) => {
                const dy = event.angleDelta.y !== 0 ? event.angleDelta.y : event.pixelDelta.y
                if (dy === 0) return
                win._scrollAccum += dy
                scrollReset.restart()
                if (Math.abs(win._scrollAccum) >= 60) {
                    const delta = win._scrollAccum > 0 ? -1 : 1
                    win._scrollAccum = 0
                    win.workspaceStepped(delta)
                    win.kickAutoHide()
                }
            }
        }

        Item {
            id: focusScope
            anchors.fill: parent
            focus: win.open

            Keys.onEscapePressed: win.closeRequested()
            Keys.onReturnPressed: win.closeRequested()
            Keys.onEnterPressed: win.closeRequested()
            Keys.onLeftPressed:  { win.workspaceStepped(-1); win.kickAutoHide() }
            Keys.onUpPressed:    { win.workspaceStepped(-1); win.kickAutoHide() }
            Keys.onRightPressed: { win.workspaceStepped(1); win.kickAutoHide() }
            Keys.onDownPressed:  { win.workspaceStepped(1); win.kickAutoHide() }
            Keys.onPressed: (event) => {
                if (event.key >= Qt.Key_1 && event.key <= Qt.Key_9) {
                    win.switchWorkspace(event.key - Qt.Key_0)
                    win.closeRequested()
                    event.accepted = true
                }
            }
            Keys.onReleased: (event) => {
                if (event.key === Qt.Key_Super_L
                        || event.key === Qt.Key_Super_R
                        || event.key === Qt.Key_Meta) {
                    win.closeRequested()
                    event.accepted = true
                }
            }
        }

        // Only 3 cards visible at a time: prev (-1), active (0), next (+1)
        Repeater {
            model: win.workspacesList
            delegate: Rectangle {
                id: wsCard
                required property var modelData
                required property int index

                readonly property int wsId: win.wsIdOf(modelData)
                readonly property int delta: index - win.activeIndex
                readonly property int absDelta: Math.abs(delta)
                readonly property bool isFocused: delta === 0
                readonly property var wins: win.windowsInWorkspace(wsId)
                readonly property var bounds: win.monitorBoundsFor(modelData)

                readonly property real targetX: (stage.width - win.cardW) / 2
                    + (delta === 0 ? 0 : (delta < 0 ? Math.max(-1.4, delta) * win.sideOffset : Math.min(1.4, delta) * win.sideOffset))

                x: targetX
                y: (stage.height - win.cardH) / 2
                width: win.cardW
                height: win.cardH
                radius: 18
                transformOrigin: Item.Center
                z: wsMa.containsMouse ? 35 : (absDelta === 0 ? 30 : (absDelta === 1 ? 15 : 1))
                scale: absDelta === 0 ? 1.0 : (absDelta === 1 ? 0.84 : 0.72)
                opacity: absDelta === 0 ? 1.0 : (absDelta === 1 ? 0.82 : 0.0)
                visible: opacity > 0.01
                enabled: absDelta <= 1

                C.LiquidBounce {
                    id: wsBounce
                    hovered: wsMa.containsMouse
                    pressed: wsMa.pressed
                    hoverScale: 1.028
                    pressScaleX: 0.99
                    pressScaleY: 0.96
                    impulse: 0.016
                    maxPull: 1.4
                    springX: 3.3
                    springY: 2.7
                    dampingX: 0.35
                    dampingY: 0.33
                }
                transform: [wsBounce.scaleTransform, wsBounce.translateTransform]

                Behavior on x { enabled: stage.stageOpacity > 0.01; NumberAnimation { duration: Theme.dur(160); easing.type: Easing.OutCubic } }
                Behavior on scale { SpringAnimation { spring: Theme.springInteractive.spring; damping: Theme.springInteractive.damping } }
                Behavior on opacity { NumberAnimation { duration: Theme.dur(130); easing.type: Easing.OutCubic } }
                Behavior on border.color { ColorAnimation { duration: Theme.dur(110) } }

                color: {
                    const g = Pal.Palette.glass
                    const a = Pal.Palette.liquidGlass
                        ? (isFocused ? Math.min(1.0, g.a + 0.05) : g.a)
                        : (isFocused ? Math.min(1.0, g.a + 0.14) : Math.min(1.0, g.a + 0.06))
                    return Qt.rgba(g.r, g.g, g.b, a)
                }
                border.width: isFocused ? 2 : (Pal.Palette.liquidGlass ? 0 : 1)
                border.color: isFocused
                              ? Pal.Palette.accent
                              : (wsMa.containsMouse ? Pal.Palette.glassEdge : Pal.Palette.cardEdge)
                C.GlassHighlight { radius: parent.radius; active: Pal.Palette.liquidGlass; ink: Pal.Palette.ink }

                MouseArea {
                    id: wsMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        win.workspacePicked()
                        win.switchWorkspace(wsCard.wsId)
                        win.closeRequested()
                    }
                }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 9
                    spacing: 7

                    // Mini desktop preview
                    Rectangle {
                        id: previewBox
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: 11
                        clip: true
                        color: Qt.rgba(0, 0, 0, Pal.Palette.liquidGlass ? 0.28 : 0.34)
                        border.color: Pal.Palette.surfaceEdge
                        border.width: 1

                        Column {
                            anchors.centerIn: parent
                            spacing: 3
                            visible: wsCard.wins.length === 0
                            C.Icon {
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: 16; height: 16
                                kind: "display"
                                tint: Pal.Palette.muted
                                opacity: 0.45
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: "Empty"
                                color: Pal.Palette.muted
                                opacity: 0.6
                                font.pixelSize: Theme.fs(9)
                            }
                        }

                        Repeater {
                            model: wsCard.wins
                            delegate: Rectangle {
                                id: winTile
                                required property var modelData
                                readonly property var ipc: modelData.lastIpcObject || ({})
                                readonly property string winClass: ipc.class ? String(ipc.class) : ""
                                readonly property string winTitle: ipc.title ? String(ipc.title) : winClass
                                readonly property string winAddr: ipc.address ? String(ipc.address) : ""
                                readonly property bool winFocused: ipc.focusHistoryID === 0

                                readonly property real rawX: (ipc.at && ipc.at.length >= 2) ? Number(ipc.at[0]) : wsCard.bounds.x
                                readonly property real rawY: (ipc.at && ipc.at.length >= 2) ? Number(ipc.at[1]) : wsCard.bounds.y
                                readonly property real rawW: (ipc.size && ipc.size.length >= 2) ? Number(ipc.size[0]) : wsCard.bounds.w
                                readonly property real rawH: (ipc.size && ipc.size.length >= 2) ? Number(ipc.size[1]) : wsCard.bounds.h

                                readonly property real nx: Math.max(0, Math.min(0.92, (rawX - wsCard.bounds.x) / wsCard.bounds.w))
                                readonly property real ny: Math.max(0, Math.min(0.92, (rawY - wsCard.bounds.y) / wsCard.bounds.h))
                                readonly property real nw: Math.max(0.08, Math.min(1 - nx, rawW / wsCard.bounds.w))
                                readonly property real nh: Math.max(0.10, Math.min(1 - ny, rawH / wsCard.bounds.h))

                                x: Math.round(nx * previewBox.width) + 2
                                y: Math.round(ny * previewBox.height) + 2
                                width: Math.max(18, Math.round(nw * previewBox.width) - 4)
                                height: Math.max(16, Math.round(nh * previewBox.height) - 4)
                                radius: 5
                                color: winMa.containsMouse
                                       ? Qt.rgba(Pal.Palette.ink.r, Pal.Palette.ink.g, Pal.Palette.ink.b, 0.22)
                                       : (winFocused
                                          ? Qt.rgba(Pal.Palette.accent.r, Pal.Palette.accent.g, Pal.Palette.accent.b, 0.24)
                                          : Qt.rgba(Pal.Palette.ink.r, Pal.Palette.ink.g, Pal.Palette.ink.b, 0.12))
                                border.width: 1
                                border.color: winFocused ? Pal.Palette.accent : Pal.Palette.surfaceEdge

                                Column {
                                    anchors.centerIn: parent
                                    spacing: 2
                                    width: parent.width - 6

                                    Image {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        width: Math.min(20, Math.max(11, Math.min(winTile.width, winTile.height) * 0.42))
                                        height: width
                                        source: win.appIconFor(winTile.winClass)
                                        sourceSize.width: 48
                                        sourceSize.height: 48
                                        fillMode: Image.PreserveAspectFit
                                        asynchronous: true
                                        smooth: true
                                    }

                                    Text {
                                        visible: winTile.width >= 54 && winTile.height >= 36
                                        width: parent.width
                                        horizontalAlignment: Text.AlignHCenter
                                        text: winTile.winClass !== "" ? winTile.winClass : winTile.winTitle
                                        color: Pal.Palette.text
                                        font.pixelSize: Theme.fs(8.5)
                                        elide: Text.ElideRight
                                    }
                                }

                                MouseArea {
                                    id: winMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: (mouse) => {
                                        if (mouse.button === Qt.MiddleButton) {
                                            win.closeWindow(winTile.winAddr)
                                        } else {
                                            win.focusWindow(winTile.winAddr)
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Compact Card Footer
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Rectangle {
                            implicitWidth: Math.max(20, wsNumTxt.implicitWidth + 10)
                            implicitHeight: 18
                            radius: 9
                            color: wsCard.isFocused ? Pal.Palette.accent : Pal.Palette.controlFill
                            border.color: wsCard.isFocused ? Pal.Palette.accent : Pal.Palette.controlEdge
                            border.width: 1
                            Text {
                                id: wsNumTxt
                                anchors.centerIn: parent
                                text: String(wsCard.wsId)
                                color: wsCard.isFocused ? "#111827" : Pal.Palette.text
                                font.pixelSize: Theme.fs(9.5)
                                font.weight: Font.Bold
                                font.family: Pal.Palette.fontFamily
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            text: {
                                const n = wsCard.modelData.name ? String(wsCard.modelData.name) : ""
                                if (n !== "" && n !== String(wsCard.wsId)) return n
                                return wsCard.isFocused ? "Active" : "Workspace " + wsCard.wsId
                            }
                            color: wsCard.isFocused ? Pal.Palette.text : Pal.Palette.textSecondary
                            font.pixelSize: Theme.fs(10.5)
                            font.weight: wsCard.isFocused ? Font.DemiBold : Font.Normal
                            elide: Text.ElideRight
                        }

                        Text {
                            text: String(wsCard.wins.length)
                            color: Pal.Palette.muted
                            font.pixelSize: Theme.fs(9.5)
                            font.family: Pal.Palette.fontFamily
                        }
                    }
                }
            }
        }

        // "+ New Workspace" card peeks behind on the right of the last workspace.
        Rectangle {
            readonly property int delta: win.workspacesList.length - win.activeIndex
            readonly property int absDelta: Math.abs(delta)

            x: (stage.width - win.cardW) / 2 + Math.min(1.4, delta) * win.sideOffset
            y: (stage.height - win.cardH) / 2
            width: win.cardW
            height: win.cardH
            radius: 18
            transformOrigin: Item.Center
            z: addWsMa.containsMouse ? 35 : (absDelta === 1 ? 15 : 1)
            scale: absDelta === 1 ? 0.84 : 0.72
            opacity: delta === 1 ? 0.82 : 0.0
            visible: opacity > 0.01
            enabled: delta === 1

            C.LiquidBounce {
                id: addWsBounce
                hovered: addWsMa.containsMouse
                pressed: addWsMa.pressed
                hoverScale: 1.028
                pressScaleX: 0.99
                pressScaleY: 0.96
                impulse: 0.016
                maxPull: 1.4
                springX: 3.3
                springY: 2.7
                dampingX: 0.35
                dampingY: 0.33
            }
            transform: [addWsBounce.scaleTransform, addWsBounce.translateTransform]

            Behavior on x { enabled: stage.stageOpacity > 0.01; NumberAnimation { duration: Theme.dur(160); easing.type: Easing.OutCubic } }
            Behavior on scale { SpringAnimation { spring: Theme.springInteractive.spring; damping: Theme.springInteractive.damping } }
            Behavior on opacity { NumberAnimation { duration: Theme.dur(130); easing.type: Easing.OutCubic } }
            Behavior on border.color { ColorAnimation { duration: Theme.dur(110) } }

            color: {
                const g = Pal.Palette.glass
                return Qt.rgba(g.r, g.g, g.b, Math.min(1.0, g.a + 0.06))
            }
            border.width: Pal.Palette.liquidGlass ? 0 : 1
            border.color: addWsMa.containsMouse ? Pal.Palette.accent : Pal.Palette.cardEdge
            C.GlassHighlight { radius: parent.radius; active: Pal.Palette.liquidGlass; ink: Pal.Palette.ink }

            Column {
                anchors.centerIn: parent
                spacing: 8
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 32; height: 32; radius: 16
                    color: Pal.Palette.controlFill
                    border.color: addWsMa.containsMouse ? Pal.Palette.accent : Pal.Palette.controlEdge
                    border.width: 1
                    C.Icon {
                        anchors.centerIn: parent
                        width: 15; height: 15
                        kind: "plus"
                        tint: addWsMa.containsMouse ? Pal.Palette.accent : Pal.Palette.muted
                    }
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "New Workspace"
                    color: addWsMa.containsMouse ? Pal.Palette.text : Pal.Palette.muted
                    font.pixelSize: Theme.fs(10.5)
                    font.weight: Font.Medium
                }
            }

            MouseArea {
                id: addWsMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    win.workspacePicked()
                    win.addWorkspace()
                    win.closeRequested()
                }
            }
        }
    }
}
