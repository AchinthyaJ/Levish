// Coordinates dragging windows (via Hyprland's move-window bind or the bar's title pill)
// onto workspace dots or "+" across all monitors/bars.
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

Item {
    id: svc

    signal workspaceMoved()

    property var bars: []

    readonly property bool active: realDragActive || titleDragActive
    property bool realDragActive: false
    property bool titleDragActive: false

    property string dragAddr: ""
    property bool dragWasFloating: false
    property int dragSourceWs: -1
    property string dragTitle: ""
    property var dragSourceBar: null

    property real cursorX: 0
    property real cursorY: 0

    property var hoveredBar: null
    property string hoveredType: ""         // "" | "workspace" | "new"
    property int hoveredWorkspaceId: -1

    // Real-drag translucency tracking (makes dragged window see-through only after movement)
    property bool _hasStartPos: false
    property real _startCursorX: 0
    property real _startCursorY: 0
    property string _dimmedAddr: ""
    property real _savedOpacity: 1.0

    // Pending drop execution after Hyprland completes dragEnd()
    property string _pendingDropAddr: ""
    property int _pendingDropWs: -1
    property bool _pendingDropFloating: false
    property string _tiledOverrideAddr: ""

    function normalizeAddr(addr) {
        const s = String(addr || "").trim()
        if (!s || s === "0x0") return ""
        return s.indexOf("0x") === 0 ? s : ("0x" + s)
    }

    function registerBar(bar) {
        if (!bar || svc.bars.indexOf(bar) !== -1) return
        svc.bars = svc.bars.concat([bar])
    }

    function unregisterBar(bar) {
        svc.bars = svc.bars.filter(b => b !== bar)
        if (svc.hoveredBar === bar) _clearHover()
        if (svc.dragSourceBar === bar) svc.dragSourceBar = null
    }

    function _clearHover() {
        svc.hoveredBar = null
        svc.hoveredType = ""
        svc.hoveredWorkspaceId = -1
    }

    function _restoreWindowOpacity() {
        if (!svc._dimmedAddr) return
        const addr = svc._dimmedAddr
        const op = svc._savedOpacity > 0 ? svc._savedOpacity : 1.0
        svc._dimmedAddr = ""
        svc._savedOpacity = 1.0
        Hyprland.dispatch('hl.dsp.window.set_prop({ prop = "opacity", value = ' + op + ', window = "address:' + addr + '" })')
    }

    function _beginDimmedWindow(addr) {
        const norm = normalizeAddr(addr)
        if (!norm || svc._dimmedAddr === norm) return
        svc._dimmedAddr = norm
        svc._savedOpacity = 1.0
        getOpacityProc.running = false
        getOpacityProc.command = ["hyprctl", "getprop", "address:" + norm, "opacity", "-j"]
        getOpacityProc.running = true
    }

    function _clearAll() {
        _restoreWindowOpacity()
        svc.realDragActive = false
        svc.titleDragActive = false
        svc.dragAddr = ""
        svc.dragWasFloating = false
        svc.dragSourceWs = -1
        svc.dragTitle = ""
        svc.dragSourceBar = null
        svc._hasStartPos = false
        svc._tiledOverrideAddr = ""
        _clearHover()
    }

    function _updateHover(gx, gy) {
        svc.cursorX = gx
        svc.cursorY = gy
        let foundHit = null
        for (let i = 0; i < svc.bars.length; i++) {
            const b = svc.bars[i]
            if (!b || !b.hitTestWorkspace) continue
            const hit = b.hitTestWorkspace(gx, gy)
            if (hit) {
                foundHit = hit
                break
            }
        }
        if (svc.realDragActive && svc.dragAddr) {
            // Only make the dragged window see-through while dragging near the bar so it never gets stuck dim elsewhere.
            if (foundHit || gy <= 110) {
                if (!svc._dimmedAddr) _beginDimmedWindow(svc.dragAddr)
            } else if (svc._dimmedAddr) {
                _restoreWindowOpacity()
            }
        }
        if (foundHit) {
            svc.hoveredBar = foundHit.bar
            svc.hoveredType = foundHit.type
            svc.hoveredWorkspaceId = foundHit.id
            return foundHit
        }
        _clearHover()
        return null
    }

    function _nextEmptyWorkspaceId() {
        let maxId = 0
        const raw = Hyprland.workspaces && Hyprland.workspaces.values !== undefined
            ? Hyprland.workspaces.values : (Hyprland.workspaces || [])
        for (let i = 0; i < raw.length; i++) {
            const wid = Number(raw[i].id)
            if (wid > maxId) maxId = wid
        }
        return maxId > 0 ? (maxId + 1) : 1
    }

    function _resolveTargetWs(hit) {
        if (!hit) return -1
        if (hit.type === "workspace") return Number(hit.id)
        if (hit.type === "new") return _nextEmptyWorkspaceId()
        return -1
    }

    function _commitMove(addr, targetWs, wasFloating, checkFloatState) {
        const norm = normalizeAddr(addr)
        if (!norm || targetWs <= 0) return
        svc.workspaceMoved()

        if (!checkFloatState) {
            Hyprland.dispatch('hl.dsp.window.move({ workspace = ' + targetWs + ', window = "address:' + norm + '", follow = false })')
            Hyprland.refreshWorkspaces()
            Hyprland.refreshToplevels()
            return
        }

        // Verify current floating state after Hyprland's dragEnd() finishes so tiled vs floating is preserved.
        svc._pendingDropAddr = norm
        svc._pendingDropWs = targetWs
        svc._pendingDropFloating = wasFloating
        verifyClientProc.running = false
        verifyClientProc.running = true
    }

    function _lookupToplevelInfo(addr) {
        const norm = normalizeAddr(addr)
        const raw = Hyprland.toplevels && Hyprland.toplevels.values !== undefined
            ? Hyprland.toplevels.values : (Hyprland.toplevels || [])
        for (let i = 0; i < raw.length; i++) {
            const t = raw[i]
            if (normalizeAddr(t.address) === norm) {
                const ipc = t.lastIpcObject || {}
                const ws = ipc.workspace ? Number(ipc.workspace.id) : (t.workspace ? Number(t.workspace.id) : -1)
                return { found: true, floating: !!ipc.floating, wsId: ws, title: t.title || "" }
            }
        }
        return { found: false, floating: false, wsId: -1, title: "" }
    }

    // ── Bar window-title drag API ─────────────────────────────────────────
    function beginTitleDrag(bar, addr, wasFloating, sourceWs, globalX, globalY, label) {
        const norm = normalizeAddr(addr)
        if (!norm) return
        svc.realDragActive = false
        svc.titleDragActive = true
        svc.dragAddr = norm
        svc.dragWasFloating = !!wasFloating
        svc.dragSourceWs = Number(sourceWs) || -1
        svc.dragTitle = String(label || "")
        svc.dragSourceBar = bar
        _updateHover(globalX, globalY)
    }

    function updateTitleDrag(globalX, globalY) {
        if (!svc.titleDragActive) return
        _updateHover(globalX, globalY)
    }

    function endTitleDrag(globalX, globalY) {
        if (!svc.titleDragActive) return
        const hit = _updateHover(globalX, globalY)
        const targetWs = _resolveTargetWs(hit)
        const addr = svc.dragAddr
        const sourceWs = svc.dragSourceWs
        const wasFloating = svc.dragWasFloating
        _clearAll()
        if (targetWs > 0 && targetWs !== sourceWs) {
            _commitMove(addr, targetWs, wasFloating, false)
        }
    }

    function cancelDrag() {
        _clearAll()
    }

    // ── Real compositor window drag (via Hyprland events) ─────────────────
    Timer {
        id: cursorPollTimer
        interval: 25
        repeat: true
        running: svc.realDragActive
        onTriggered: {
            if (!cursorProc.running) cursorProc.running = true
        }
    }

    Timer {
        id: dropSettleTimer
        interval: 35
        repeat: false
        onTriggered: {
            const addr = svc._pendingDropAddr
            const ws = svc._pendingDropWs
            const fl = svc._pendingDropFloating
            if (addr && ws > 0) svc._commitMove(addr, ws, fl, true)
        }
    }

    Process {
        id: getOpacityProc
        stdout: StdioCollector { id: getOpacityOut }
        onExited: (code) => {
            if (!svc.realDragActive || !svc._dimmedAddr) return
            if (code === 0) {
                try {
                    const obj = JSON.parse(getOpacityOut.text)
                    if (obj && typeof obj.opacity === "number" && obj.opacity > 0) {
                        svc._savedOpacity = obj.opacity
                    }
                } catch (e) {}
            }
            Hyprland.dispatch('hl.dsp.window.set_prop({ prop = "opacity", value = 0.52, window = "address:' + svc._dimmedAddr + '" })')
        }
    }

    Process {
        id: startWindowProc
        command: ["hyprctl", "activewindow", "-j"]
        stdout: StdioCollector { id: startWinOut }
        onExited: (code) => {
            if (!svc.realDragActive || code !== 0) return
            let w = null
            try { w = JSON.parse(startWinOut.text) } catch (e) { w = null }
            if (!w || !w.address || w.address === "0x0") {
                svc._clearAll()
                return
            }
            const norm = svc.normalizeAddr(w.address)
            svc.dragAddr = norm
            svc.dragSourceWs = (w.workspace && w.workspace.id !== undefined) ? Number(w.workspace.id) : -1
            svc.dragTitle = w.title || w.class || ""
            // Prefer pre-drag cached floating state because dragBegin() temporarily floats tiled windows.
            const cached = svc._lookupToplevelInfo(norm)
            if (svc._tiledOverrideAddr === norm) svc.dragWasFloating = false
            else if (cached.found) svc.dragWasFloating = cached.floating
            else svc.dragWasFloating = !!w.floating
        }
    }

    Process {
        id: cursorProc
        command: ["hyprctl", "cursorpos", "-j"]
        stdout: StdioCollector { id: cursorOut }
        onExited: (code) => {
            if (!svc.realDragActive || code !== 0) return
            let pos = null
            try { pos = JSON.parse(cursorOut.text) } catch (e) { pos = null }
            if (!pos || typeof pos.x !== "number" || typeof pos.y !== "number") return
            svc._updateHover(pos.x, pos.y)
        }
    }

    Process {
        id: finalCursorProc
        command: ["hyprctl", "cursorpos", "-j"]
        stdout: StdioCollector { id: finalCursorOut }
        onExited: (code) => {
            let hit = null
            if (code === 0) {
                let pos = null
                try { pos = JSON.parse(finalCursorOut.text) } catch (e) { pos = null }
                if (pos && typeof pos.x === "number" && typeof pos.y === "number") {
                    hit = svc._updateHover(pos.x, pos.y)
                }
            } else if (svc.hoveredBar && svc.hoveredType !== "") {
                hit = { bar: svc.hoveredBar, type: svc.hoveredType, id: svc.hoveredWorkspaceId }
            }

            const targetWs = svc._resolveTargetWs(hit)
            const addr = svc.dragAddr
            const sourceWs = svc.dragSourceWs
            const wasFloating = svc.dragWasFloating
            svc._clearAll()

            if (addr && targetWs > 0 && targetWs !== sourceWs) {
                svc._pendingDropAddr = addr
                svc._pendingDropWs = targetWs
                svc._pendingDropFloating = wasFloating
                dropSettleTimer.restart()
            }
        }
    }

    Process {
        id: verifyClientProc
        command: ["hyprctl", "clients", "-j"]
        stdout: StdioCollector { id: clientsOut }
        onExited: (code) => {
            const addr = svc._pendingDropAddr
            const targetWs = svc._pendingDropWs
            const wantFloating = svc._pendingDropFloating
            svc._pendingDropAddr = ""
            svc._pendingDropWs = -1
            if (!addr || targetWs <= 0) return

            if (code === 0) {
                let list = null
                try { list = JSON.parse(clientsOut.text) } catch (e) { list = null }
                if (Array.isArray(list)) {
                    for (let i = 0; i < list.length; i++) {
                        if (svc.normalizeAddr(list[i].address) === addr) {
                            const isFloating = !!list[i].floating
                            if (isFloating !== wantFloating) {
                                Hyprland.dispatch('hl.dsp.window.float({ action = "' + (wantFloating ? "set" : "unset") + '", window = "address:' + addr + '" })')
                            }
                            break
                        }
                    }
                }
            }
            Hyprland.dispatch('hl.dsp.window.move({ workspace = ' + targetWs + ', window = "address:' + addr + '", follow = false })')
            Hyprland.refreshWorkspaces()
            Hyprland.refreshToplevels()
        }
    }

    function _finishRealDrag() {
        if (!svc.realDragActive) return
        svc._restoreWindowOpacity()
        svc.realDragActive = false
        cursorPollTimer.stop()
        finalCursorProc.running = false
        finalCursorProc.running = true
    }

    Component.onDestruction: svc._restoreWindowOpacity()

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "custom") {
                if (event.data === "levish_drag_start") {
                    const tl = Hyprland.activeToplevel
                    svc._restoreWindowOpacity()
                    svc.titleDragActive = false
                    svc.realDragActive = true
                    svc._hasStartPos = false
                    svc._tiledOverrideAddr = ""
                    svc.dragAddr = tl ? svc.normalizeAddr(tl.address) : ""
                    svc.dragWasFloating = !!(tl && tl.lastIpcObject && tl.lastIpcObject.floating)
                    svc.dragSourceWs = (tl && tl.lastIpcObject && tl.lastIpcObject.workspace)
                        ? Number(tl.lastIpcObject.workspace.id)
                        : (tl && tl.workspace ? Number(tl.workspace.id) : -1)
                    svc.dragTitle = tl ? (tl.title || "") : ""
                    svc.dragSourceBar = null
                    svc._clearHover()
                    startWindowProc.running = false
                    startWindowProc.running = true
                    if (!cursorProc.running) cursorProc.running = true
                } else if (event.data === "levish_drag_end") {
                    svc._finishRealDrag()
                }
            } else if (event.name === "changefloatingmode" && svc.realDragActive) {
                const parts = String(event.data || "").split(",")
                const addr = svc.normalizeAddr(parts[0])
                const floating = parts.length > 1 && parts[1].trim() === "1"
                const unfloated = parts.length > 1 && parts[1].trim() === "0"
                if (addr && (addr === svc.dragAddr || svc.dragAddr === "") && floating) {
                    // Hyprland only toggles floating to 1 during drag for originally tiled windows.
                    svc._tiledOverrideAddr = addr
                    svc.dragWasFloating = false
                } else if (addr && (addr === svc.dragAddr || svc.dragAddr === "") && unfloated) {
                    // Tiled drag ended in Hyprland even if release bind didn't fire.
                    svc._finishRealDrag()
                }
            }
        }
    }
}
