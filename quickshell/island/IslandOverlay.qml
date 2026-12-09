// Expanded Dynamic Island overlay: separate PanelWindow (exclusiveZone: 0) with
// smooth height/scale + opacity animations. Esc or clicking outside closes it.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import "../common" as C
import "../common/Theme.js" as Theme
import "../common" as Pal
import "../controls" as Ctrl
import "AppMatcher.js" as Matcher

Scope {
    id: root

    property var screen: null
    required property var store
    required property var themeStore
    required property var islandState
    property bool open: false
    property real anchorWidth: 220

    signal closeRequested()

    readonly property bool atBottom: root.themeStore ? root.themeStore.barPosition === "bottom" : false
    readonly property bool floating: root.themeStore ? root.themeStore.barMode === "islands" : false
    readonly property real flt: floating ? 0 : Theme.fillet
    readonly property real bodyW: 440

    // Click-outside catcher (sits on Top layer underneath Overlay so clicks outside close the panel)
    PanelWindow {
        screen: root.screen
        visible: root.open
        color: "transparent"
        exclusiveZone: 0
        WlrLayershell.namespace: "levish-island-catch"
        WlrLayershell.layer: WlrLayer.Top
        anchors { top: true; bottom: true; left: true; right: true }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            onPressed: root.closeRequested()
        }
    }

    PanelWindow {
        id: overlay
        screen: root.screen

        property string snapCorner: "center" // "center" | "top-left" | "top-right" | "bottom-left" | "bottom-right"
        readonly property bool isDetached: snapCorner !== "center"
        readonly property real curFlt: (root.floating || isDetached) ? 0 : root.flt

        anchors {
            top: isDetached ? (snapCorner === "top-left" || snapCorner === "top-right") : !root.atBottom
            bottom: isDetached ? (snapCorner === "bottom-left" || snapCorner === "bottom-right") : root.atBottom
            left: snapCorner === "top-left" || snapCorner === "bottom-left"
            right: snapCorner === "top-right" || snapCorner === "bottom-right"
        }
        margins {
            top: (snapCorner === "top-left" || snapCorner === "top-right") ? 46 : (root.floating ? 10 : 0)
            bottom: (snapCorner === "bottom-left" || snapCorner === "bottom-right") ? 16 : (root.floating ? 10 : 0)
            left: (snapCorner === "top-left" || snapCorner === "bottom-left") ? 16 : 0
            right: (snapCorner === "top-right" || snapCorner === "bottom-right") ? 16 : 0
        }
        implicitWidth: root.bodyW + 2 * overlay.curFlt
        implicitHeight: Math.min(630, cardCol.implicitHeight + 28 + overlay.curFlt)
        color: "transparent"
        exclusiveZone: 0
        WlrLayershell.namespace: "levish-island"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
        visible: root.open || body.opacity > 0.01

        property string reminderStep: "text"      // "text" (type it) | "time" (set HH:MM)
        property string reminderScope: "app"      // "app" | "all"
        readonly property bool typing: reminderInput.activeFocus || hourField.activeFocus || minuteField.activeFocus

        readonly property color effectiveAccent: Pal.Palette.accent
        readonly property color accentHi: Qt.lighter(Pal.Palette.accent, 1.18)

        // Hover tooltip state for header pills ("Today ..." & "Active")
        property string headerTipText: ""
        property real headerTipCenterX: overlay.width / 2

        function showHeaderTip(txt, item) {
            if (!txt || !item) return
            const p = item.mapToItem(body, item.width / 2, 0)
            headerTipCenterX = p.x
            headerTipText = txt
        }
        function hideHeaderTip() { headerTipText = "" }

        Connections {
            target: root
            function onOpenChanged() {
                if (root.islandState) root.islandState.overlayOpen = root.open
                if (root.open) {
                    overlay.reminderScope = overlay.activeAppKey !== "" ? "app" : "all"
                    keyScope.forceActiveFocus()
                } else {
                    overlay.reminderStep = "text"
                    overlay.snapCorner = "center"
                    overlay.hideHeaderTip()
                }
            }
        }

        function _pad2(n) { return (n < 10 ? "0" : "") + n }

        function _submitQuickOrNext() {
            const raw = reminderInput.text.trim()
            if (raw === "") return
            if (root.islandState) {
                const res = root.islandState.addQuickReminder(overlay.activeAppKey || "desktop", raw)
                if (res && res.handled) {
                    if (res.ok) overlay._resetReminderInput()
                    return
                }
            }
            overlay._goToTimeStep()
        }

        // Step 1 -> 2: default the time to five minutes from now, then focus the hour.
        function _goToTimeStep() {
            if (reminderInput.text.trim() === "") return
            const d = new Date(Date.now() + 5 * 60000)
            hourField.text = _pad2(d.getHours())
            minuteField.text = _pad2(d.getMinutes())
            overlay.reminderStep = "time"
            hourField.forceActiveFocus()
            hourField.selectAll()
        }

        function _resetReminderInput() {
            reminderInput.text = ""
            overlay.reminderStep = "text"
            reminderInput.forceActiveFocus()
        }

        // Step 2 -> save: HH:MM today, or tomorrow if that time has already passed.
        function _saveTimed() {
            if (!root.islandState) return
            const h = parseInt(hourField.text, 10)
            const m = parseInt(minuteField.text, 10)
            if (isNaN(h) || isNaN(m) || h < 0 || h > 23 || m < 0 || m > 59) return
            const d = new Date()
            d.setHours(h, m, 0, 0)
            if (d.getTime() <= Date.now()) d.setDate(d.getDate() + 1)
            const ok = root.islandState.addTimedReminder(overlay.activeAppKey || "desktop", reminderInput.text, d.getTime())
            if (ok) overlay._resetReminderInput()
        }

        function _saveOnReturn() {
            if (!root.islandState) return
            const ok = root.islandState.addReturnReminder(overlay.activeAppKey || "desktop", reminderInput.text)
            if (ok) overlay._resetReminderInput()
        }

        // Up/Down nudge the focused hour or minute, wrapping around.
        function _nudge(field, delta, max) {
            const v = parseInt(field.text, 10)
            const base = isNaN(v) ? 0 : v
            field.text = _pad2((base + delta + max + 1) % (max + 1))
        }

        function _applySnapDrag(dx, dy) {
            const absX = Math.abs(dx), absY = Math.abs(dy)
            if (absX < 28 && absY < 28) return
            let hPos = "center"
            if (overlay.snapCorner.indexOf("left") !== -1) hPos = dx > 120 ? "center" : (dx > 280 ? "right" : "left")
            else if (overlay.snapCorner.indexOf("right") !== -1) hPos = dx < -120 ? "center" : (dx < -280 ? "left" : "right")
            else hPos = dx < -80 ? "left" : (dx > 80 ? "right" : "center")

            let vPos = overlay.snapCorner.indexOf("bottom") !== -1 ? "bottom" : "top"
            if (dy > 110) vPos = "bottom"
            else if (dy < -110) vPos = "top"

            if (hPos === "center") overlay.snapCorner = "center"
            else overlay.snapCorner = vPos + "-" + hPos
        }

        readonly property string activeAppKey: root.islandState ? root.islandState.activeAppKey : ""
        readonly property string activeAppName: root.islandState ? root.islandState.activeAppName : "Desktop"
        readonly property var appStreams: root.islandState ? root.islandState.matchingAppStreams : []
        readonly property var media: root.islandState ? root.islandState.media : ({ player: "", playing: false, title: "", artist: "", album: "", art_url: "" })
        readonly property bool hasPlayer: !!(media && media.player && media.player !== "")

        readonly property var visibleReminders: {
            if (!root.islandState) return []
            void root.islandState.revision
            const list = (overlay.reminderScope === "all" || overlay.activeAppKey === "")
                ? root.islandState.reminders
                : root.islandState.remindersFor(overlay.activeAppKey)
            return list || []
        }

        readonly property bool hasDoneReminders: {
            for (let i = 0; i < visibleReminders.length; i++) {
                if (visibleReminders[i].done) return true
            }
            return false
        }

        Item {
            id: keyScope
            anchors.fill: parent
            focus: root.open

            Keys.onEscapePressed: root.closeRequested()
            Keys.onSpacePressed: {
                if (!overlay.typing && overlay.hasPlayer && root.islandState) {
                    root.islandState.mediaPlayPause()
                }
            }

            Item {
                id: body
                anchors.fill: parent
                opacity: root.open ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Theme.dur(220); easing.type: Easing.OutCubic } }

                transform: Scale {
                    origin.x: body.width / 2
                    origin.y: (overlay.snapCorner.indexOf("bottom") !== -1 || (!overlay.isDetached && root.atBottom)) ? body.height : 0
                    xScale: root.open ? 1.0 : Math.max(0.2, root.anchorWidth / (root.bodyW + 2 * overlay.curFlt))
                    yScale: root.open ? 1.0 : 0.2
                    Behavior on xScale { NumberAnimation { duration: Theme.dur(300); easing.type: Easing.OutCubic } }
                    Behavior on yScale { NumberAnimation { duration: Theme.dur(300); easing.type: Easing.OutCubic } }
                }

                // Islands or detached corner mode: rounded glass card. Unified centered mode: concave-fillet DropShape growing out of the pill/bar.
                Rectangle {
                    visible: root.floating || overlay.isDetached
                    anchors.fill: parent
                    radius: 22
                    color: Pal.Palette.glass
                    border.color: Pal.Palette.glassEdge
                    border.width: 1
                }

                Canvas {
                    visible: !root.floating && !overlay.isDetached
                    anchors.fill: parent
                    property real fillet: overlay.curFlt
                    property real radius: Theme.dropRadius
                    property string fillColor: String(Pal.Palette.glass)
                    property string edgeColor: String(Pal.Palette.glassEdge)
                    property bool inverted: root.atBottom

                    onFilletChanged: requestPaint()
                    onRadiusChanged: requestPaint()
                    onFillColorChanged: requestPaint()
                    onEdgeColorChanged: requestPaint()
                    onInvertedChanged: requestPaint()
                    onWidthChanged: requestPaint()
                    onHeightChanged: requestPaint()

                    onPaint: {
                        const ctx = getContext("2d")
                        ctx.reset()
                        const F = fillet, R = radius, W = width, H = height
                        if (W <= 0 || H <= 0) return
                        const x0 = F, x1 = W - F

                        if (!inverted) {
                            ctx.beginPath()
                            ctx.moveTo(0, 0)
                            ctx.quadraticCurveTo(x0, 0, x0, F)
                            ctx.lineTo(x0, H - R)
                            ctx.arcTo(x0, H, x0 + R, H, R)
                            ctx.lineTo(x1 - R, H)
                            ctx.arcTo(x1, H, x1, H - R, R)
                            ctx.lineTo(x1, F)
                            ctx.quadraticCurveTo(x1, 0, W, 0)
                            ctx.closePath()
                            ctx.fillStyle = fillColor
                            ctx.fill()

                            // Morph the bar's border seamlessly down the concave fillets and around the panel
                            ctx.beginPath()
                            ctx.moveTo(0, 0.5)
                            ctx.quadraticCurveTo(x0, 0.5, x0, F)
                            ctx.lineTo(x0, H - R)
                            ctx.arcTo(x0, H, x0 + R, H, R)
                            ctx.lineTo(x1 - R, H)
                            ctx.arcTo(x1, H, x1, H - R, R)
                            ctx.lineTo(x1, F)
                            ctx.quadraticCurveTo(x1, 0.5, W, 0.5)
                            ctx.strokeStyle = edgeColor
                            ctx.lineWidth = 1
                            ctx.stroke()
                        } else {
                            ctx.beginPath()
                            ctx.moveTo(0, H)
                            ctx.quadraticCurveTo(x0, H, x0, H - F)
                            ctx.lineTo(x0, R)
                            ctx.arcTo(x0, 0, x0 + R, 0, R)
                            ctx.lineTo(x1 - R, 0)
                            ctx.arcTo(x1, 0, x1, R, R)
                            ctx.lineTo(x1, H - F)
                            ctx.quadraticCurveTo(x1, H, W, H)
                            ctx.closePath()
                            ctx.fillStyle = fillColor
                            ctx.fill()

                            ctx.beginPath()
                            ctx.moveTo(0, H - 0.5)
                            ctx.quadraticCurveTo(x0, H - 0.5, x0, H - F)
                            ctx.lineTo(x0, R)
                            ctx.arcTo(x0, 0, x0 + R, 0, R)
                            ctx.lineTo(x1 - R, 0)
                            ctx.arcTo(x1, 0, x1, R, R)
                            ctx.lineTo(x1, H - F)
                            ctx.quadraticCurveTo(x1, H - 0.5, W, H - 0.5)
                            ctx.strokeStyle = edgeColor
                            ctx.lineWidth = 1
                            ctx.stroke()
                        }
                    }
                }

                // Inline tooltip pill for header badges (avoids Wayland popup window conflicts)
                Rectangle {
                    id: headerTip
                    z: 50
                    visible: overlay.headerTipText !== ""
                    opacity: visible ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: Theme.dur(120) } }
                    y: (root.atBottom ? (overlay.height - 62) : (overlay.curFlt + 36))
                    x: Math.max(overlay.curFlt + 12, Math.min(body.width - overlay.curFlt - width - 12, overlay.headerTipCenterX - width / 2))
                    height: 22
                    width: tipTxt.implicitWidth + 16
                    radius: 8
                    color: "#eb0e141b"
                    border.color: Pal.Palette.glassEdge
                    border.width: 1

                    Text {
                        id: tipTxt
                        anchors.centerIn: parent
                        text: overlay.headerTipText
                        color: Pal.Palette.text
                        font.pixelSize: Theme.fs(10)
                        font.family: root.themeStore ? root.themeStore.fontFamily : "JetBrains Mono"
                    }
                }

                Flickable {
                    anchors {
                        left: parent.left; right: parent.right; top: parent.top; bottom: parent.bottom
                        leftMargin: overlay.curFlt + 14; rightMargin: overlay.curFlt + 14
                        topMargin: (!overlay.isDetached && root.atBottom) ? 14 : (overlay.curFlt + 10)
                        bottomMargin: (!overlay.isDetached && root.atBottom) ? (overlay.curFlt + 10) : 14
                    }
                    contentHeight: cardCol.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    ColumnLayout {
                        id: cardCol
                        width: parent.width
                        spacing: 10

                        // ── 1. Header: Active App (draggable to corner) + Usage Today + Snooze + Close ──
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Item {
                                Layout.fillWidth: true
                                implicitHeight: 22

                                RowLayout {
                                    anchors.fill: parent
                                    spacing: 8
                                    Rectangle {
                                        width: 7; height: 7; radius: 3.5
                                        color: overlay.effectiveAccent
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        text: overlay.activeAppName
                                        color: Pal.Palette.text
                                        font.pixelSize: Theme.fs(13)
                                        font.family: root.themeStore ? root.themeStore.fontFamily : "JetBrains Mono"
                                        font.weight: Font.Bold
                                        elide: Text.ElideRight
                                    }
                                }

                                MouseArea {
                                    id: headerDragMA
                                    anchors.fill: parent
                                    cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                                    property real pressX: 0
                                    property real pressY: 0
                                    onPressed: (ev) => {
                                        const pt = mapToItem(body, ev.x, ev.y)
                                        pressX = pt.x
                                        pressY = pt.y
                                    }
                                    onReleased: (ev) => {
                                        const pt = mapToItem(body, ev.x, ev.y)
                                        overlay._applySnapDrag(pt.x - pressX, pt.y - pressY)
                                    }
                                    onDoubleClicked: overlay.snapCorner = "center"
                                }
                            }

                            // Usage time focused today
                            Rectangle {
                                id: usagePill
                                visible: overlay.activeAppKey !== ""
                                height: 24
                                width: usageTxt.implicitWidth + 16
                                radius: 12
                                color: usageMA.containsMouse ? Pal.Palette.surfaceHover : Pal.Palette.controlFill
                                border.color: usageMA.containsMouse ? Pal.Palette.glassEdge : Pal.Palette.controlEdge
                                border.width: 1
                                Behavior on color { ColorAnimation { duration: Theme.dur(120) } }

                                Text {
                                    id: usageTxt
                                    anchors.centerIn: parent
                                    text: "Today " + Matcher.formatDuration(root.islandState ? root.islandState.currentAppUsageSec : 0)
                                    color: Pal.Palette.textSecondary
                                    font.pixelSize: Theme.fs(10.5)
                                    font.family: root.themeStore ? root.themeStore.fontFamily : "JetBrains Mono"
                                }

                                MouseArea {
                                    id: usageMA
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.WhatsThisCursor
                                    onEntered: overlay.showHeaderTip("Time focused in " + overlay.activeAppName + " today", usagePill)
                                    onExited: overlay.hideHeaderTip()
                                }
                            }

                            // Notification Snooze / Mute toggle for focused app
                            Rectangle {
                                id: snoozePill
                                visible: overlay.activeAppKey !== ""
                                activeFocusOnTab: visible
                                readonly property bool snoozed: root.islandState ? root.islandState.isAppSnoozed(overlay.activeAppKey) : false
                                height: 24
                                width: snoozeRow.implicitWidth + 16
                                radius: 12
                                color: snoozed
                                    ? Qt.rgba(overlay.effectiveAccent.r, overlay.effectiveAccent.g, overlay.effectiveAccent.b, snoozeMA.containsMouse ? 0.28 : 0.20)
                                    : (snoozeMA.containsMouse ? Pal.Palette.surfaceHover : Pal.Palette.controlFill)
                                border.color: (snoozePill.activeFocus || snoozed) ? overlay.effectiveAccent : (snoozeMA.containsMouse ? Pal.Palette.glassEdge : Pal.Palette.controlEdge)
                                border.width: snoozePill.activeFocus ? 1.5 : 1
                                Behavior on color { ColorAnimation { duration: Theme.dur(120) } }

                                function cycle() {
                                    if (!root.islandState || !overlay.activeAppKey) return
                                    const cur = root.islandState.snoozeLabel(overlay.activeAppKey)
                                    if (cur === "Active") root.islandState.snoozeApp(overlay.activeAppKey, 30)
                                    else if (cur.indexOf("Snoozed") === 0) root.islandState.snoozeApp(overlay.activeAppKey, -1)
                                    else root.islandState.snoozeApp(overlay.activeAppKey, 0)
                                }
                                Keys.onReturnPressed: cycle()
                                Keys.onSpacePressed: cycle()

                                Row {
                                    id: snoozeRow
                                    anchors.centerIn: parent
                                    spacing: 5
                                    C.Icon {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 11; height: 11
                                        kind: "bell"
                                        tint: snoozePill.snoozed ? overlay.accentHi : Pal.Palette.muted
                                    }
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: root.islandState ? root.islandState.snoozeLabel(overlay.activeAppKey) : "Active"
                                        color: snoozePill.snoozed ? overlay.accentHi : (snoozeMA.containsMouse ? Pal.Palette.text : Pal.Palette.muted)
                                        font.pixelSize: Theme.fs(10.5)
                                        font.family: root.themeStore ? root.themeStore.fontFamily : "JetBrains Mono"
                                        font.weight: Font.Medium
                                    }
                                }

                                MouseArea {
                                    id: snoozeMA
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: snoozePill.cycle()
                                    onEntered: {
                                        const cur = root.islandState ? root.islandState.snoozeLabel(overlay.activeAppKey) : "Active"
                                        const tip = cur === "Active"
                                            ? ("Notifications on for " + overlay.activeAppName + " · click to snooze 30m")
                                            : (cur.indexOf("Snoozed") === 0 ? "Click to mute permanently" : "Muted · click to re-enable notifications")
                                        overlay.showHeaderTip(tip, snoozePill)
                                    }
                                    onExited: overlay.hideHeaderTip()
                                }
                            }

                            Rectangle {
                                id: closeBtn
                                width: 28; height: 28; radius: 14
                                activeFocusOnTab: true
                                color: closeMA.containsMouse ? Pal.Palette.surfaceHover : Pal.Palette.controlFill
                                border.color: closeBtn.activeFocus ? overlay.effectiveAccent : (closeMA.containsMouse ? Pal.Palette.glassEdge : Pal.Palette.controlEdge)
                                border.width: closeBtn.activeFocus ? 1.5 : 1
                                Behavior on color { ColorAnimation { duration: Theme.dur(120) } }
                                Keys.onReturnPressed: root.closeRequested()
                                Keys.onSpacePressed: root.closeRequested()
                                C.Icon {
                                    anchors.centerIn: parent
                                    width: 12; height: 12
                                    kind: "close"
                                    tint: closeMA.containsMouse || closeBtn.activeFocus ? Pal.Palette.text : Pal.Palette.muted
                                }
                                MouseArea {
                                    id: closeMA
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.closeRequested()
                                }
                            }
                        }

                        // ── Active Firing Reminder Alert (shaking bell + action buttons) ──
                        Rectangle {
                            id: firingRemBanner
                            readonly property var rem: root.islandState ? root.islandState.firingReminder : null
                            visible: !!rem
                            Layout.fillWidth: true
                            implicitHeight: firingCol.implicitHeight + 20
                            radius: 16
                            color: Qt.rgba(overlay.effectiveAccent.r, overlay.effectiveAccent.g, overlay.effectiveAccent.b, 0.14)
                            border.color: overlay.effectiveAccent
                            border.width: 1.5

                            ColumnLayout {
                                id: firingCol
                                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 10 }
                                spacing: 8

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8

                                    C.Icon {
                                        id: ovRemBell
                                        width: 16; height: 16
                                        kind: "bell"
                                        tint: overlay.effectiveAccent
                                        transformOrigin: Item.Top

                                        SequentialAnimation {
                                            running: root.open && firingRemBanner.visible
                                            loops: Animation.Infinite
                                            onRunningChanged: if (!running) ovRemBell.rotation = 0

                                            NumberAnimation { target: ovRemBell; property: "rotation"; to: -20; duration: 60; easing.type: Easing.OutQuad }
                                            NumberAnimation { target: ovRemBell; property: "rotation"; to: 20;  duration: 90; easing.type: Easing.InOutQuad }
                                            NumberAnimation { target: ovRemBell; property: "rotation"; to: -14; duration: 85; easing.type: Easing.InOutQuad }
                                            NumberAnimation { target: ovRemBell; property: "rotation"; to: 14;  duration: 80; easing.type: Easing.InOutQuad }
                                            NumberAnimation { target: ovRemBell; property: "rotation"; to: 0;   duration: 65; easing.type: Easing.OutQuad }
                                            PauseAnimation  { duration: 650 }
                                        }
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: firingRemBanner.rem
                                            ? (firingRemBanner.rem.appName + " · " + firingRemBanner.rem.text)
                                            : ""
                                        color: Pal.Palette.text
                                        font.pixelSize: Theme.fs(12)
                                        font.family: root.themeStore ? root.themeStore.fontFamily : "JetBrains Mono"
                                        font.weight: Font.DemiBold
                                        wrapMode: Text.WordWrap
                                    }
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8

                                    Rectangle {
                                        visible: !!(firingRemBanner.rem && firingRemBanner.rem.appKey)
                                        height: 28
                                        width: focusRemLbl.implicitWidth + 22
                                        radius: 10
                                        color: focusRemMA.containsMouse ? Qt.lighter(overlay.effectiveAccent, 1.12) : overlay.effectiveAccent
                                        Text {
                                            id: focusRemLbl
                                            anchors.centerIn: parent
                                            text: firingRemBanner.rem ? ("Focus " + firingRemBanner.rem.appName) : "Focus App"
                                            color: "#1c1511"
                                            font.pixelSize: Theme.fs(11)
                                            font.family: root.themeStore ? root.themeStore.fontFamily : "JetBrains Mono"
                                            font.weight: Font.Bold
                                        }
                                        MouseArea {
                                            id: focusRemMA
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: if (root.islandState) root.islandState.dismissFiringReminder(true)
                                        }
                                    }

                                    Rectangle {
                                        height: 28
                                        width: dismissRemLbl.implicitWidth + 22
                                        radius: 10
                                        color: dismissRemMA.containsMouse ? Pal.Palette.surfaceHover : Pal.Palette.controlFill
                                        border.color: Pal.Palette.controlEdge
                                        border.width: 1
                                        Text {
                                            id: dismissRemLbl
                                            anchors.centerIn: parent
                                            text: "Done"
                                            color: Pal.Palette.text
                                            font.pixelSize: Theme.fs(11)
                                            font.family: root.themeStore ? root.themeStore.fontFamily : "JetBrains Mono"
                                            font.weight: Font.Medium
                                        }
                                        MouseArea {
                                            id: dismissRemMA
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: if (root.islandState) root.islandState.dismissFiringReminder(false)
                                        }
                                    }
                                }
                            }
                        }

                        // ── Latest Notification from Island (if recent) ───────────
                        Rectangle {
                            visible: !!(root.islandState && root.islandState.notifSummary !== "")
                            Layout.fillWidth: true
                            implicitHeight: notifBannerCol.implicitHeight + 18
                            radius: 16
                            color: Qt.rgba(Pal.Palette.accent.r, Pal.Palette.accent.g, Pal.Palette.accent.b, 0.10)
                            border.color: Qt.rgba(Pal.Palette.accent.r, Pal.Palette.accent.g, Pal.Palette.accent.b, 0.35)
                            border.width: 1

                            ColumnLayout {
                                id: notifBannerCol
                                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 9 }
                                spacing: 4

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 6
                                    C.Icon { width: 13; height: 13; kind: "bell"; tint: Pal.Palette.accent }
                                    Text {
                                        text: root.islandState ? root.islandState.notifApp : ""
                                        color: Pal.Palette.accent
                                        font.pixelSize: Theme.fs(11)
                                        font.family: root.themeStore ? root.themeStore.fontFamily : "JetBrains Mono"
                                        font.weight: Font.Bold
                                        Layout.fillWidth: true
                                        elide: Text.ElideRight
                                    }
                                    Text {
                                        text: root.islandState ? root.islandState.notifTime : ""
                                        color: Pal.Palette.muted
                                        font.pixelSize: Theme.fs(10)
                                        font.family: root.themeStore ? root.themeStore.fontFamily : "JetBrains Mono"
                                    }
                                    Rectangle {
                                        height: 24
                                        width: notifDismissTxt.implicitWidth + 14
                                        radius: 8
                                        color: notifDismissMA.containsMouse ? Pal.Palette.surfaceHover : Pal.Palette.controlFill
                                        border.color: Pal.Palette.controlEdge
                                        border.width: 1
                                        Text {
                                            id: notifDismissTxt
                                            anchors.centerIn: parent
                                            text: "Dismiss"
                                            color: notifDismissMA.containsMouse ? Pal.Palette.text : Pal.Palette.muted
                                            font.pixelSize: Theme.fs(10.5)
                                            font.family: root.themeStore ? root.themeStore.fontFamily : "JetBrains Mono"
                                        }
                                        MouseArea {
                                            id: notifDismissMA
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                if (root.islandState) root.islandState.dismissNotificationBanner()
                                            }
                                        }
                                    }
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: root.islandState ? root.islandState.notifSummary : ""
                                    color: Pal.Palette.text
                                    font.pixelSize: Theme.fs(12)
                                    font.family: root.themeStore ? root.themeStore.fontFamily : "JetBrains Mono"
                                    font.weight: Font.DemiBold
                                    wrapMode: Text.WordWrap
                                }

                                Text {
                                    visible: text !== ""
                                    Layout.fillWidth: true
                                    text: root.islandState ? root.islandState.notifBody : ""
                                    color: Pal.Palette.textSecondary
                                    font.pixelSize: Theme.fs(11)
                                    font.family: root.themeStore ? root.themeStore.fontFamily : "JetBrains Mono"
                                    wrapMode: Text.WordWrap
                                }

                                Flow {
                                    Layout.fillWidth: true
                                    spacing: 8
                                    visible: !!(root.islandState && root.islandState.notifActions && root.islandState.notifActions.length > 0)

                                    Repeater {
                                        model: root.islandState ? root.islandState.notifActions : []
                                        delegate: Rectangle {
                                            required property var modelData
                                            height: 30
                                            width: ovActText.implicitWidth + 24
                                            radius: 10
                                            color: ovActMA.containsMouse
                                                ? Qt.rgba(Pal.Palette.accent.r, Pal.Palette.accent.g, Pal.Palette.accent.b, 0.28)
                                                : Pal.Palette.controlFill
                                            border.color: ovActMA.containsMouse ? Pal.Palette.accent : Pal.Palette.controlEdge
                                            border.width: 1

                                            Text {
                                                id: ovActText
                                                anchors.centerIn: parent
                                                text: modelData.text || ""
                                                color: ovActMA.containsMouse ? overlay.accentHi : Pal.Palette.text
                                                font.pixelSize: Theme.fs(11.5)
                                                font.family: root.themeStore ? root.themeStore.fontFamily : "JetBrains Mono"
                                                font.weight: Font.DemiBold
                                            }

                                            MouseArea {
                                                id: ovActMA
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: if (root.islandState) root.islandState.invokeNotificationAction(modelData)
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // ── 2. Focused App Volume Card ────────────────────────────
                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: appAudioCol.implicitHeight + 20
                            radius: 18
                            color: Pal.Palette.surface
                            border.color: Pal.Palette.surfaceEdge
                            border.width: 1

                            ColumnLayout {
                                id: appAudioCol
                                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 10 }
                                spacing: 8

                                Repeater {
                                    model: overlay.appStreams
                                    delegate: RowLayout {
                                        id: streamRow
                                        required property var modelData
                                        readonly property var node: modelData
                                        readonly property bool muted: !!(node && node.audio && node.audio.muted)
                                        readonly property real volPct: (node && node.audio) ? Math.round(node.audio.volume * 100) : 0
                                        Layout.fillWidth: true
                                        spacing: 8

                                        Rectangle {
                                            Layout.alignment: Qt.AlignBottom
                                            width: 32; height: 32; radius: 10
                                            color: muteMA.containsMouse ? Pal.Palette.surfaceHover : Pal.Palette.controlFill
                                            border.color: muteMA.containsMouse ? Pal.Palette.glassEdge : Pal.Palette.controlEdge
                                            border.width: 1

                                            Image {
                                                anchors.centerIn: parent
                                                width: 18; height: 18
                                                opacity: streamRow.muted ? 0.45 : 1.0
                                                source: root.islandState && root.islandState.audioService
                                                    ? Quickshell.iconPath(root.islandState.audioService.appIcon(streamRow.node), "audio-x-generic")
                                                    : ""
                                                sourceSize: Qt.size(24, 24)
                                                fillMode: Image.PreserveAspectFit
                                            }

                                            MouseArea {
                                                id: muteMA
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: if (root.islandState) root.islandState.toggleStreamMute(streamRow.node)
                                            }
                                        }

                                        Ctrl.SleekSlider {
                                            Layout.fillWidth: true
                                            kind: streamRow.muted ? "mute" : (streamRow.volPct > 33 ? "volume" : "volLow")
                                            label: root.islandState && root.islandState.audioService
                                                ? root.islandState.audioService.label(streamRow.node)
                                                : overlay.activeAppName
                                            value: streamRow.muted ? 0 : streamRow.volPct
                                            muted: streamRow.muted
                                            onMoved: (v) => {
                                                if (root.islandState) root.islandState.setStreamVolume(streamRow.node, v)
                                            }
                                        }
                                    }
                                }

                                // Reconciled "no stream" / "Paused" state when focused window has no PipeWire stream
                                RowLayout {
                                    visible: overlay.appStreams.length === 0
                                    readonly property bool pausedTrackLoaded: overlay.hasPlayer && !overlay.media.playing
                                    readonly property bool mprisPlayingMatch: overlay.hasPlayer && overlay.media.playing && Matcher.mediaMatchesApp(overlay.activeAppKey, overlay.activeAppName, overlay.media.player)
                                    Layout.fillWidth: true
                                    spacing: 8

                                    C.Icon {
                                        width: 15; height: 15
                                        kind: parent.pausedTrackLoaded ? "pause" : (parent.mprisPlayingMatch ? "volume" : "mute")
                                        tint: parent.mprisPlayingMatch ? overlay.accentHi : Pal.Palette.muted
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        text: {
                                            if (parent.pausedTrackLoaded) {
                                                const who = Matcher.mediaMatchesApp(overlay.activeAppKey, overlay.activeAppName, overlay.media.player)
                                                    ? overlay.activeAppName
                                                    : (overlay.media.player || overlay.activeAppName || "Media")
                                                return who + " · Paused"
                                            }
                                            if (parent.mprisPlayingMatch) {
                                                return overlay.activeAppName + " · Playing via MPRIS"
                                            }
                                            return overlay.activeAppKey
                                                ? (overlay.activeAppName + " · no audio stream")
                                                : "No active audio stream"
                                        }
                                        color: parent.pausedTrackLoaded ? Pal.Palette.textSecondary : (parent.mprisPlayingMatch ? overlay.accentHi : Pal.Palette.muted)
                                        font.pixelSize: Theme.fs(11)
                                        font.family: root.themeStore ? root.themeStore.fontFamily : "JetBrains Mono"
                                        elide: Text.ElideRight
                                    }
                                }
                            }
                        }

                        // ── 3. MPRIS Media Controls Card ──────────────────────────
                        Rectangle {
                            id: mediaCard
                            Layout.fillWidth: true
                            implicitHeight: 88
                            radius: 18
                            color: Pal.Palette.surface
                            border.color: mediaCardHover.hovered ? Pal.Palette.glassEdge : Pal.Palette.surfaceEdge
                            border.width: 1

                            HoverHandler { id: mediaCardHover }

                            readonly property real trackPos: root.islandState ? Number(root.islandState.mediaPosSec || 0) : 0
                            readonly property real trackLen: root.islandState ? Number(root.islandState.mediaLenSec || 0) : 0
                            readonly property real progressFrac: trackLen > 0 ? Math.max(0, Math.min(1, trackPos / trackLen)) : 0

                            RowLayout {
                                anchors { fill: parent; margins: 10 }
                                spacing: 10

                                Rectangle {
                                    Layout.preferredWidth: 54
                                    Layout.preferredHeight: 54
                                    radius: 12
                                    color: Qt.rgba(overlay.effectiveAccent.r, overlay.effectiveAccent.g, overlay.effectiveAccent.b, 0.14)
                                    clip: true

                                    Image {
                                        id: artImg
                                        anchors.fill: parent
                                        source: overlay.media.art_url || ""
                                        fillMode: Image.PreserveAspectCrop
                                        asynchronous: true
                                        visible: status === Image.Ready
                                    }

                                    C.Icon {
                                        anchors.centerIn: parent
                                        width: 18; height: 18
                                        kind: "note"
                                        tint: overlay.hasPlayer ? overlay.effectiveAccent : Pal.Palette.muted
                                        visible: !artImg.visible
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 2

                                    // Clipped title container with smooth marquee on long titles
                                    Item {
                                        id: titleClip
                                        Layout.fillWidth: true
                                        implicitHeight: titleTxt.implicitHeight
                                        clip: true

                                        readonly property real overflow: Math.max(0, titleTxt.implicitWidth - width)

                                        Text {
                                            id: titleTxt
                                            x: 0
                                            text: overlay.hasPlayer ? (overlay.media.title || "Unknown track") : "Nothing playing"
                                            color: overlay.hasPlayer ? Pal.Palette.text : Pal.Palette.muted
                                            font.pixelSize: Theme.fs(13)
                                            font.family: root.themeStore ? root.themeStore.fontFamily : "JetBrains Mono"
                                            font.weight: Font.DemiBold
                                            onTextChanged: titleMarquee.restart()
                                        }

                                        SequentialAnimation {
                                            id: titleMarquee
                                            running: root.open && overlay.hasPlayer && titleClip.overflow > 4
                                            loops: Animation.Infinite
                                            onRunningChanged: if (!running) titleTxt.x = 0

                                            PauseAnimation { duration: 1500 }
                                            NumberAnimation {
                                                target: titleTxt; property: "x"
                                                to: -(titleClip.overflow + 10)
                                                duration: Math.max(1200, Math.round(titleClip.overflow * 28))
                                                easing.type: Easing.InOutSine
                                            }
                                            PauseAnimation { duration: 1500 }
                                            NumberAnimation {
                                                target: titleTxt; property: "x"
                                                to: 0
                                                duration: Math.max(900, Math.round(titleClip.overflow * 20))
                                                easing.type: Easing.InOutSine
                                            }
                                        }
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: {
                                            if (!overlay.hasPlayer) return "Hold Super + scroll on pill for media"
                                            const a = overlay.media.artist || ""
                                            const al = overlay.media.album || ""
                                            if (a && al) return a + " · " + al
                                            return a || al || (overlay.media.playing ? "Playing" : "Paused")
                                        }
                                        color: Pal.Palette.muted
                                        font.pixelSize: Theme.fs(10)
                                        font.family: root.themeStore ? root.themeStore.fontFamily : "JetBrains Mono"
                                        elide: Text.ElideRight
                                    }

                                    // Thin seek progress bar + elapsed/total time
                                    RowLayout {
                                        Layout.fillWidth: true
                                        Layout.topMargin: 2
                                        spacing: 6
                                        visible: overlay.hasPlayer

                                        Text {
                                            text: Matcher.formatMediaTime(mediaCard.trackPos)
                                            color: Pal.Palette.muted
                                            font.pixelSize: Theme.fs(9)
                                            font.family: root.themeStore ? root.themeStore.fontFamily : "JetBrains Mono"
                                        }

                                        Item {
                                            id: seekBar
                                            Layout.fillWidth: true
                                            implicitHeight: 12
                                            activeFocusOnTab: mediaCard.trackLen > 0
                                            Keys.onLeftPressed: if (root.islandState && mediaCard.trackLen > 0) root.islandState.seekMediaFraction(Math.max(0, mediaCard.progressFrac - 0.05))
                                            Keys.onRightPressed: if (root.islandState && mediaCard.trackLen > 0) root.islandState.seekMediaFraction(Math.min(1, mediaCard.progressFrac + 0.05))

                                            Rectangle {
                                                id: seekTrack
                                                anchors.verticalCenter: parent.verticalCenter
                                                width: parent.width
                                                height: seekMA.containsMouse || seekMA.pressed || seekBar.activeFocus ? 5 : 3.5
                                                radius: height / 2
                                                color: Pal.Palette.track
                                                border.color: seekBar.activeFocus ? overlay.effectiveAccent : "transparent"
                                                border.width: seekBar.activeFocus ? 1 : 0

                                                Rectangle {
                                                    height: parent.height
                                                    width: Math.max(height * 0.5, parent.width * mediaCard.progressFrac)
                                                    radius: parent.radius
                                                    color: overlay.effectiveAccent
                                                }
                                            }

                                            Rectangle {
                                                visible: mediaCard.trackLen > 0 && (seekMA.containsMouse || seekMA.pressed || seekBar.activeFocus)
                                                width: 9; height: 9; radius: 4.5
                                                anchors.verticalCenter: seekTrack.verticalCenter
                                                x: Math.max(0, Math.min(seekBar.width - width, seekBar.width * mediaCard.progressFrac - width / 2))
                                                color: Pal.Palette.text
                                                border.color: overlay.effectiveAccent
                                                border.width: 1.5
                                            }

                                            MouseArea {
                                                id: seekMA
                                                anchors.fill: parent
                                                enabled: mediaCard.trackLen > 0
                                                hoverEnabled: true
                                                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                                function _seekAt(mx) {
                                                    if (!root.islandState || seekBar.width <= 0) return
                                                    root.islandState.seekMediaFraction(Math.max(0, Math.min(1, mx / seekBar.width)))
                                                }
                                                onPressed: (ev) => _seekAt(ev.x)
                                                onPositionChanged: (ev) => { if (pressed) _seekAt(ev.x) }
                                            }
                                        }

                                        Text {
                                            text: mediaCard.trackLen > 0 ? Matcher.formatMediaTime(mediaCard.trackLen) : "--:--"
                                            color: Pal.Palette.muted
                                            font.pixelSize: Theme.fs(9)
                                            font.family: root.themeStore ? root.themeStore.fontFamily : "JetBrains Mono"
                                        }
                                    }
                                }

                                Row {
                                    spacing: 6
                                    opacity: overlay.hasPlayer ? 1.0 : 0.4

                                    Repeater {
                                        model: [
                                            { kind: "prev", act: "previous", primary: false },
                                            { kind: (overlay.media && overlay.media.playing) ? "pause" : "play", act: "play_pause", primary: true },
                                            { kind: "next", act: "next", primary: false }
                                        ]

                                        delegate: Rectangle {
                                            id: transportBtn
                                            required property var modelData
                                            activeFocusOnTab: overlay.hasPlayer
                                            implicitWidth: modelData.primary ? 42 : 34
                                            implicitHeight: modelData.primary ? 42 : 34
                                            width: implicitWidth
                                            height: implicitHeight
                                            radius: height / 2
                                            anchors.verticalCenter: parent.verticalCenter
                                            color: {
                                                if (modelData.primary) {
                                                    return btnMA.containsMouse && overlay.hasPlayer
                                                        ? Qt.lighter(overlay.effectiveAccent, 1.12)
                                                        : overlay.effectiveAccent
                                                }
                                                return btnMA.containsMouse && overlay.hasPlayer
                                                    ? Pal.Palette.surfaceHover
                                                    : Pal.Palette.controlFill
                                            }
                                            border.color: transportBtn.activeFocus
                                                ? Pal.Palette.text
                                                : (modelData.primary ? "transparent" : Pal.Palette.controlEdge)
                                            border.width: transportBtn.activeFocus ? 1.5 : (modelData.primary ? 0 : 1)
                                            scale: btnMA.pressed && overlay.hasPlayer ? 0.92 : 1.0
                                            Behavior on color { ColorAnimation { duration: Theme.dur(130) } }
                                            Behavior on scale { NumberAnimation { duration: Theme.dur(100) } }

                                            function _trigger() {
                                                if (!overlay.hasPlayer || !root.islandState) return
                                                if (modelData.act === "play_pause") root.islandState.mediaPlayPause()
                                                else if (modelData.act === "next") root.islandState.mediaNext()
                                                else if (modelData.act === "previous") root.islandState.mediaPrevious()
                                            }
                                            Keys.onReturnPressed: _trigger()
                                            Keys.onSpacePressed: _trigger()

                                            C.Icon {
                                                anchors.centerIn: parent
                                                width: modelData.primary ? 17 : 14
                                                height: modelData.primary ? 17 : 14
                                                kind: modelData.kind
                                                tint: modelData.primary ? "#1c1511" : Pal.Palette.text
                                            }

                                            MouseArea {
                                                id: btnMA
                                                anchors.fill: parent
                                                enabled: overlay.hasPlayer
                                                hoverEnabled: true
                                                cursorShape: overlay.hasPlayer ? Qt.PointingHandCursor : Qt.ArrowCursor
                                                onClicked: transportBtn._trigger()
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // ── 4. Per-App Pomodoro Card (counts only when focused) ───
                        Rectangle {
                            id: pomoCard
                            visible: overlay.activeAppKey !== ""
                            Layout.fillWidth: true
                            implicitHeight: pomoCardRow.implicitHeight + 18
                            radius: 16
                            color: Pal.Palette.surface
                            border.color: Pal.Palette.surfaceEdge
                            border.width: 1

                            readonly property var pomo: root.islandState ? root.islandState.currentPomodoro : null
                            readonly property real pomoProgress: {
                                if (!pomo || !(pomo.totalSec > 0)) return 0
                                return Math.max(0, Math.min(100, (1 - (pomo.remainingSec / pomo.totalSec)) * 100))
                            }

                            RowLayout {
                                id: pomoCardRow
                                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 9 }
                                spacing: 8

                                // Static-tick circular progress ring (repaints cleanly only once per second, zero 60fps churn)
                                Canvas {
                                    visible: !!pomoCard.pomo
                                    width: 20; height: 20
                                    property real pct: pomoCard.pomoProgress
                                    property color arcCol: (pomoCard.pomo && pomoCard.pomo.running) ? overlay.effectiveAccent : Pal.Palette.muted
                                    onPctChanged: requestPaint()
                                    onArcColChanged: requestPaint()
                                    onPaint: {
                                        const ctx = getContext("2d")
                                        ctx.reset()
                                        const cx = width / 2, cy = height / 2, r = 7.5
                                        ctx.lineWidth = 2.5
                                        ctx.lineCap = "round"
                                        ctx.strokeStyle = "rgba(255,255,255,0.18)"
                                        ctx.beginPath(); ctx.arc(cx, cy, r, 0, Math.PI * 2); ctx.stroke()
                                        ctx.strokeStyle = arcCol
                                        ctx.beginPath()
                                        ctx.arc(cx, cy, r, -Math.PI / 2, -Math.PI / 2 + Math.PI * 2 * Math.min(100, Math.max(0, pct)) / 100)
                                        ctx.stroke()
                                    }
                                }

                                Text {
                                    text: "Pomodoro"
                                    color: Pal.Palette.textSecondary
                                    font.pixelSize: Theme.fs(11)
                                    font.family: root.themeStore ? root.themeStore.fontFamily : "JetBrains Mono"
                                    font.weight: Font.DemiBold
                                }

                                Text {
                                    Layout.fillWidth: true
                                    readonly property var p: pomoCard.pomo
                                    text: p
                                        ? (Matcher.formatClock(p.remainingSec) + (p.running ? (" · counts only in " + overlay.activeAppName) : (" · paused · " + overlay.activeAppName + " only")))
                                        : "Counts only while " + overlay.activeAppName + " is active"
                                    color: (p && p.running) ? overlay.accentHi : Pal.Palette.muted
                                    font.pixelSize: Theme.fs(10.5)
                                    font.family: root.themeStore ? root.themeStore.fontFamily : "JetBrains Mono"
                                    elide: Text.ElideRight
                                }

                                Rectangle {
                                    id: pomoToggleBtn
                                    activeFocusOnTab: visible
                                    height: 28
                                    width: Math.max(54, pomoBtnTxt.implicitWidth + 22)
                                    radius: 14
                                    color: Qt.rgba(overlay.effectiveAccent.r, overlay.effectiveAccent.g, overlay.effectiveAccent.b, pomoBtnMA.containsMouse ? 0.30 : 0.20)
                                    border.color: pomoToggleBtn.activeFocus ? Pal.Palette.text : overlay.effectiveAccent
                                    border.width: pomoToggleBtn.activeFocus ? 1.5 : 1
                                    Behavior on color { ColorAnimation { duration: Theme.dur(120) } }

                                    Keys.onReturnPressed: if (root.islandState) root.islandState.togglePomodoro(overlay.activeAppKey)
                                    Keys.onSpacePressed: if (root.islandState) root.islandState.togglePomodoro(overlay.activeAppKey)

                                    Text {
                                        id: pomoBtnTxt
                                        anchors.centerIn: parent
                                        readonly property var p: pomoCard.pomo
                                        text: p ? (p.running ? "Pause" : "Resume") : "25m"
                                        color: overlay.accentHi
                                        font.pixelSize: Theme.fs(11)
                                        font.family: root.themeStore ? root.themeStore.fontFamily : "JetBrains Mono"
                                        font.weight: Font.Bold
                                    }

                                    MouseArea {
                                        id: pomoBtnMA
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: if (root.islandState) root.islandState.togglePomodoro(overlay.activeAppKey)
                                    }
                                }

                                Rectangle {
                                    id: pomoResetBtn
                                    visible: !!pomoCard.pomo
                                    activeFocusOnTab: visible
                                    width: 28; height: 28; radius: 14
                                    color: resetPomoMA.containsMouse ? Pal.Palette.surfaceHover : Pal.Palette.controlFill
                                    border.color: pomoResetBtn.activeFocus ? overlay.effectiveAccent : Pal.Palette.controlEdge
                                    border.width: pomoResetBtn.activeFocus ? 1.5 : 1
                                    Behavior on color { ColorAnimation { duration: Theme.dur(120) } }

                                    Keys.onReturnPressed: if (root.islandState) root.islandState.resetPomodoro(overlay.activeAppKey)
                                    Keys.onSpacePressed: if (root.islandState) root.islandState.resetPomodoro(overlay.activeAppKey)

                                    C.Icon {
                                        anchors.centerIn: parent
                                        width: 13; height: 13
                                        kind: "restart"
                                        tint: resetPomoMA.containsMouse || pomoResetBtn.activeFocus ? Pal.Palette.text : Pal.Palette.muted
                                    }
                                    MouseArea {
                                        id: resetPomoMA
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: if (root.islandState) root.islandState.resetPomodoro(overlay.activeAppKey)
                                    }
                                }
                            }
                        }

                        // ── 5. Per-App Reminders Card ─────────────────────────────
                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: remCol.implicitHeight + 20
                            radius: 18
                            color: Pal.Palette.surface
                            border.color: Pal.Palette.surfaceEdge
                            border.width: 1

                            ColumnLayout {
                                id: remCol
                                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 10 }
                                spacing: 8

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 6

                                    C.Icon {
                                        width: 13; height: 13
                                        kind: "bell"
                                        tint: overlay.effectiveAccent
                                    }

                                    Text {
                                        text: overlay.reminderScope === "app" && overlay.activeAppKey
                                            ? ("Reminders · " + overlay.activeAppName)
                                            : "All Reminders"
                                        color: Pal.Palette.text
                                        font.pixelSize: Theme.fs(12)
                                        font.family: root.themeStore ? root.themeStore.fontFamily : "JetBrains Mono"
                                        font.weight: Font.DemiBold
                                        Layout.fillWidth: true
                                        elide: Text.ElideRight
                                    }

                                    Row {
                                        spacing: 4
                                        Repeater {
                                            model: [
                                                { id: "app", label: "This App" },
                                                { id: "all", label: "All" }
                                            ]
                                            delegate: Rectangle {
                                                id: scopeTabBtn
                                                required property var modelData
                                                activeFocusOnTab: true
                                                readonly property bool active: overlay.reminderScope === modelData.id
                                                height: 26
                                                width: tabLbl.implicitWidth + 18
                                                radius: 13
                                                color: active
                                                    ? Qt.rgba(overlay.effectiveAccent.r, overlay.effectiveAccent.g, overlay.effectiveAccent.b, scopeTabMA.containsMouse ? 0.28 : 0.20)
                                                    : (scopeTabMA.containsMouse ? Pal.Palette.surfaceHover : Pal.Palette.controlFill)
                                                border.color: scopeTabBtn.activeFocus ? Pal.Palette.text : (active ? overlay.effectiveAccent : (scopeTabMA.containsMouse ? Pal.Palette.glassEdge : Pal.Palette.controlEdge))
                                                border.width: scopeTabBtn.activeFocus ? 1.5 : 1
                                                Behavior on color { ColorAnimation { duration: Theme.dur(120) } }

                                                Keys.onReturnPressed: overlay.reminderScope = modelData.id
                                                Keys.onSpacePressed: overlay.reminderScope = modelData.id

                                                Text {
                                                    id: tabLbl
                                                    anchors.centerIn: parent
                                                    text: modelData.label
                                                    color: active ? overlay.accentHi : (scopeTabMA.containsMouse ? Pal.Palette.text : Pal.Palette.muted)
                                                    font.pixelSize: Theme.fs(10.5)
                                                    font.family: root.themeStore ? root.themeStore.fontFamily : "JetBrains Mono"
                                                    font.weight: Font.DemiBold
                                                }

                                                MouseArea {
                                                    id: scopeTabMA
                                                    anchors.fill: parent
                                                    hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: overlay.reminderScope = modelData.id
                                                }
                                            }
                                        }
                                    }
                                }

                                // Add reminder input (supports natural-language "in 20 min stretch" or Step 2 time picker)
                                readonly property var quickParsed: Matcher.parseQuickReminder(reminderInput.text, Date.now())

                                Rectangle {
                                    Layout.fillWidth: true
                                    implicitHeight: 36
                                    radius: 11
                                    color: Pal.Palette.controlFill
                                    border.color: reminderInput.activeFocus ? overlay.effectiveAccent : (addRemHover.hovered ? Pal.Palette.glassEdge : Pal.Palette.controlEdge)
                                    border.width: reminderInput.activeFocus ? 1.5 : 1
                                    Behavior on border.color { ColorAnimation { duration: Theme.dur(140) } }

                                    HoverHandler { id: addRemHover }

                                    RowLayout {
                                        anchors { fill: parent; leftMargin: 10; rightMargin: 5 }
                                        spacing: 6

                                        TextInput {
                                            id: reminderInput
                                            Layout.fillWidth: true
                                            color: Pal.Palette.text
                                            font.pixelSize: Theme.fs(12)
                                            font.family: root.themeStore ? root.themeStore.fontFamily : "JetBrains Mono"
                                            verticalAlignment: TextInput.AlignVCenter
                                            clip: true
                                            Keys.onReturnPressed: overlay._submitQuickOrNext()
                                            Keys.onEnterPressed: overlay._submitQuickOrNext()

                                            Text {
                                                anchors.fill: parent
                                                verticalAlignment: Text.AlignVCenter
                                                visible: !reminderInput.text && !reminderInput.activeFocus
                                                text: overlay.activeAppKey
                                                    ? ("Remind about " + overlay.activeAppName + " (e.g. in 20 min …)")
                                                    : "Add a reminder (e.g. in 20 min …)…"
                                                color: Pal.Palette.muted
                                                font: reminderInput.font
                                                elide: Text.ElideRight
                                            }
                                        }

                                        Rectangle {
                                            id: plusBtn
                                            activeFocusOnTab: true
                                            width: 26; height: 26; radius: 8
                                            readonly property bool hasText: reminderInput.text.trim() !== ""
                                            color: hasText
                                                ? (plusMA.containsMouse ? Qt.lighter(overlay.effectiveAccent, 1.12) : overlay.effectiveAccent)
                                                : (plusMA.containsMouse ? Pal.Palette.surfaceHover : Pal.Palette.controlFill)
                                            border.color: plusBtn.activeFocus ? Pal.Palette.text : (hasText ? "transparent" : Pal.Palette.controlEdge)
                                            border.width: plusBtn.activeFocus ? 1.5 : (hasText ? 0 : 1)
                                            Behavior on color { ColorAnimation { duration: Theme.dur(120) } }

                                            Keys.onReturnPressed: overlay._submitQuickOrNext()
                                            Keys.onSpacePressed: overlay._submitQuickOrNext()

                                            C.Icon {
                                                anchors.centerIn: parent
                                                width: 12; height: 12
                                                kind: "plus"
                                                tint: plusBtn.hasText ? "#1c1511" : (plusMA.containsMouse ? Pal.Palette.text : Pal.Palette.muted)
                                            }

                                            MouseArea {
                                                id: plusMA
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: overlay._submitQuickOrNext()
                                            }
                                        }
                                    }
                                }

                                // Quick natural-language parse hint (only appears while typing e.g. "in 20 min stretch")
                                Text {
                                    visible: overlay.reminderStep === "text" && !!remCol.quickParsed
                                    Layout.fillWidth: true
                                    text: remCol.quickParsed
                                        ? ("Press Enter to add: " + remCol.quickParsed.label + " · " + remCol.quickParsed.text)
                                        : ""
                                    color: overlay.accentHi
                                    font.pixelSize: Theme.fs(10)
                                    font.family: root.themeStore ? root.themeStore.fontFamily : "JetBrains Mono"
                                    elide: Text.ElideRight
                                }

                                // Step 2: time (HH : MM), Enter saves, Up/Down nudge, Esc goes back to the text.
                                RowLayout {
                                    Layout.fillWidth: true
                                    visible: overlay.reminderStep === "time"
                                    spacing: 6

                                    Text {
                                        text: "Remind at"
                                        color: Pal.Palette.muted
                                        font.pixelSize: Theme.fs(10)
                                        font.family: root.themeStore ? root.themeStore.fontFamily : "JetBrains Mono"
                                    }

                                    Rectangle {
                                        width: 40; height: 28; radius: 8
                                        color: hourField.activeFocus ? Qt.rgba(overlay.effectiveAccent.r, overlay.effectiveAccent.g, overlay.effectiveAccent.b, 0.16) : Pal.Palette.controlFill
                                        border.color: hourField.activeFocus ? overlay.effectiveAccent : Pal.Palette.controlEdge
                                        border.width: hourField.activeFocus ? 1.5 : 1
                                        TextInput {
                                            id: hourField
                                            anchors.fill: parent
                                            horizontalAlignment: TextInput.AlignHCenter
                                            verticalAlignment: TextInput.AlignVCenter
                                            color: Pal.Palette.text
                                            font.pixelSize: Theme.fs(12)
                                            font.family: root.themeStore ? root.themeStore.fontFamily : "JetBrains Mono"
                                            validator: IntValidator { bottom: 0; top: 23 }
                                            inputMethodHints: Qt.ImhDigitsOnly
                                            Keys.onReturnPressed: overlay._saveTimed()
                                            Keys.onEnterPressed: overlay._saveTimed()
                                            Keys.onUpPressed: overlay._nudge(hourField, 1, 23)
                                            Keys.onDownPressed: overlay._nudge(hourField, -1, 23)
                                            Keys.onTabPressed: minuteField.forceActiveFocus()
                                            Keys.onEscapePressed: (event) => { overlay.reminderStep = "text"; reminderInput.forceActiveFocus(); event.accepted = true }
                                            onActiveFocusChanged: if (activeFocus) selectAll()
                                        }
                                    }

                                    Text {
                                        text: ":"
                                        color: Pal.Palette.muted
                                        font.pixelSize: Theme.fs(12)
                                        font.family: root.themeStore ? root.themeStore.fontFamily : "JetBrains Mono"
                                    }

                                    Rectangle {
                                        width: 40; height: 28; radius: 8
                                        color: minuteField.activeFocus ? Qt.rgba(overlay.effectiveAccent.r, overlay.effectiveAccent.g, overlay.effectiveAccent.b, 0.16) : Pal.Palette.controlFill
                                        border.color: minuteField.activeFocus ? overlay.effectiveAccent : Pal.Palette.controlEdge
                                        border.width: minuteField.activeFocus ? 1.5 : 1
                                        TextInput {
                                            id: minuteField
                                            anchors.fill: parent
                                            horizontalAlignment: TextInput.AlignHCenter
                                            verticalAlignment: TextInput.AlignVCenter
                                            color: Pal.Palette.text
                                            font.pixelSize: Theme.fs(12)
                                            font.family: root.themeStore ? root.themeStore.fontFamily : "JetBrains Mono"
                                            validator: IntValidator { bottom: 0; top: 59 }
                                            inputMethodHints: Qt.ImhDigitsOnly
                                            Keys.onReturnPressed: overlay._saveTimed()
                                            Keys.onEnterPressed: overlay._saveTimed()
                                            Keys.onUpPressed: overlay._nudge(minuteField, 1, 59)
                                            Keys.onDownPressed: overlay._nudge(minuteField, -1, 59)
                                            Keys.onTabPressed: hourField.forceActiveFocus()
                                            Keys.onEscapePressed: (event) => { overlay.reminderStep = "text"; reminderInput.forceActiveFocus(); event.accepted = true }
                                            onActiveFocusChanged: if (activeFocus) selectAll()
                                        }
                                    }

                                    Item { Layout.fillWidth: true }

                                    // "On return" saves the same text as a return reminder instead of a time.
                                    Rectangle {
                                        id: retBtn
                                        activeFocusOnTab: overlay.reminderStep === "time"
                                        height: 28
                                        width: retLbl.implicitWidth + 18
                                        radius: 9
                                        color: retMA.containsMouse ? Pal.Palette.surfaceHover : Pal.Palette.controlFill
                                        border.color: retBtn.activeFocus ? overlay.effectiveAccent : (retMA.containsMouse ? Pal.Palette.glassEdge : Pal.Palette.controlEdge)
                                        border.width: retBtn.activeFocus ? 1.5 : 1
                                        Behavior on color { ColorAnimation { duration: Theme.dur(120) } }
                                        Keys.onReturnPressed: overlay._saveOnReturn()
                                        Keys.onSpacePressed: overlay._saveOnReturn()
                                        Text {
                                            id: retLbl
                                            anchors.centerIn: parent
                                            text: "On return"
                                            color: retMA.containsMouse ? Pal.Palette.text : Pal.Palette.muted
                                            font.pixelSize: Theme.fs(10.5)
                                            font.family: root.themeStore ? root.themeStore.fontFamily : "JetBrains Mono"
                                        }
                                        MouseArea {
                                            id: retMA
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: overlay._saveOnReturn()
                                        }
                                    }

                                    Rectangle {
                                        id: setBtn
                                        activeFocusOnTab: overlay.reminderStep === "time"
                                        height: 28
                                        width: Math.max(46, saveLbl.implicitWidth + 18)
                                        radius: 9
                                        color: setMA.containsMouse ? Qt.lighter(overlay.effectiveAccent, 1.12) : overlay.effectiveAccent
                                        border.color: setBtn.activeFocus ? Pal.Palette.text : "transparent"
                                        border.width: setBtn.activeFocus ? 1.5 : 0
                                        Behavior on color { ColorAnimation { duration: Theme.dur(120) } }
                                        Keys.onReturnPressed: overlay._saveTimed()
                                        Keys.onSpacePressed: overlay._saveTimed()
                                        Text {
                                            id: saveLbl
                                            anchors.centerIn: parent
                                            text: "Set"
                                            color: "#1c1511"
                                            font.pixelSize: Theme.fs(10.5)
                                            font.weight: Font.Bold
                                            font.family: root.themeStore ? root.themeStore.fontFamily : "JetBrains Mono"
                                        }
                                        MouseArea {
                                            id: setMA
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: overlay._saveTimed()
                                        }
                                    }
                                }

                                Text {
                                    visible: overlay.visibleReminders.length === 0
                                    Layout.fillWidth: true
                                    text: overlay.reminderScope === "app" && overlay.activeAppKey
                                        ? ("No reminders for " + overlay.activeAppName + " yet")
                                        : "No reminders saved yet"
                                    color: Pal.Palette.muted
                                    font.pixelSize: Theme.fs(11)
                                    font.family: root.themeStore ? root.themeStore.fontFamily : "JetBrains Mono"
                                }

                                Flickable {
                                    visible: overlay.visibleReminders.length > 0
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: Math.min(170, remListCol.implicitHeight)
                                    contentHeight: remListCol.implicitHeight
                                    clip: true

                                    ColumnLayout {
                                        id: remListCol
                                        width: parent.width
                                        spacing: 4

                                        Repeater {
                                            model: overlay.visibleReminders
                                            delegate: Rectangle {
                                                required property var modelData
                                                Layout.fillWidth: true
                                                implicitHeight: Math.max(34, remText.implicitHeight + 12)
                                                radius: 10
                                                color: remHover.hovered ? Pal.Palette.surfaceHover : "transparent"
                                                border.color: Pal.Palette.surfaceEdge
                                                border.width: 1
                                                Behavior on color { ColorAnimation { duration: Theme.dur(110) } }

                                                HoverHandler { id: remHover }

                                                RowLayout {
                                                    anchors { fill: parent; leftMargin: 8; rightMargin: 6 }
                                                    spacing: 8

                                                    Rectangle {
                                                        id: remCheckBtn
                                                        activeFocusOnTab: true
                                                        width: 18; height: 18; radius: 9
                                                        color: modelData.done ? overlay.effectiveAccent : (remCheckMA.containsMouse ? Pal.Palette.surfaceHover : "transparent")
                                                        border.color: remCheckBtn.activeFocus ? Pal.Palette.text : (modelData.done || remCheckMA.containsMouse ? overlay.effectiveAccent : Pal.Palette.muted)
                                                        border.width: remCheckBtn.activeFocus ? 2 : 1.5
                                                        Behavior on color { ColorAnimation { duration: Theme.dur(110) } }
                                                        Keys.onReturnPressed: if (root.islandState) root.islandState.toggleReminderDone(modelData.id)
                                                        Keys.onSpacePressed: if (root.islandState) root.islandState.toggleReminderDone(modelData.id)
                                                        C.Icon {
                                                            anchors.centerIn: parent
                                                            width: 10; height: 10
                                                            kind: "check"
                                                            tint: "#1c1511"
                                                            visible: modelData.done
                                                        }
                                                        MouseArea {
                                                            id: remCheckMA
                                                            anchors.fill: parent
                                                            anchors.margins: -4
                                                            hoverEnabled: true
                                                            cursorShape: Qt.PointingHandCursor
                                                            onClicked: if (root.islandState) root.islandState.toggleReminderDone(modelData.id)
                                                        }
                                                    }

                                                    Text {
                                                        id: remText
                                                        Layout.fillWidth: true
                                                        text: modelData.text
                                                        color: modelData.done ? Pal.Palette.muted : Pal.Palette.text
                                                        font.pixelSize: Theme.fs(11)
                                                        font.family: root.themeStore ? root.themeStore.fontFamily : "JetBrains Mono"
                                                        font.strikeout: modelData.done
                                                        wrapMode: Text.WordWrap
                                                    }

                                                    Rectangle {
                                                        height: 21
                                                        width: kindLbl.implicitWidth + 12
                                                        radius: 7
                                                        color: kindMA.containsMouse ? Pal.Palette.surfaceHover : Pal.Palette.controlFill
                                                        border.color: kindMA.containsMouse ? Pal.Palette.glassEdge : Pal.Palette.controlEdge
                                                        border.width: 1
                                                        Text {
                                                            id: kindLbl
                                                            anchors.centerIn: parent
                                                            text: {
                                                                if (overlay.reminderScope === "all") return modelData.appName
                                                                if (modelData.kind === "return") return "on return"
                                                                if (modelData.kind === "timed" && !modelData.done) {
                                                                    const mins = Math.max(1, Math.ceil((modelData.dueAt - Date.now()) / 60000))
                                                                    return mins + "m"
                                                                }
                                                                return "timed"
                                                            }
                                                            color: kindMA.containsMouse ? Pal.Palette.text : Pal.Palette.muted
                                                            font.pixelSize: Theme.fs(9.5)
                                                            font.family: root.themeStore ? root.themeStore.fontFamily : "JetBrains Mono"
                                                        }
                                                        MouseArea {
                                                            id: kindMA
                                                            anchors.fill: parent
                                                            hoverEnabled: true
                                                            cursorShape: Qt.PointingHandCursor
                                                            onClicked: if (root.islandState && modelData.appKey) root.islandState.focusAppWindow(modelData.appKey)
                                                        }
                                                    }

                                                    Rectangle {
                                                        width: 24; height: 24; radius: 8
                                                        color: delMA.containsMouse ? "#33f87171" : "transparent"
                                                        C.Icon {
                                                            anchors.centerIn: parent
                                                            width: 10; height: 10
                                                            kind: "close"
                                                            tint: delMA.containsMouse ? Pal.Palette.danger : Pal.Palette.muted
                                                        }
                                                        MouseArea {
                                                            id: delMA
                                                            anchors.fill: parent
                                                            hoverEnabled: true
                                                            cursorShape: Qt.PointingHandCursor
                                                            onClicked: if (root.islandState) root.islandState.removeReminder(modelData.id)
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }

                                RowLayout {
                                    visible: overlay.hasDoneReminders
                                    Layout.fillWidth: true
                                    Item { Layout.fillWidth: true }
                                    Rectangle {
                                        height: 24
                                        width: clearDoneTxt.implicitWidth + 16
                                        radius: 8
                                        color: clearDoneMA.containsMouse ? Pal.Palette.surfaceHover : Pal.Palette.controlFill
                                        border.color: Pal.Palette.controlEdge
                                        border.width: 1
                                        Text {
                                            id: clearDoneTxt
                                            anchors.centerIn: parent
                                            text: "Clear completed"
                                            color: clearDoneMA.containsMouse ? overlay.accentHi : Pal.Palette.muted
                                            font.pixelSize: Theme.fs(10.5)
                                            font.family: root.themeStore ? root.themeStore.fontFamily : "JetBrains Mono"
                                        }
                                        MouseArea {
                                            id: clearDoneMA
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                if (root.islandState) {
                                                    root.islandState.clearDoneReminders(overlay.reminderScope === "all" ? "" : overlay.activeAppKey)
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
