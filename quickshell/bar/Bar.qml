// Levish — Unified continuous horizontal top bar.
// One full-width bar spanning the screen with 5 distinct logical zones and live reactivity.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.SystemTray
import "../common" as C
import "../common/Theme.js" as Theme
import "." as B
import "../common" as Pal
import "../island" as I
import "../hypr/HyprCompat.js" as HyprCompat

PanelWindow {
    id: bar
    required property var store
    required property var themeStore

    // Clicking the performance island toggles its panel (hover only highlights it).
    signal perfClicked()
    signal statusClicked()
    signal powerClicked()
    signal settingsClicked()
    signal islandClicked()
    signal backgroundClicked()
    signal workspaceAction()
    // A tray app was clicked and has a menu: shell.qml opens the styled menu under the icon.
    signal trayMenuRequested(var item, real x)

    property bool perfOpen: false
    property bool statusOpen: false
    property real perfAnchorPull: 0.0
    property real statusAnchorPull: 0.0
    readonly property bool _motionOn: !(bar.themeStore && bar.themeStore.reducedMotion)
    onPerfOpenChanged: {
        if (_motionOn) perfPulse.restart()
        else perfAnchorPull = 0.0
    }
    onStatusOpenChanged: {
        if (_motionOn) statusPulse.restart()
        else statusAnchorPull = 0.0
    }
    SequentialAnimation {
        id: perfPulse
        NumberAnimation { target: bar; property: "perfAnchorPull"; to: 1.0; duration: 95; easing.type: Easing.OutCubic }
        NumberAnimation { target: bar; property: "perfAnchorPull"; to: 0.0; duration: 310; easing.type: Easing.OutBack; easing.overshoot: 1.35 }
    }
    SequentialAnimation {
        id: statusPulse
        NumberAnimation { target: bar; property: "statusAnchorPull"; to: 1.0; duration: 95; easing.type: Easing.OutCubic }
        NumberAnimation { target: bar; property: "statusAnchorPull"; to: 0.0; duration: 310; easing.type: Easing.OutBack; easing.overshoot: 1.35 }
    }
    property bool powerOpen: false
    property bool settingsOpen: false
    property bool islandOpen: false
    property bool notifOpen: false     // primary bar only: a notification drop-down is showing under the island
    property int pendingDeleteWs: -1
    property var dragService: null
    property var islandState: null
    readonly property bool islandEnabled: bar.themeStore ? bar.themeStore.islandEnabled : true

    Component.onCompleted: if (bar.dragService) bar.dragService.registerBar(bar)
    Component.onDestruction: if (bar.dragService) bar.dragService.unregisterBar(bar)
    onDragServiceChanged: if (bar.dragService) bar.dragService.registerBar(bar)

    // Placement from Settings. Gap is the distance from the chosen edge, side margin from the left and right.
    readonly property bool atBottom: bar.themeStore ? bar.themeStore.barPosition === "bottom" : false
    readonly property int gapPx: bar.themeStore ? bar.themeStore.barGap : 0
    anchors { top: !atBottom; bottom: atBottom; left: true; right: true }
    margins { top: atBottom ? 0 : gapPx; bottom: atBottom ? gapPx : 0
              left: bar.themeStore ? bar.themeStore.barSideMargin : 0; right: bar.themeStore ? bar.themeStore.barSideMargin : 0 }
    // Unified: the bar is 4 px taller than its content. Islands: the window is exactly the island
    // height, so no empty strip sits under the islands and the panels can start right below them.
    readonly property int contentHeight: bar.themeStore && bar.themeStore.barHeight ? bar.themeStore.barHeight : Theme.barHeight
    // Height of each island or zone. Same in both modes: the islands are the window in islands mode, and
    // sit 4 px inside it in unified mode.
    readonly property int zoneH: contentHeight - 4
    implicitHeight: islands ? contentHeight - 4 : contentHeight + 4
    color: "transparent"
    exclusiveZone: bar.implicitHeight + bar.gapPx
    WlrLayershell.namespace: "levish-bar"
    WlrLayershell.layer: WlrLayer.Top

    Timer {
        id: cancelDeleteTimer
        interval: 4000
        onTriggered: bar.pendingDeleteWs = -1
    }

    Process { id: wsProc }
    Process { id: delProc }

    function switchWorkspace(wid) {
        bar.workspaceAction()
        bar.pendingDeleteWs = -1
        wsProc.running = false
        wsProc.command = ["hyprctl", "dispatch", HyprCompat.dispatchFocusWorkspace(wid)]
        wsProc.running = true
    }

    function addWorkspace() {
        bar.pendingDeleteWs = -1
        let maxId = 0
        const list = Hyprland.workspaces.values !== undefined ? Hyprland.workspaces.values : Hyprland.workspaces
        for (let i = 0; i < list.length; i++) {
            const wid = Number(list[i].id)
            if (wid > maxId) maxId = wid
        }
        const nextId = maxId > 0 ? (maxId + 1) : 1
        switchWorkspace(nextId)
    }

    function deleteWorkspace(wid) {
        let targetWs = 1
        const list = Hyprland.workspaces.values !== undefined ? Hyprland.workspaces.values : Hyprland.workspaces
        for (let i = 0; i < list.length; i++) {
            const id = Number(list[i].id)
            if (id !== wid) { targetWs = id; break }
        }
        delProc.running = false
        delProc.command = ["hyprctl", "dispatch", "movetoworkspacesilent", targetWs + ",workspace:" + wid]
        delProc.running = true
        bar.pendingDeleteWs = -1
    }

    function _monitorBounds() {
        const mon = bar.screen ? Hyprland.monitorFor(bar.screen) : null
        const ipc = mon && mon.lastIpcObject ? mon.lastIpcObject : null
        const sc = (ipc && ipc.scale > 0) ? ipc.scale : (mon && mon.scale > 0 ? mon.scale : 1)
        const rotated = ipc && (ipc.transform === 1 || ipc.transform === 3 || ipc.transform === 5 || ipc.transform === 7)
        const w = (ipc && ipc.width > 0) ? ((rotated ? ipc.height : ipc.width) / sc) : (bar.screen ? bar.screen.width : 1920)
        const h = (ipc && ipc.height > 0) ? ((rotated ? ipc.width : ipc.height) / sc) : (bar.screen ? bar.screen.height : 1080)
        const x = (ipc && ipc.x !== undefined) ? ipc.x : (mon ? mon.x : (bar.screen ? bar.screen.x : 0))
        const y = (ipc && ipc.y !== undefined) ? ipc.y : (mon ? mon.y : (bar.screen ? bar.screen.y : 0))
        return { x: x, y: y, w: Math.max(1, w), h: Math.max(1, h) }
    }

    function barOrigin() {
        const mb = _monitorBounds()
        const sideMargin = bar.themeStore ? bar.themeStore.barSideMargin : 0
        const wx = mb.x + sideMargin
        const wy = bar.atBottom ? (mb.y + mb.h - bar.height - bar.gapPx) : (mb.y + bar.gapPx)
        return { x: wx, y: wy }
    }

    function localPosFromGlobal(gx, gy) {
        const o = barOrigin()
        return { x: gx - o.x, y: gy - o.y }
    }

    function hitTestWorkspace(gx, gy) {
        if (!bar.visible || !workspaceZone.visible) return null
        const o = barOrigin()
        const lx = gx - o.x
        const ly = gy - o.y
        if (lx < 0 || lx > bar.width || ly < -14 || ly > bar.height + 14) return null

        for (let i = 0; i < workspaceRepeater.count; i++) {
            const item = workspaceRepeater.itemAt(i)
            if (!item || !item.visible || !item.modelData) continue
            const p = item.mapToItem(null, 0, 0)
            if (lx >= p.x - 4 && lx <= p.x + item.width + 4) {
                return { bar: bar, type: "workspace", id: Number(item.modelData.id) }
            }
        }

        const ap = addWsBtn.mapToItem(null, 0, 0)
        if (addWsBtn.visible && lx >= ap.x - 4 && lx <= ap.x + addWsBtn.width + 4) {
            return { bar: bar, type: "new", id: -1 }
        }
        return null
    }

    // Coordinates for dropdown panels to anchor cleanly (reactive to RowLayout/Row geometry).
    readonly property real _sideMargin: bar.themeStore ? bar.themeStore.barSideMargin : 0
    readonly property real perfLeft: {
        const x = _sideMargin + rowL.x + perfZone.x
        return (perfZone.visible && x > 0) ? x : 14
    }
    readonly property real perfWidth: perfZone.width > 0 ? perfZone.width : 200

    readonly property real statusRight: {
        const r = _sideMargin + bar.width - (rowL.x + rightGroup.x + statusZone.x + statusZone.width)
        return (statusZone.visible && r > 0 && r < bar.width - 400) ? r : 14
    }
    readonly property real statusWidth: statusZone.width > 0 ? statusZone.width : 160

    readonly property real powerRight: {
        const r = _sideMargin + bar.width - (rowL.x + rightGroup.x + powerBtn.x + powerBtn.width)
        return (r > 0 && r < bar.width - 100) ? r : 14
    }
    readonly property real powerWidth: powerBtn.width > 0 ? powerBtn.width : 28
    readonly property real islandWidth: islandPill.width > 0 ? islandPill.width : 200

    // Input region. Unified: the whole bar. Islands: only the capsules, so the gaps let clicks through.
    mask: bar.islands ? islandMask : barMask
    Region {
        id: barMask
        item: barBackground
    }
    Region {
        id: islandMask
        Region { item: capPerf }
        Region { item: capWork }
        Region { item: bar.islandEnabled ? islandPill : capTitle }
        Region { item: capClock }
        Region { item: capStatus }
        Region { item: capTray }
        // The settings and power buttons are not in a capsule, so they must be in the input region too.
        Region { item: settingsBtn }
        Region { item: powerBtn }
    }

    // ── Presentation mode ──────────────────────────────────────────
    // "unified": one continuous glass bar. "islands": each zone is its own floating capsule, and
    // clicks pass between them. Both modes use the same zones, widgets and popups.
    readonly property bool islands: bar.themeStore ? bar.themeStore.barMode === "islands" : false
    readonly property int islandRadius: bar.themeStore ? bar.themeStore.islandRadius : 16
    readonly property int islandGap: bar.themeStore ? bar.themeStore.islandGap : 20
    // Breathing room inside each island, on each side of its contents.
    readonly property int islandPad: bar.themeStore ? bar.themeStore.islandPadding : 10

    // ── Continuous unified bar surface ─────────────────────────────
    Rectangle {
        id: barBackground
        anchors.fill: parent
        radius: bar.islands ? 0 : (bar.themeStore ? bar.themeStore.barRadius : 0)
        // Outline is drawn via barOutline Canvas so open panels morph the border seamlessly around them.
        border.width: 0

        // The bar's own fill colour, full alpha. Only the top edge of the screen is a real physical
        // boundary; the bottom edge borders whatever content sits below (desktop or a window), which
        // is visually "something entirely different" — so the fill dissolves into a soft morph band
        // there instead of cutting off hard, and the gradient takes over from flat `color` entirely.
        readonly property color fillBase: bar.islands ? Qt.rgba(0, 0, 0, 0) : (bar.themeStore ? bar.themeStore.glassColor : Pal.Palette.glass)
        gradient: Gradient {
            GradientStop { position: 0.0; color: barBackground.fillBase; Behavior on color { ColorAnimation { duration: Theme.dur(180) } } }
            GradientStop { position: 0.74; color: barBackground.fillBase; Behavior on color { ColorAnimation { duration: Theme.dur(180) } } }
            GradientStop { position: 1.0; color: Qt.rgba(barBackground.fillBase.r, barBackground.fillBase.g, barBackground.fillBase.b, 0.0); Behavior on color { ColorAnimation { duration: Theme.dur(180) } } }
        }

        // Morph bridge inside the unified bar directly above open panels: blends the bar's
        // wallpaper-backed glass seamlessly into DropShape's morphColor so the seam never jumps.
        Canvas {
            id: barMorphBridge
            anchors.fill: parent
            z: 1
            visible: !bar.islands && (barOutline.islandGapFrac > 0.01 || barOutline.perfGapFrac > 0.01 || barOutline.statusGapFrac > 0.01 || barOutline.notifGapFrac > 0.01)
            readonly property color morphCol: Pal.Palette.glassMorph

            onVisibleChanged: requestPaint()
            onMorphColChanged: requestPaint()
            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()
            Connections {
                target: barOutline
                function onIslandGapFracChanged() { barMorphBridge.requestPaint() }
                function onPerfGapFracChanged() { barMorphBridge.requestPaint() }
                function onStatusGapFracChanged() { barMorphBridge.requestPaint() }
                function onNotifGapFracChanged() { barMorphBridge.requestPaint() }
            }

            onPaint: {
                const ctx = getContext("2d")
                ctx.reset()
                if (!visible || width <= 2 || height <= 2) return
                const W = width, H = height
                const F = Theme.fillet
                const gaps = []
                if (barOutline.islandGapFrac > 0.01) {
                    const half = (220 + F) * barOutline.islandGapFrac
                    gaps.push([W / 2 - half, W / 2 + half])
                }
                if (barOutline.notifGapFrac > 0.01) {
                    const halfN = (400 + F) * barOutline.notifGapFrac
                    gaps.push([W / 2 - halfN, W / 2 + halfN])
                }
                if (barOutline.perfGapFrac > 0.01) {
                    const l = bar.perfLeft - bar._sideMargin - F
                    const r = l + 760 + 2 * F
                    const c = (l + r) / 2
                    const half = ((r - l) / 2) * barOutline.perfGapFrac
                    gaps.push([c - half, c + half])
                }
                if (barOutline.statusGapFrac > 0.01) {
                    const rm = Math.max(12, Math.min(300, bar.statusRight > 0 ? (bar.statusRight - F) : 12)) - bar._sideMargin
                    const r = W - rm
                    const l = r - 420 - 2 * F
                    const c = (l + r) / 2
                    const half = ((r - l) / 2) * barOutline.statusGapFrac
                    gaps.push([c - half, c + half])
                }

                const cR = Math.round(morphCol.r * 255)
                const cG = Math.round(morphCol.g * 255)
                const cB = Math.round(morphCol.b * 255)
                const cA = morphCol.a
                // Compensate for barBackground's bottom fade (0.74..1.0) over open panels so the
                // bar's bottom edge holds the exact same glass colour as the panel's top edge.
                const vGrad = bar.atBottom
                    ? ctx.createLinearGradient(0, H * 0.26, 0, 0)
                    : ctx.createLinearGradient(0, H * 0.74, 0, H)
                vGrad.addColorStop(0.0, "rgba(" + cR + "," + cG + "," + cB + ",0.0)")
                vGrad.addColorStop(1.0, "rgba(" + cR + "," + cG + "," + cB + "," + cA.toFixed(4) + ")")

                for (let i = 0; i < gaps.length; i++) {
                    const gx0 = Math.max(0, gaps[i][0])
                    const gx1 = Math.min(W, gaps[i][1])
                    const gw = gx1 - gx0
                    if (gw <= 2) continue

                    // Draw vertical morph gradient, then feather left/right shoulders smoothly
                    const hF = Math.min(F * 1.4, gw * 0.25)
                    ctx.save()
                    ctx.beginPath()
                    ctx.rect(gx0, 0, gw, H)
                    ctx.clip()

                    ctx.globalCompositeOperation = "source-over"
                    ctx.fillStyle = vGrad
                    ctx.fillRect(gx0, 0, gw, H)

                    ctx.globalCompositeOperation = "destination-out"
                    const lMask = ctx.createLinearGradient(gx0, 0, gx0 + hF, 0)
                    lMask.addColorStop(0.0, "rgba(0,0,0,1.0)")
                    lMask.addColorStop(1.0, "rgba(0,0,0,0.0)")
                    ctx.fillStyle = lMask
                    ctx.fillRect(gx0, 0, hF, H)

                    const rMask = ctx.createLinearGradient(gx1 - hF, 0, gx1, 0)
                    rMask.addColorStop(0.0, "rgba(0,0,0,0.0)")
                    rMask.addColorStop(1.0, "rgba(0,0,0,1.0)")
                    ctx.fillStyle = rMask
                    ctx.fillRect(gx1 - hF, 0, hF, H)
                    ctx.restore()
                }
            }
        }

        Canvas {
            id: barOutline
            anchors.fill: parent
            z: 20
            readonly property bool enabledOutline: !bar.islands && (Pal.Palette.liquidGlass || (bar.themeStore && bar.themeStore.barBorder > 0))
            visible: enabledOutline
            readonly property string strokeColor: Pal.Palette.liquidGlass
                ? String(Pal.Palette.glassEdge)
                : String(Qt.rgba(1, 1, 1, bar.themeStore ? bar.themeStore.barBorder : 0))
            readonly property real cornerR: barBackground.radius

            property real islandGapFrac: bar.islandOpen ? 1.0 : 0.0
            property real perfGapFrac: bar.perfOpen ? 1.0 : 0.0
            property real statusGapFrac: bar.statusOpen ? 1.0 : 0.0
            property real notifGapFrac: bar.notifOpen ? 1.0 : 0.0

            Behavior on islandGapFrac { NumberAnimation { duration: Theme.dur(140); easing.type: Easing.OutCubic } }
            Behavior on perfGapFrac { NumberAnimation { duration: Theme.dur(140); easing.type: Easing.OutCubic } }
            Behavior on statusGapFrac { NumberAnimation { duration: Theme.dur(140); easing.type: Easing.OutCubic } }
            Behavior on notifGapFrac { NumberAnimation { duration: Theme.dur(180); easing.type: Easing.OutCubic } }

            onEnabledOutlineChanged: requestPaint()
            onStrokeColorChanged: requestPaint()
            onCornerRChanged: requestPaint()
            onIslandGapFracChanged: requestPaint()
            onPerfGapFracChanged: requestPaint()
            onStatusGapFracChanged: requestPaint()
            onNotifGapFracChanged: requestPaint()
            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()

            onPaint: {
                const ctx = getContext("2d")
                ctx.reset()
                if (!enabledOutline || width <= 2 || height <= 2) return
                const W = width, H = height
                const R = Math.max(0, Math.min(cornerR, W / 2 - 1, H / 2 - 1))
                const F = Theme.fillet

                // Collect active gaps along the panel-joining edge
                const gaps = []
                if (islandGapFrac > 0.01) {
                    const half = (220 + F) * islandGapFrac
                    gaps.push([W / 2 - half, W / 2 + half])
                }
                // Notification drop-down: the gap is exactly the card's outer width, so the line flows into its fillets.
                if (notifGapFrac > 0.01) {
                    const halfN = (400 + F) * notifGapFrac
                    gaps.push([W / 2 - halfN, W / 2 + halfN])
                }
                if (perfGapFrac > 0.01) {
                    const l = bar.perfLeft - bar._sideMargin - F
                    const r = l + 760 + 2 * F
                    const c = (l + r) / 2
                    const half = ((r - l) / 2) * perfGapFrac
                    gaps.push([c - half, c + half])
                }
                if (statusGapFrac > 0.01) {
                    const rm = Math.max(12, Math.min(300, bar.statusRight > 0 ? (bar.statusRight - F) : 12)) - bar._sideMargin
                    const r = W - rm
                    const l = r - 420 - 2 * F
                    const c = (l + r) / 2
                    const half = ((r - l) / 2) * statusGapFrac
                    gaps.push([c - half, c + half])
                }

                // Subtract sorted gaps from [R, W - R]
                gaps.sort((a, b) => a[0] - b[0])
                const segs = []
                let cur = R
                const endX = W - R
                for (let i = 0; i < gaps.length; i++) {
                    const g0 = Math.max(R, gaps[i][0])
                    const g1 = Math.min(endX, gaps[i][1])
                    if (g0 > cur) segs.push([cur, g0])
                    if (g1 > cur) cur = g1
                }
                if (cur < endX) segs.push([cur, endX])

                ctx.strokeStyle = strokeColor
                ctx.lineWidth = 1

                const panelY = bar.atBottom ? 0.5 : (H - 0.5)
                const outerY = bar.atBottom ? (H - 0.5) : 0.5

                // Continuous outer edge + sides + corners
                ctx.beginPath()
                if (!bar.atBottom) {
                    ctx.moveTo(R, H - 0.5)
                    ctx.arcTo(0.5, H - 0.5, 0.5, H - R, R)
                    ctx.lineTo(0.5, R)
                    ctx.arcTo(0.5, 0.5, R, 0.5, R)
                    ctx.lineTo(W - R, 0.5)
                    ctx.arcTo(W - 0.5, 0.5, W - 0.5, R, R)
                    ctx.lineTo(W - 0.5, H - R)
                    ctx.arcTo(W - 0.5, H - 0.5, W - R, H - 0.5, R)
                } else {
                    ctx.moveTo(R, 0.5)
                    ctx.arcTo(0.5, 0.5, 0.5, R, R)
                    ctx.lineTo(0.5, H - R)
                    ctx.arcTo(0.5, H - 0.5, R, H - 0.5, R)
                    ctx.lineTo(W - R, H - 0.5)
                    ctx.arcTo(W - 0.5, H - 0.5, W - 0.5, H - R, R)
                    ctx.lineTo(W - 0.5, R)
                    ctx.arcTo(W - 0.5, 0.5, W - R, 0.5, R)
                }
                ctx.stroke()

                // Segmented panel-facing edge (parted cleanly wherever a panel is open)
                for (let s = 0; s < segs.length; s++) {
                    if (segs[s][1] - segs[s][0] <= 0.5) continue
                    ctx.beginPath()
                    ctx.moveTo(segs[s][0], panelY)
                    ctx.lineTo(segs[s][1], panelY)
                    ctx.stroke()
                }
            }
        }

        // Cancel workspace delete mode and dismiss open panels if clicked elsewhere on the bar
        MouseArea {
            anchors.fill: parent
            z: -1
            onPressed: {
                bar.pendingDeleteWs = -1
                bar.backgroundClicked()
            }
        }

        // ── Island capsules (drawn only in islands mode) ───────────────
        // Each capsule takes the geometry of the zone it backs, so layout changes follow. Zero size
        // when hidden, so its input region disappears with it.
        readonly property color capsuleEdge: Pal.Palette.liquidGlass
            ? Pal.Palette.glassEdge
            : Qt.rgba(1, 1, 1, bar.themeStore ? bar.themeStore.barBorder : 0)
        // The shader rim is the edge in liquid glass mode; a flat border would double it up.
        readonly property int capsuleBorderW: Pal.Palette.liquidGlass ? 0 : ((bar.themeStore && bar.themeStore.barBorder > 0) ? 1 : 0)

        Rectangle {
            id: capPerf
            readonly property bool on: bar.islands && perfZone.visible
            x: rowL.x + perfZone.x - bar.islandPad; y: 4
            width: on ? perfZone.width + 2 * bar.islandPad : 0; height: on ? bar.zoneH : 0
            radius: bar.islandRadius; color: Pal.Palette.glass
            C.GlassHighlight { radius: bar.islandRadius; active: Pal.Palette.liquidGlass && bar.islands; ink: Pal.Palette.ink }
            border.width: barBackground.capsuleBorderW; border.color: barBackground.capsuleEdge
            transform: [
                Scale {
                    origin.x: capPerf.width / 2
                    origin.y: bar.atBottom ? 0 : capPerf.height
                    xScale: 1.0 + bar.perfAnchorPull * 0.025
                    yScale: 1.0 + bar.perfAnchorPull * 0.08
                },
                Translate {
                    y: (bar.atBottom ? -1 : 1) * bar.perfAnchorPull * 2.2
                }
            ]
        }
        Rectangle {
            id: capWork
            readonly property bool on: bar.islands && workspaceZone.visible
            x: rowL.x + workspaceZone.x - bar.islandPad; y: 4
            width: on ? workspaceZone.width + 2 * bar.islandPad : 0; height: on ? bar.zoneH : 0
            radius: bar.islandRadius; color: Pal.Palette.glass
            C.GlassHighlight { radius: bar.islandRadius; active: Pal.Palette.liquidGlass && bar.islands; ink: Pal.Palette.ink }
            border.width: barBackground.capsuleBorderW; border.color: barBackground.capsuleEdge
        }
        Rectangle {
            id: capTitle
            readonly property bool on: bar.islands && !bar.islandEnabled && titleZone.visible
            x: rowL.x + titleZone.x - bar.islandPad; y: 4
            width: on ? titleZone.width + 2 * bar.islandPad : 0; height: on ? bar.zoneH : 0
            radius: bar.islandRadius; color: Pal.Palette.glass
            C.GlassHighlight { radius: bar.islandRadius; active: Pal.Palette.liquidGlass && bar.islands; ink: Pal.Palette.ink }
            border.width: barBackground.capsuleBorderW; border.color: barBackground.capsuleEdge
        }
        Rectangle {
            id: capClock
            readonly property bool on: bar.islands && clockZone.visible
            x: rowL.x + clockZone.x - bar.islandPad; y: 4
            width: on ? clockZone.width + 2 * bar.islandPad : 0; height: on ? bar.zoneH : 0
            radius: bar.islandRadius; color: Pal.Palette.glass
            C.GlassHighlight { radius: bar.islandRadius; active: Pal.Palette.liquidGlass && bar.islands; ink: Pal.Palette.ink }
            border.width: barBackground.capsuleBorderW; border.color: barBackground.capsuleEdge
        }
        Rectangle {
            id: capStatus
            readonly property bool on: bar.islands && statusZone.visible
            x: rowL.x + rightGroup.x + statusZone.x - bar.islandPad; y: 4
            width: on ? statusZone.width + 2 * bar.islandPad : 0; height: on ? bar.zoneH : 0
            radius: bar.islandRadius; color: Pal.Palette.glass
            C.GlassHighlight { radius: bar.islandRadius; active: Pal.Palette.liquidGlass && bar.islands; ink: Pal.Palette.ink }
            border.width: barBackground.capsuleBorderW; border.color: barBackground.capsuleEdge
            transform: [
                Scale {
                    origin.x: capStatus.width / 2
                    origin.y: bar.atBottom ? 0 : capStatus.height
                    xScale: 1.0 + bar.statusAnchorPull * 0.025
                    yScale: 1.0 + bar.statusAnchorPull * 0.08
                },
                Translate {
                    y: (bar.atBottom ? -1 : 1) * bar.statusAnchorPull * 2.2
                }
            ]
        }
        Rectangle {
            id: capTray
            readonly property bool on: bar.islands && trayZone.visible
            x: rowL.x + rightGroup.x + trayZone.x - bar.islandPad; y: 4
            width: on ? trayZone.width + 2 * bar.islandPad : 0; height: on ? bar.zoneH : 0
            radius: bar.islandRadius; color: Pal.Palette.glass
            C.GlassHighlight { radius: bar.islandRadius; active: Pal.Palette.liquidGlass && bar.islands; ink: Pal.Palette.ink }
            border.width: barBackground.capsuleBorderW; border.color: barBackground.capsuleEdge
        }

        // ── Five-Zone Content Layout ────────────────────────────────
        RowLayout {
            id: rowL
            // Islands: the outer capsules reach the bar's edges, so the group is as wide as the bar.
            // Unified: the usual inset from the edges.
            anchors { fill: parent; leftMargin: bar.islands ? bar.islandPad : 16; rightMargin: bar.islands ? bar.islandPad : 16 }
            spacing: bar.islands ? bar.islandGap : 12

            // =========================================================
            // ZONE 1: LEFT — Performance Indicators
            // =========================================================
            Rectangle {
                id: perfZone
                visible: bar.themeStore ? bar.themeStore.showPerf : true
                implicitWidth: perfRow.childrenRect.width + 16
                implicitHeight: bar.zoneH
                radius: 8
                color: perfMA.containsMouse || bar.perfOpen ? Qt.rgba(Pal.Palette.ink.r, Pal.Palette.ink.g, Pal.Palette.ink.b, perfMA.pressed ? 0.05 : 0.03) : "transparent"
                border.color: (!Pal.Palette.liquidGlass && (perfMA.containsMouse || bar.perfOpen)) ? Qt.rgba(Pal.Palette.ink.r, Pal.Palette.ink.g, Pal.Palette.ink.b, 0.12) : "transparent"
                border.width: Pal.Palette.liquidGlass ? 0 : 1
                C.LiquidBounce {
                    id: perfBounce
                    hovered: perfMA.containsMouse
                    pressed: perfMA.pressed
                    hoverScale: 1.055
                    pressScaleX: 0.97
                    pressScaleY: 0.93
                    impulse: 0.035
                    maxPull: 1.6
                }
                Scale {
                    id: perfAnchorScale
                    origin.x: perfZone.width / 2
                    origin.y: bar.atBottom ? 0 : perfZone.height
                    xScale: 1.0 + bar.perfAnchorPull * 0.025
                    yScale: 1.0 + bar.perfAnchorPull * 0.08
                }
                Translate {
                    id: perfAnchorTranslate
                    y: (bar.atBottom ? -1 : 1) * bar.perfAnchorPull * 2.2
                }
                transform: [
                    perfBounce.scaleTransform,
                    perfBounce.translateTransform,
                    perfAnchorScale,
                    perfAnchorTranslate
                ]
                Behavior on color { ColorAnimation { duration: Theme.dur(150) } }
                Behavior on border.color { ColorAnimation { duration: Theme.dur(150) } }
                C.GlassHighlight { radius: 8; active: Pal.Palette.liquidGlass && (perfMA.containsMouse || bar.perfOpen); ink: Pal.Palette.ink; rimStrength: 0.65; sheenStrength: 0.7 }

                Row {
                    id: perfRow
                    x: 8
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 12

                    // CPU Indicator
                    Row {
                        spacing: 8
                        anchors.verticalCenter: parent.verticalCenter
                        C.Icon {
                            kind: "cpu"
                            hierarchical: true
                            tint: bar.themeStore ? bar.themeStore.accentColor : Theme.cpu
                            width: 17; height: 17
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Text {
                            text: Math.round(bar.store.metrics.cpu_percent) + "%"
                            color: Pal.Palette.text
                            font.pixelSize: Theme.fs(14)
                            font.family: Pal.Palette.fontFamily
                            font.weight: Font.DemiBold
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    // RAM Indicator
                    Row {
                        spacing: 8
                        anchors.verticalCenter: parent.verticalCenter
                        C.Icon {
                            kind: "ram"
                            hierarchical: true
                            tint: bar.themeStore ? bar.themeStore.accentColor : Theme.memory
                            width: 17; height: 17
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Text {
                            text: Math.round(bar.store.metrics.ram_percent) + "%"
                            color: Pal.Palette.text
                            font.pixelSize: Theme.fs(14)
                            font.family: Pal.Palette.fontFamily
                            font.weight: Font.DemiBold
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    // GPU Indicator (if available)
                    Row {
                        spacing: 8
                        visible: (bar.themeStore ? bar.themeStore.showGpu : true) && bar.store.metrics.gpu_percent !== null && bar.store.metrics.gpu_percent !== undefined
                        anchors.verticalCenter: parent.verticalCenter
                        C.Icon {
                            kind: "gpu"
                            hierarchical: true
                            tint: bar.themeStore ? bar.themeStore.accentColor : Theme.gpu
                            width: 17; height: 17
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Text {
                            text: Math.round(bar.store.metrics.gpu_percent || 0) + "%"
                            color: Pal.Palette.text
                            font.pixelSize: Theme.fs(14)
                            font.family: Pal.Palette.fontFamily
                            font.weight: Font.DemiBold
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    // CPU Temperature (if available)
                    Row {
                        spacing: 4
                        visible: (bar.themeStore ? bar.themeStore.showTemp : true) && bar.store.metrics.cpu_temp !== null && bar.store.metrics.cpu_temp !== undefined
                        anchors.verticalCenter: parent.verticalCenter
                        C.Icon {
                            kind: "thermo"
                            hierarchical: true
                            tint: Pal.Palette.muted
                            width: 16; height: 16
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Text {
                            text: Math.round(bar.store.metrics.cpu_temp || 0) + "°"
                            color: Pal.Palette.muted
                            font.pixelSize: Theme.fs(14)
                            font.family: Pal.Palette.fontFamily
                            font.weight: Font.Medium
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }
                }

                MouseArea {
                    id: perfMA
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: bar.perfClicked()
                }
            }

            // Divider between Left and Left-Center
            Rectangle {
                implicitWidth: 1; implicitHeight: 16
                color: Qt.rgba(Pal.Palette.ink.r, Pal.Palette.ink.g, Pal.Palette.ink.b, 0.094)
            }

            // =========================================================
            // ZONE 2: LEFT-CENTER — Workspaces (Bigger pills, switch, add +, right-click -> trash -> double click delete)
            // =========================================================
            Row {
                id: workspaceZone
                visible: bar.themeStore ? bar.themeStore.showWorkspaces : true
                spacing: 8
                Layout.alignment: Qt.AlignVCenter

                Repeater {
                    id: workspaceRepeater
                    model: Hyprland.workspaces
                    delegate: Item {
                        id: wsDot
                        required property var modelData
                        readonly property bool isPendingDelete: bar.pendingDeleteWs === modelData.id
                        readonly property bool isDragActive: bar.dragService !== null && bar.dragService.active
                        readonly property bool isDragTarget: isDragActive
                            && bar.dragService.hoveredBar === bar
                            && bar.dragService.hoveredType === "workspace"
                            && bar.dragService.hoveredWorkspaceId === Number(modelData.id)
                        readonly property int pillWidth: bar.themeStore ? bar.themeStore.workspaceFocusedWidth : 40
                        readonly property int pillHeight: bar.themeStore ? bar.themeStore.workspaceHeight : 14
                        readonly property int pillRadius: bar.themeStore ? bar.themeStore.workspaceRadius : 7
                        readonly property int hugeH: Math.max(24, bar.height - 2)
                        readonly property int hugeW: Math.max(Math.round(pillWidth * 2.5), 100)

                        width: isPendingDelete ? 22
                             : (isDragTarget ? hugeW
                             : (isDragActive ? Math.max(modelData.focused ? pillWidth + 8 : 26, 26)
                             : (modelData.focused ? pillWidth : pillHeight)))
                        height: isPendingDelete ? 22
                              : (isDragTarget ? hugeH
                              : (isDragActive ? Math.max(pillHeight + 6, 20) : pillHeight))
                        C.LiquidBounce {
                            id: wsBounce
                            hovered: wsMA.containsMouse || isDragTarget
                            pressed: wsMA.pressed
                            hoverScale: 1.14
                            pressScaleX: 0.94
                            pressScaleY: 0.86
                            impulse: 0.055
                            maxPull: 1.4
                        }
                        transform: [wsBounce.scaleTransform, wsBounce.translateTransform]
                        anchors.verticalCenter: parent.verticalCenter
                        Behavior on width { NumberAnimation { duration: Theme.dur(220); easing.type: Easing.OutBack } }
                        Behavior on height { NumberAnimation { duration: Theme.dur(180); easing.type: Easing.OutBack } }

                        // Standard workspace pill (see-through glowing orange when drag-targeted)
                        Rectangle {
                            anchors.fill: parent
                            visible: !isPendingDelete
                            radius: (isDragTarget || isDragActive) ? height / 2 : pillRadius
                            color: isDragTarget ? Qt.rgba(0.984, 0.573, 0.235, 0.36)
                                 : (modelData.focused ? (bar.themeStore ? bar.themeStore.accentColor : Pal.Palette.accent) : (modelData.active ? Qt.rgba(Pal.Palette.ink.r, Pal.Palette.ink.g, Pal.Palette.ink.b, 0.867) : Qt.rgba(Pal.Palette.ink.r, Pal.Palette.ink.g, Pal.Palette.ink.b, 0.267)))
                            border.color: isDragTarget ? "#fb923c"
                                        : (isDragActive ? Qt.rgba(0.984, 0.573, 0.235, 0.55)
                                        : (modelData.focused ? (bar.themeStore ? bar.themeStore.accentColor : Pal.Palette.accent) : Qt.rgba(Pal.Palette.ink.r, Pal.Palette.ink.g, Pal.Palette.ink.b, 0.133)))
                            border.width: isDragTarget ? 2 : 1
                            Behavior on color { ColorAnimation { duration: Theme.dur(150) } }
                            Behavior on border.color { ColorAnimation { duration: Theme.dur(150) } }

                            Text {
                                anchors.centerIn: parent
                                visible: !isPendingDelete && isDragActive
                                text: String(modelData.id)
                                color: isDragTarget ? "#ffffff" : (modelData.focused ? "#1c1511" : Pal.Palette.text)
                                font.pixelSize: isDragTarget ? Theme.fs(13) : Theme.fs(11)
                                font.family: Pal.Palette.fontFamily
                                font.weight: Font.Bold
                            }
                        }

                        // Trash replacement mode
                        Rectangle {
                            anchors.fill: parent
                            visible: isPendingDelete
                            radius: 6
                            color: "#33e94560"
                            border.color: "#e94560"
                            border.width: 1

                            C.Icon {
                                anchors.centerIn: parent
                                width: 14; height: 14
                                kind: "trash"
                                tint: "#f0708a"
                            }
                        }

                        MouseArea {
                            id: wsMA
                            anchors.fill: parent
                            anchors.margins: -4
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            acceptedButtons: Qt.LeftButton | Qt.RightButton

                            onClicked: mouse => {
                                if (mouse.button === Qt.RightButton) {
                                    bar.pendingDeleteWs = modelData.id
                                    cancelDeleteTimer.restart()
                                } else {
                                    if (!isPendingDelete) {
                                        bar.switchWorkspace(modelData.id)
                                    }
                                }
                            }

                            onDoubleClicked: mouse => {
                                if (isPendingDelete) {
                                    bar.deleteWorkspace(modelData.id)
                                } else {
                                    bar.switchWorkspace(modelData.id)
                                }
                            }
                        }
                    }
                }

                // Add Workspace (+) Button
                Rectangle {
                    id: addWsBtn
                    readonly property bool isDragActive: bar.dragService !== null && bar.dragService.active
                    readonly property bool isDragTarget: isDragActive
                        && bar.dragService.hoveredBar === bar
                        && bar.dragService.hoveredType === "new"
                    width: isDragTarget ? 58 : (isDragActive ? 24 : 20)
                    height: isDragTarget ? Math.max(24, bar.height - 2) : (isDragActive ? 24 : 20)
                    radius: height / 2
                    C.LiquidBounce {
                        id: addWsBounce
                        hovered: addMA.containsMouse || isDragTarget
                        pressed: addMA.pressed
                        hoverScale: 1.14
                        pressScaleX: 0.94
                        pressScaleY: 0.86
                        impulse: 0.055
                        maxPull: 1.4
                    }
                    transform: [addWsBounce.scaleTransform, addWsBounce.translateTransform]
                    anchors.verticalCenter: parent.verticalCenter
                    color: isDragTarget ? Qt.rgba(0.984, 0.573, 0.235, 0.36) : (addMA.containsMouse ? Qt.rgba(Pal.Palette.ink.r, Pal.Palette.ink.g, Pal.Palette.ink.b, addMA.pressed ? 0.07 : 0.05) : Qt.rgba(Pal.Palette.ink.r, Pal.Palette.ink.g, Pal.Palette.ink.b, 0.03))
                    border.color: isDragTarget ? "#fb923c" : (isDragActive ? Qt.rgba(0.984, 0.573, 0.235, 0.55) : (addMA.containsMouse ? (bar.themeStore ? bar.themeStore.accentColor : Pal.Palette.accent) : Qt.rgba(Pal.Palette.ink.r, Pal.Palette.ink.g, Pal.Palette.ink.b, 0.10)))
                    border.width: isDragTarget ? 2 : ((Pal.Palette.liquidGlass && !isDragActive && !addMA.containsMouse) ? 0 : 1)
                    Behavior on width { NumberAnimation { duration: Theme.dur(200); easing.type: Easing.OutBack } }
                    Behavior on height { NumberAnimation { duration: Theme.dur(180); easing.type: Easing.OutBack } }
                    Behavior on color { ColorAnimation { duration: Theme.dur(150) } }
                    Behavior on border.color { ColorAnimation { duration: Theme.dur(150) } }
                    C.GlassHighlight { radius: addWsBtn.radius; active: Pal.Palette.liquidGlass; ink: Pal.Palette.ink; rimStrength: 0.6; sheenStrength: 0.65 }

                    C.Icon {
                        anchors.centerIn: parent
                        width: addWsBtn.isDragTarget ? 14 : 11
                        height: addWsBtn.isDragTarget ? 14 : 11
                        kind: "plus"
                        tint: addWsBtn.isDragTarget ? "#ffffff" : (addMA.containsMouse ? (bar.themeStore ? bar.themeStore.accentColor : Pal.Palette.accent) : Pal.Palette.muted)
                    }

                    MouseArea {
                        id: addMA
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: bar.addWorkspace()
                    }
                }
            }

            Item { Layout.fillWidth: true }

            // Legacy Active Window Title (used verbatim when Config.islandEnabled is false)
            Item {
                id: titleZone
                Layout.alignment: Qt.AlignHCenter | Qt.AlignVCenter
                implicitWidth: legacyTitleRow.implicitWidth + 12
                implicitHeight: bar.zoneH
                visible: !bar.islandEnabled && (bar.themeStore ? bar.themeStore.showWindowTitle : true)
                opacity: legacyTitleMA.dragging ? 0.42 : 1.0
                Behavior on opacity { NumberAnimation { duration: Theme.dur(120) } }

                readonly property string activeAddress: {
                    const tl = Hyprland.activeToplevel
                    return (tl && tl.address && tl.address !== "") ? String(tl.address) : ""
                }
                readonly property bool hasWindow: activeAddress !== ""

                Row {
                    id: legacyTitleRow
                    anchors.centerIn: parent
                    spacing: 8

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 6; height: 6; radius: 3
                        color: Pal.Palette.accent
                    }

                    Text {
                        id: legacyTitleText
                        text: {
                            const title = bar.store.activeTitle ? bar.store.activeTitle.trim() : ""
                            if (title.length > 0) return title
                            const cls = bar.store.activeClass ? bar.store.activeClass.trim() : ""
                            if (cls.length > 0) return cls
                            return "Desktop"
                        }
                        color: Pal.Palette.text
                        font.pixelSize: Theme.fs(15)
                        font.weight: Font.DemiBold
                        font.letterSpacing: 0.3
                        elide: Text.ElideMiddle
                        maximumLineCount: 1
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(implicitWidth, 460)
                        horizontalAlignment: Text.AlignLeft
                    }
                }

                MouseArea {
                    id: legacyTitleMA
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: titleZone.hasWindow ? (dragging ? Qt.ClosedHandCursor : Qt.OpenHandCursor) : Qt.ArrowCursor

                    property bool dragging: false
                    property real pressX: 0
                    property real pressY: 0
                    property string capturedAddr: ""
                    property bool capturedFloating: false
                    property int capturedWs: -1

                    function _globalOf(mx, my) {
                        const p = legacyTitleMA.mapToItem(null, mx, my)
                        const o = bar.barOrigin()
                        return { x: o.x + p.x, y: o.y + p.y }
                    }

                    onPressed: (mouse) => {
                        if (!titleZone.hasWindow || !bar.dragService) return
                        pressX = mouse.x
                        pressY = mouse.y
                        dragging = false
                        const tl = Hyprland.activeToplevel
                        capturedAddr = tl ? String(tl.address || "") : ""
                        capturedFloating = !!(tl && tl.lastIpcObject && tl.lastIpcObject.floating)
                        capturedWs = (tl && tl.lastIpcObject && tl.lastIpcObject.workspace)
                            ? Number(tl.lastIpcObject.workspace.id)
                            : (tl && tl.workspace ? Number(tl.workspace.id) : -1)
                    }

                    onPositionChanged: (mouse) => {
                        if (!pressed || !capturedAddr || !bar.dragService) return
                        const g = _globalOf(mouse.x, mouse.y)
                        if (!dragging) {
                            if (Math.hypot(mouse.x - pressX, mouse.y - pressY) >= 6) {
                                dragging = true
                                bar.dragService.beginTitleDrag(
                                    bar, capturedAddr, capturedFloating, capturedWs,
                                    g.x, g.y, legacyTitleText.text
                                )
                            }
                        } else {
                            bar.dragService.updateTitleDrag(g.x, g.y)
                        }
                    }

                    onReleased: (mouse) => {
                        if (dragging && bar.dragService) {
                            const g = _globalOf(mouse.x, mouse.y)
                            bar.dragService.endTitleDrag(g.x, g.y)
                        }
                        dragging = false
                        capturedAddr = ""
                    }

                    onCanceled: {
                        if (dragging && bar.dragService) bar.dragService.cancelDrag()
                        dragging = false
                        capturedAddr = ""
                    }
                }
            }

            Item { Layout.fillWidth: true; visible: !bar.islandEnabled }

            // =========================================================
            // ZONE 4: CENTER-RIGHT — Clock
            // =========================================================
            Rectangle {
                id: clockZone
                visible: bar.themeStore ? bar.themeStore.showClock : true
                implicitWidth: clockRow.childrenRect.width + 12
                implicitHeight: bar.zoneH
                radius: 6
                color: "transparent"
                Layout.alignment: Qt.AlignVCenter

                Row {
                    id: clockRow
                    anchors.centerIn: parent
                    spacing: 8

                    B.Clock {
                        themeStore: bar.themeStore
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }
            }

            // Divider between Clock and Right System zone
            Rectangle {
                implicitWidth: 1; implicitHeight: 16
                color: Qt.rgba(Pal.Palette.ink.r, Pal.Palette.ink.g, Pal.Palette.ink.b, 0.094)
            }

            // =========================================================
            // ZONE 5: RIGHT — System Indicators, Settings & Power
            // =========================================================
            Row {
                id: rightGroup
                Layout.alignment: Qt.AlignVCenter
                spacing: 8

                // System indicators group (Wi-Fi, Bluetooth, Audio, Battery)
                Rectangle {
                    id: statusZone
                    visible: bar.themeStore ? bar.themeStore.showStatus : true
                    implicitWidth: statusRow.childrenRect.width + 16
                    implicitHeight: bar.zoneH
                    radius: 8
                    color: statusMA.containsMouse || bar.statusOpen ? Qt.rgba(Pal.Palette.ink.r, Pal.Palette.ink.g, Pal.Palette.ink.b, statusMA.pressed ? 0.05 : 0.03) : "transparent"
                    border.color: (!Pal.Palette.liquidGlass && (statusMA.containsMouse || bar.statusOpen)) ? Qt.rgba(Pal.Palette.ink.r, Pal.Palette.ink.g, Pal.Palette.ink.b, 0.12) : "transparent"
                    border.width: Pal.Palette.liquidGlass ? 0 : 1
                    C.LiquidBounce {
                        id: statusBounce
                        hovered: statusMA.containsMouse
                        pressed: statusMA.pressed
                        hoverScale: 1.055
                        pressScaleX: 0.97
                        pressScaleY: 0.93
                        impulse: 0.035
                        maxPull: 1.6
                    }
                    Scale {
                        id: statusAnchorScale
                        origin.x: statusZone.width / 2
                        origin.y: bar.atBottom ? 0 : statusZone.height
                        xScale: 1.0 + bar.statusAnchorPull * 0.025
                        yScale: 1.0 + bar.statusAnchorPull * 0.08
                    }
                    Translate {
                        id: statusAnchorTranslate
                        y: (bar.atBottom ? -1 : 1) * bar.statusAnchorPull * 2.2
                    }
                    transform: [
                        statusBounce.scaleTransform,
                        statusBounce.translateTransform,
                        statusAnchorScale,
                        statusAnchorTranslate
                    ]
                    Behavior on color { ColorAnimation { duration: Theme.dur(150) } }
                    Behavior on border.color { ColorAnimation { duration: Theme.dur(150) } }
                    C.GlassHighlight { radius: 8; active: Pal.Palette.liquidGlass && (statusMA.containsMouse || bar.statusOpen); ink: Pal.Palette.ink; rimStrength: 0.65; sheenStrength: 0.7 }

                    Row {
                        id: statusRow
                        x: 8
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 12

                        // Wi-Fi
                        C.Icon {
                            width: 16; height: 16
                            kind: bar.store.network.connected ? "wifi" : "wifiOff"
                            hierarchical: true
                            tint: bar.store.network.connected ? (bar.themeStore ? bar.themeStore.accentColor : Pal.Palette.accent) : Pal.Palette.muted
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        // Audio Volume + mini level bar
                        Row {
                            spacing: 8
                            anchors.verticalCenter: parent.verticalCenter

                            C.Icon {
                                width: 15; height: 15
                                kind: bar.store.audio.muted ? "mute" : (bar.store.audio.volume > 33 ? "volume" : "volLow")
                                hierarchical: true
                                tint: bar.store.audio.muted ? Pal.Palette.muted : Pal.Palette.text
                                anchors.verticalCenter: parent.verticalCenter
                            }

                            Rectangle {
                                width: 36; height: 4; radius: 2
                                color: Qt.rgba(Pal.Palette.ink.r, Pal.Palette.ink.g, Pal.Palette.ink.b, 0.133)
                                anchors.verticalCenter: parent.verticalCenter

                                Rectangle {
                                    width: parent.width * Math.max(0, Math.min(1, bar.store.audio.volume / 100))
                                    height: parent.height; radius: 2
                                    color: bar.store.audio.muted ? Pal.Palette.muted : (bar.themeStore ? bar.themeStore.accentColor : Pal.Palette.accent)
                                    Behavior on width { NumberAnimation { duration: Theme.dur(200); easing.type: Easing.OutCubic } }
                                }
                            }
                        }

                        // Battery
                        Row {
                            spacing: 4
                            anchors.verticalCenter: parent.verticalCenter
                            B.BatteryIcon {
                                level: bar.store.battery.percent
                                charging: bar.store.battery.charging
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            Text {
                                text: bar.store.battery.percent + "%"
                                color: Pal.Palette.text
                                font.pixelSize: Theme.fs(11)
                                font.family: Pal.Palette.fontFamily
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }
                    }

                    MouseArea {
                        id: statusMA
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: bar.statusClicked()
                    }
                }

                // Background apps (system tray). Sized and padded like the status group beside it.
                // Left click opens the app's menu, as other shells do; an app with no menu is activated
                // instead. Right click opens the menu when there is one, or runs the secondary action.
                Rectangle {
                    id: trayZone
                    visible: (bar.themeStore ? bar.themeStore.showTray : true) && SystemTray.items.values.length > 0
                    implicitWidth: trayRow.childrenRect.width + 16
                    implicitHeight: bar.zoneH
                    radius: 8
                    color: "transparent"
                    border.width: 1
                    border.color: "transparent"

                    Row {
                        id: trayRow
                        x: 8
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8

                        Repeater {
                            model: SystemTray.items
                            Rectangle {
                                id: trayItem
                                required property var modelData
                                width: 24; height: 24
                                radius: 8
                                color: trayMA.containsMouse ? Qt.rgba(Pal.Palette.ink.r, Pal.Palette.ink.g, Pal.Palette.ink.b, trayMA.pressed ? 0.14 : 0.08) : "transparent"
                                Behavior on color { ColorAnimation { duration: Theme.dur(120) } }
                                anchors.verticalCenter: parent.verticalCenter
                                C.LiquidBounce {
                                    id: trayBounce
                                    hovered: trayMA.containsMouse
                                    pressed: trayMA.pressed
                                    hoverScale: 1.14
                                    pressScaleX: 0.94
                                    pressScaleY: 0.90
                                    maxPull: 1.5
                                }
                                transform: [trayBounce.scaleTransform, trayBounce.translateTransform]

                                Image {
                                    anchors.centerIn: parent
                                    width: 16; height: 16
                                    // Already a usable URL from Quickshell (image://icon/… or image://qspixmap/…), so used as-is.
                                    source: trayItem.modelData.icon
                                    sourceSize.width: 32; sourceSize.height: 32
                                    fillMode: Image.PreserveAspectFit
                                    asynchronous: true
                                    smooth: true
                                }

                                MouseArea {
                                    id: trayMA
                                    anchors.fill: parent
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: (mouse) => {
                                        const item = trayItem.modelData
                                        const p = mapToItem(null, mouse.x, mouse.y)
                                        // Any click on an app with a menu opens the styled menu under the icon.
                                        if (item.hasMenu) bar.trayMenuRequested(item, p.x)
                                        else if (mouse.button === Qt.LeftButton) item.activate()
                                        else item.secondaryActivate()
                                    }
                                }
                            }
                        }
                    }
                }

                // =======================================================
                // BIG, PREVALENT, UNMISTAKABLE SETTINGS BUTTON
                // =======================================================
                Rectangle {
                    id: settingsBtn
                    implicitWidth: 32; implicitHeight: 32
                    radius: 16
                    anchors.verticalCenter: parent.verticalCenter
                    color: setMA.containsMouse || bar.settingsOpen
                           ? Qt.rgba(Pal.Palette.accent.r, Pal.Palette.accent.g, Pal.Palette.accent.b, setMA.pressed ? 0.24 : 0.16)
                           : Qt.rgba(Pal.Palette.ink.r, Pal.Palette.ink.g, Pal.Palette.ink.b, 0.03)
                    border.color: setMA.containsMouse || bar.settingsOpen
                                  ? (bar.themeStore ? bar.themeStore.accentColor : Pal.Palette.accent)
                                  : Qt.rgba(Pal.Palette.ink.r, Pal.Palette.ink.g, Pal.Palette.ink.b, 0.12)
                    border.width: (setMA.containsMouse || bar.settingsOpen) ? 1.5 : (Pal.Palette.liquidGlass ? 0 : 1)
                    C.LiquidBounce {
                        id: setBounce
                        hovered: setMA.containsMouse
                        pressed: setMA.pressed
                        hoverScale: 1.12
                        maxPull: 1.5
                    }
                    transform: [setBounce.scaleTransform, setBounce.translateTransform]
                    Behavior on color { ColorAnimation { duration: Theme.dur(150) } }
                    Behavior on border.color { ColorAnimation { duration: Theme.dur(150) } }
                    C.GlassHighlight { radius: 16; active: Pal.Palette.liquidGlass; ink: Pal.Palette.ink; rimStrength: 0.65; sheenStrength: 0.7 }

                    C.Icon {
                        anchors.centerIn: parent
                        width: 18; height: 18
                        kind: "sliders"
                        tint: setMA.containsMouse || bar.settingsOpen
                              ? (bar.themeStore ? bar.themeStore.accentColor : Pal.Palette.accent)
                              : "#ffffff"
                    }

                    MouseArea {
                        id: setMA
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: bar.settingsClicked()
                    }
                }

                // Power Button (5-option power menu)
                Rectangle {
                    id: powerBtn
                    implicitWidth: 32; implicitHeight: 32
                    radius: 16
                    color: pwrMA.containsMouse || bar.powerOpen ? "#33e94560" : Qt.rgba(Pal.Palette.ink.r, Pal.Palette.ink.g, Pal.Palette.ink.b, 0.03)
                    border.color: pwrMA.containsMouse || bar.powerOpen ? "#66e94560" : "transparent"
                    border.width: (pwrMA.containsMouse || bar.powerOpen) ? 1 : 0
                    anchors.verticalCenter: parent.verticalCenter
                    C.LiquidBounce {
                        id: pwrBounce
                        hovered: pwrMA.containsMouse
                        pressed: pwrMA.pressed
                        hoverScale: 1.12
                        maxPull: 1.5
                    }
                    transform: [pwrBounce.scaleTransform, pwrBounce.translateTransform]
                    Behavior on color { ColorAnimation { duration: Theme.dur(150) } }
                    C.GlassHighlight { radius: 16; active: Pal.Palette.liquidGlass; ink: Pal.Palette.ink; rimStrength: 0.65; sheenStrength: 0.7 }

                    C.Icon {
                        anchors.centerIn: parent
                        width: 16; height: 16
                        kind: "power"
                        tint: pwrMA.containsMouse || bar.powerOpen ? "#f0708a" : (bar.themeStore ? bar.themeStore.accentColor : Pal.Palette.accent)
                    }

                    MouseArea {
                        id: pwrMA
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: bar.powerClicked()
                    }
                }
            }
        }

        // Centered Dynamic Island (only visible when Config.islandEnabled is true)
        I.Island {
            id: islandPill
            readonly property real _leftLimit: rowL.x + workspaceZone.x + (workspaceZone.visible ? workspaceZone.width : 0) + 14
            readonly property real _rightLimit: rowL.x + (clockZone.visible ? clockZone.x : rightGroup.x) - 14
            readonly property real _availHalf: Math.max(70, Math.min(barBackground.width / 2 - _leftLimit, _rightLimit - barBackground.width / 2))

            anchors.horizontalCenter: parent.horizontalCenter
            anchors.verticalCenter: parent.verticalCenter
            visible: bar.islandEnabled && ((bar.themeStore ? bar.themeStore.showWindowTitle : true) || mode !== "title")
            bar: bar
            store: bar.store
            themeStore: bar.themeStore
            islandState: bar.islandState
            dragService: bar.dragService
            open: bar.islandOpen
            maxWidth: Math.min(440, _availHalf * 2)
            onClicked: bar.islandClicked()
        }

        // Translucent see-through pill following cursor inside the bar while dragging the window title
        Rectangle {
            id: titleDragGhost
            readonly property bool shown: bar.dragService !== null
                && bar.dragService.titleDragActive
                && (bar.dragService.hoveredBar === bar || (!bar.dragService.hoveredBar && bar.dragService.dragSourceBar === bar))
            visible: shown
            z: 50
            opacity: 0.58
            height: Math.max(22, bar.zoneH - 4)
            width: Math.min(180, ghostRow.implicitWidth + 18)
            radius: height / 2
            y: (bar.height - height) / 2
            x: {
                if (!shown) return 0
                const lp = bar.localPosFromGlobal(bar.dragService.cursorX, bar.dragService.cursorY)
                return Math.max(6, Math.min(bar.width - width - 6, lp.x - width / 2))
            }
            color: Qt.rgba(0.10, 0.07, 0.06, 0.45)
            border.color: Qt.rgba(0.984, 0.573, 0.235, 0.85)
            border.width: 1.5

            Row {
                id: ghostRow
                anchors.centerIn: parent
                spacing: 6
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 6; height: 6; radius: 3
                    color: "#fb923c"
                }
                Text {
                    text: bar.dragService ? bar.dragService.dragTitle : ""
                    color: Pal.Palette.text
                    font.pixelSize: Theme.fs(12)
                    font.family: bar.themeStore ? bar.themeStore.fontFamily : Pal.Palette.fontFamily
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                    width: Math.min(implicitWidth, 160)
                    anchors.verticalCenter: parent.verticalCenter
                }
            }
        }
    }
}
