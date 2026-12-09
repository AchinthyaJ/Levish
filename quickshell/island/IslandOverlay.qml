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
        anchors { top: !root.atBottom; bottom: root.atBottom }
        margins { top: root.floating ? 10 : 0; bottom: root.floating ? 10 : 0 }
        implicitWidth: root.bodyW + 2 * root.flt
        implicitHeight: Math.min(640, cardCol.implicitHeight + 28 + root.flt)
        color: "transparent"
        exclusiveZone: 0
        WlrLayershell.namespace: "levish-island"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
        visible: root.open || body.opacity > 0.01

        property string reminderStep: "text"      // "text" (type it) | "time" (set HH:MM)
        property string reminderScope: "app"      // "app" | "all"
        readonly property bool typing: reminderInput.activeFocus || hourField.activeFocus || minuteField.activeFocus

        Connections {
            target: root
            function onOpenChanged() {
                if (root.open) {
                    overlay.reminderScope = overlay.activeAppKey !== "" ? "app" : "all"
                    keyScope.forceActiveFocus()
                } else {
                    overlay.reminderStep = "text"
                }
            }
        }

        function _pad2(n) { return (n < 10 ? "0" : "") + n }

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
                    origin.y: root.atBottom ? body.height : 0
                    xScale: root.open ? 1.0 : Math.max(0.2, root.anchorWidth / (root.bodyW + 2 * root.flt))
                    yScale: root.open ? 1.0 : 0.2
                    Behavior on xScale { NumberAnimation { duration: Theme.dur(300); easing.type: Easing.OutCubic } }
                    Behavior on yScale { NumberAnimation { duration: Theme.dur(300); easing.type: Easing.OutCubic } }
                }

                // Islands mode: rounded glass card. Unified mode: concave-fillet DropShape growing out of the pill/bar.
                Rectangle {
                    visible: root.floating
                    anchors.fill: parent
                    radius: 22
                    color: Pal.Palette.glass
                    border.color: Pal.Palette.glassEdge
                    border.width: 1
                }

                Canvas {
                    visible: !root.floating
                    anchors.fill: parent
                    property real fillet: root.flt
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

                Flickable {
                    anchors {
                        left: parent.left; right: parent.right; top: parent.top; bottom: parent.bottom
                        leftMargin: root.flt + 14; rightMargin: root.flt + 14
                        topMargin: root.atBottom ? 14 : (root.flt + 10)
                        bottomMargin: root.atBottom ? (root.flt + 10) : 14
                    }
                    contentHeight: cardCol.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    ColumnLayout {
                        id: cardCol
                        width: parent.width
                        spacing: 10

                        // ── 1. Header: Active App + Usage Today + Snooze + Close ──
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Rectangle {
                                width: 7; height: 7; radius: 3.5
                                color: Pal.Palette.accent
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

                            // Usage time focused today
                            Rectangle {
                                visible: overlay.activeAppKey !== ""
                                height: 20
                                width: usageTxt.implicitWidth + 14
                                radius: 10
                                color: Pal.Palette.controlFill
                                border.color: Pal.Palette.controlEdge
                                border.width: 1

                                Text {
                                    id: usageTxt
                                    anchors.centerIn: parent
                                    text: "Today " + Matcher.formatDuration(root.islandState ? root.islandState.currentAppUsageSec : 0)
                                    color: Pal.Palette.textSecondary
                                    font.pixelSize: Theme.fs(10)
                                    font.family: root.themeStore ? root.themeStore.fontFamily : "JetBrains Mono"
                                }
                            }

                            // Notification Snooze / Mute toggle for focused app
                            Rectangle {
                                visible: overlay.activeAppKey !== ""
                                readonly property bool snoozed: root.islandState ? root.islandState.isAppSnoozed(overlay.activeAppKey) : false
                                height: 20
                                width: snoozeRow.implicitWidth + 12
                                radius: 10
                                color: snoozed
                                    ? Qt.rgba(Pal.Palette.accent.r, Pal.Palette.accent.g, Pal.Palette.accent.b, 0.20)
                                    : (snoozeMA.containsMouse ? Pal.Palette.surfaceHover : Pal.Palette.controlFill)
                                border.color: snoozed ? Pal.Palette.accent : Pal.Palette.controlEdge
                                border.width: 1

                                Row {
                                    id: snoozeRow
                                    anchors.centerIn: parent
                                    spacing: 4
                                    C.Icon {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 10; height: 10
                                        kind: "bell"
                                        tint: parent.parent.snoozed ? Pal.Palette.accent : Pal.Palette.muted
                                    }
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: root.islandState ? root.islandState.snoozeLabel(overlay.activeAppKey) : "Active"
                                        color: parent.parent.snoozed ? Pal.Palette.accent : Pal.Palette.muted
                                        font.pixelSize: Theme.fs(10)
                                        font.family: root.themeStore ? root.themeStore.fontFamily : "JetBrains Mono"
                                        font.weight: Font.Medium
                                    }
                                }

                                MouseArea {
                                    id: snoozeMA
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (!root.islandState || !overlay.activeAppKey) return
                                        const cur = root.islandState.snoozeLabel(overlay.activeAppKey)
                                        if (cur === "Active") root.islandState.snoozeApp(overlay.activeAppKey, 30)
                                        else if (cur.indexOf("Snoozed") === 0) root.islandState.snoozeApp(overlay.activeAppKey, -1)
                                        else root.islandState.snoozeApp(overlay.activeAppKey, 0)
                                    }
                                }
                            }

                            Rectangle {
                                width: 22; height: 22; radius: 11
                                color: closeMA.containsMouse ? Pal.Palette.surfaceHover : "transparent"
                                C.Icon {
                                    anchors.centerIn: parent
                                    width: 11; height: 11
                                    kind: "close"
                                    tint: closeMA.containsMouse ? Pal.Palette.text : Pal.Palette.muted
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
                                    Text {
                                        text: "Dismiss"
                                        color: notifDismissMA.containsMouse ? Pal.Palette.text : Pal.Palette.muted
                                        font.pixelSize: Theme.fs(10)
                                        font.family: root.themeStore ? root.themeStore.fontFamily : "JetBrains Mono"
                                        MouseArea {
                                            id: notifDismissMA
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                if (!root.islandState) return
                                                root.islandState.dismissNotificationBanner()
                                                root.islandState.notifSummary = ""
                                                root.islandState.notifBody = ""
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
                                            width: 28; height: 28; radius: 9
                                            color: muteMA.containsMouse ? Pal.Palette.surfaceHover : Pal.Palette.controlFill
                                            border.color: Pal.Palette.controlEdge; border.width: 1

                                            Image {
                                                anchors.centerIn: parent
                                                width: 16; height: 16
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

                                // Muted "no audio" state when focused window has no active stream
                                RowLayout {
                                    visible: overlay.appStreams.length === 0
                                    Layout.fillWidth: true
                                    spacing: 8

                                    C.Icon {
                                        width: 15; height: 15
                                        kind: "mute"
                                        tint: Pal.Palette.muted
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        text: overlay.activeAppKey
                                            ? (overlay.activeAppName + " · no audio stream")
                                            : "No active audio stream"
                                        color: Pal.Palette.muted
                                        font.pixelSize: Theme.fs(11)
                                        font.family: root.themeStore ? root.themeStore.fontFamily : "JetBrains Mono"
                                        elide: Text.ElideRight
                                    }
                                }
                            }
                        }

                        // ── 3. MPRIS Media Controls Card ──────────────────────────
                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 78
                            radius: 18
                            color: Pal.Palette.surface
                            border.color: Pal.Palette.surfaceEdge
                            border.width: 1

                            RowLayout {
                                anchors { fill: parent; margins: 10 }
                                spacing: 10

                                Rectangle {
                                    Layout.preferredWidth: 54
                                    Layout.preferredHeight: 54
                                    radius: 12
                                    color: Qt.rgba(Pal.Palette.accent.r, Pal.Palette.accent.g, Pal.Palette.accent.b, 0.14)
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
                                        tint: overlay.hasPlayer ? Pal.Palette.accent : Pal.Palette.muted
                                        visible: !artImg.visible
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 2

                                    Text {
                                        Layout.fillWidth: true
                                        text: overlay.hasPlayer ? (overlay.media.title || "Unknown track") : "Nothing playing"
                                        color: overlay.hasPlayer ? Pal.Palette.text : Pal.Palette.muted
                                        font.pixelSize: Theme.fs(13)
                                        font.family: root.themeStore ? root.themeStore.fontFamily : "JetBrains Mono"
                                        font.weight: Font.DemiBold
                                        elide: Text.ElideRight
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
                                }

                                Row {
                                    spacing: 4
                                    opacity: overlay.hasPlayer ? 1.0 : 0.4

                                    Repeater {
                                        model: [
                                            { kind: "prev", act: "previous", primary: false },
                                            { kind: (overlay.media && overlay.media.playing) ? "pause" : "play", act: "play_pause", primary: true },
                                            { kind: "next", act: "next", primary: false }
                                        ]

                                        delegate: Rectangle {
                                            required property var modelData
                                            implicitWidth: modelData.primary ? 34 : 28
                                            implicitHeight: modelData.primary ? 34 : 28
                                            width: implicitWidth
                                            height: implicitHeight
                                            radius: height / 2
                                            anchors.verticalCenter: parent.verticalCenter
                                            color: {
                                                if (modelData.primary) {
                                                    return btnMA.containsMouse && overlay.hasPlayer
                                                        ? Qt.lighter(Pal.Palette.accent, 1.12)
                                                        : Pal.Palette.accent
                                                }
                                                return btnMA.containsMouse && overlay.hasPlayer
                                                    ? Pal.Palette.surfaceHover
                                                    : "transparent"
                                            }
                                            scale: btnMA.pressed && overlay.hasPlayer ? 0.92 : 1.0
                                            Behavior on color { ColorAnimation { duration: Theme.dur(130) } }
                                            Behavior on scale { NumberAnimation { duration: Theme.dur(100) } }

                                            C.Icon {
                                                anchors.centerIn: parent
                                                width: modelData.primary ? 14 : 12
                                                height: modelData.primary ? 14 : 12
                                                kind: modelData.kind
                                                tint: modelData.primary ? "#1c1511" : Pal.Palette.text
                                            }

                                            MouseArea {
                                                id: btnMA
                                                anchors.fill: parent
                                                enabled: overlay.hasPlayer
                                                hoverEnabled: true
                                                cursorShape: overlay.hasPlayer ? Qt.PointingHandCursor : Qt.ArrowCursor
                                                onClicked: {
                                                    if (!root.islandState) return
                                                    if (modelData.act === "play_pause") root.islandState.mediaPlayPause()
                                                    else if (modelData.act === "next") root.islandState.mediaNext()
                                                    else if (modelData.act === "previous") root.islandState.mediaPrevious()
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // ── 4. Per-App Pomodoro Card (counts only when focused) ───
                        Rectangle {
                            visible: overlay.activeAppKey !== ""
                            Layout.fillWidth: true
                            implicitHeight: pomoCardRow.implicitHeight + 18
                            radius: 16
                            color: Pal.Palette.surface
                            border.color: Pal.Palette.surfaceEdge
                            border.width: 1

                            readonly property var pomo: root.islandState ? root.islandState.currentPomodoro : null

                            RowLayout {
                                id: pomoCardRow
                                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 9 }
                                spacing: 8

                                Text {
                                    text: "Pomodoro"
                                    color: Pal.Palette.textSecondary
                                    font.pixelSize: Theme.fs(11)
                                    font.family: root.themeStore ? root.themeStore.fontFamily : "JetBrains Mono"
                                    font.weight: Font.DemiBold
                                }

                                Text {
                                    Layout.fillWidth: true
                                    readonly property var p: parent.parent.pomo
                                    text: p
                                        ? (Matcher.formatClock(p.remainingSec) + (p.running ? " · active while focused" : " · paused"))
                                        : "Counts only in " + overlay.activeAppName
                                    color: (p && p.running) ? Pal.Palette.accent : Pal.Palette.muted
                                    font.pixelSize: Theme.fs(11)
                                    font.family: root.themeStore ? root.themeStore.fontFamily : "JetBrains Mono"
                                    elide: Text.ElideRight
                                }

                                Rectangle {
                                    height: 22
                                    width: pomoBtnTxt.implicitWidth + 14
                                    radius: 11
                                    color: Qt.rgba(Pal.Palette.accent.r, Pal.Palette.accent.g, Pal.Palette.accent.b, 0.2)
                                    border.color: Pal.Palette.accent
                                    border.width: 1

                                    Text {
                                        id: pomoBtnTxt
                                        anchors.centerIn: parent
                                        readonly property var p: parent.parent.parent.pomo
                                        text: p ? (p.running ? "Pause" : "Resume") : "25m"
                                        color: Pal.Palette.accent
                                        font.pixelSize: Theme.fs(10)
                                        font.family: root.themeStore ? root.themeStore.fontFamily : "JetBrains Mono"
                                        font.weight: Font.Bold
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: if (root.islandState) root.islandState.togglePomodoro(overlay.activeAppKey)
                                    }
                                }

                                Rectangle {
                                    visible: !!parent.parent.pomo
                                    width: 22; height: 22; radius: 11
                                    color: resetPomoMA.containsMouse ? Pal.Palette.surfaceHover : Pal.Palette.controlFill
                                    C.Icon {
                                        anchors.centerIn: parent
                                        width: 11; height: 11
                                        kind: "restart"
                                        tint: Pal.Palette.muted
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
                                        tint: Pal.Palette.accent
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
                                                required property var modelData
                                                readonly property bool active: overlay.reminderScope === modelData.id
                                                height: 20
                                                width: tabLbl.implicitWidth + 12
                                                radius: 10
                                                color: active
                                                    ? Qt.rgba(Pal.Palette.accent.r, Pal.Palette.accent.g, Pal.Palette.accent.b, 0.2)
                                                    : Pal.Palette.controlFill
                                                border.color: active ? Pal.Palette.accent : Pal.Palette.controlEdge
                                                border.width: 1

                                                Text {
                                                    id: tabLbl
                                                    anchors.centerIn: parent
                                                    text: modelData.label
                                                    color: active ? Pal.Palette.accent : Pal.Palette.muted
                                                    font.pixelSize: Theme.fs(10)
                                                    font.family: root.themeStore ? root.themeStore.fontFamily : "JetBrains Mono"
                                                    font.weight: Font.DemiBold
                                                }

                                                MouseArea {
                                                    anchors.fill: parent
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: overlay.reminderScope = modelData.id
                                                }
                                            }
                                        }
                                    }
                                }

                                // Add reminder input
                                Rectangle {
                                    Layout.fillWidth: true
                                    implicitHeight: 32
                                    radius: 10
                                    color: Pal.Palette.controlFill
                                    border.color: reminderInput.activeFocus ? Pal.Palette.accent : Pal.Palette.controlEdge
                                    border.width: 1
                                    Behavior on border.color { ColorAnimation { duration: Theme.dur(140) } }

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
                                            Keys.onReturnPressed: overlay._goToTimeStep()
                                            Keys.onEnterPressed: overlay._goToTimeStep()

                                            Text {
                                                anchors.fill: parent
                                                verticalAlignment: Text.AlignVCenter
                                                visible: !reminderInput.text && !reminderInput.activeFocus
                                                text: overlay.activeAppKey
                                                    ? ("Remind me about " + overlay.activeAppName + "…")
                                                    : "Add a reminder…"
                                                color: Pal.Palette.muted
                                                font: reminderInput.font
                                                elide: Text.ElideRight
                                            }
                                        }

                                        Rectangle {
                                            width: 22; height: 22; radius: 7
                                            color: reminderInput.text.trim() !== ""
                                                ? Pal.Palette.accent
                                                : Pal.Palette.surfaceHover

                                            C.Icon {
                                                anchors.centerIn: parent
                                                width: 11; height: 11
                                                kind: "plus"
                                                tint: reminderInput.text.trim() !== "" ? "#1c1511" : Pal.Palette.muted
                                            }

                                            MouseArea {
                                                anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: overlay._goToTimeStep()
                                            }
                                        }
                                    }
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
                                        width: 36; height: 26; radius: 8
                                        color: hourField.activeFocus ? Qt.rgba(Pal.Palette.accent.r, Pal.Palette.accent.g, Pal.Palette.accent.b, 0.16) : Pal.Palette.controlFill
                                        border.color: hourField.activeFocus ? Pal.Palette.accent : Pal.Palette.controlEdge
                                        border.width: 1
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
                                        width: 36; height: 26; radius: 8
                                        color: minuteField.activeFocus ? Qt.rgba(Pal.Palette.accent.r, Pal.Palette.accent.g, Pal.Palette.accent.b, 0.16) : Pal.Palette.controlFill
                                        border.color: minuteField.activeFocus ? Pal.Palette.accent : Pal.Palette.controlEdge
                                        border.width: 1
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
                                        height: 22
                                        width: retLbl.implicitWidth + 12
                                        radius: 8
                                        color: Pal.Palette.controlFill
                                        border.color: Pal.Palette.controlEdge
                                        border.width: 1
                                        Text {
                                            id: retLbl
                                            anchors.centerIn: parent
                                            text: "On return"
                                            color: Pal.Palette.muted
                                            font.pixelSize: Theme.fs(10)
                                            font.family: root.themeStore ? root.themeStore.fontFamily : "JetBrains Mono"
                                        }
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: overlay._saveOnReturn()
                                        }
                                    }

                                    Rectangle {
                                        height: 22
                                        width: saveLbl.implicitWidth + 12
                                        radius: 8
                                        color: Pal.Palette.accent
                                        Text {
                                            id: saveLbl
                                            anchors.centerIn: parent
                                            text: "Set"
                                            color: "#1c1511"
                                            font.pixelSize: Theme.fs(10)
                                            font.weight: Font.DemiBold
                                            font.family: root.themeStore ? root.themeStore.fontFamily : "JetBrains Mono"
                                        }
                                        MouseArea {
                                            anchors.fill: parent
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
                                    Layout.preferredHeight: Math.min(130, remListCol.implicitHeight)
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
                                                implicitHeight: Math.max(28, remText.implicitHeight + 10)
                                                radius: 9
                                                color: remHover.containsMouse ? Pal.Palette.surfaceHover : "transparent"
                                                border.color: Pal.Palette.surfaceEdge
                                                border.width: 1

                                                MouseArea {
                                                    id: remHover
                                                    anchors.fill: parent
                                                    hoverEnabled: true
                                                    acceptedButtons: Qt.NoButton
                                                }

                                                RowLayout {
                                                    anchors { fill: parent; leftMargin: 8; rightMargin: 6 }
                                                    spacing: 7

                                                    Rectangle {
                                                        width: 15; height: 15; radius: 7.5
                                                        color: modelData.done ? Pal.Palette.accent : "transparent"
                                                        border.color: modelData.done ? Pal.Palette.accent : Pal.Palette.muted
                                                        border.width: 1.5
                                                        C.Icon {
                                                            anchors.centerIn: parent
                                                            width: 9; height: 9
                                                            kind: "check"
                                                            tint: "#1c1511"
                                                            visible: modelData.done
                                                        }
                                                        MouseArea {
                                                            anchors.fill: parent
                                                            anchors.margins: -4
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
                                                        height: 17
                                                        width: kindLbl.implicitWidth + 10
                                                        radius: 6
                                                        color: Pal.Palette.controlFill
                                                        border.color: Pal.Palette.controlEdge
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
                                                            color: Pal.Palette.muted
                                                            font.pixelSize: Theme.fs(9)
                                                            font.family: root.themeStore ? root.themeStore.fontFamily : "JetBrains Mono"
                                                        }
                                                        MouseArea {
                                                            anchors.fill: parent
                                                            cursorShape: Qt.PointingHandCursor
                                                            onClicked: if (root.islandState && modelData.appKey) root.islandState.focusAppWindow(modelData.appKey)
                                                        }
                                                    }

                                                    Rectangle {
                                                        width: 18; height: 18; radius: 6
                                                        color: delMA.containsMouse ? "#33f87171" : "transparent"
                                                        C.Icon {
                                                            anchors.centerIn: parent
                                                            width: 9; height: 9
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
                                    Text {
                                        text: "Clear completed"
                                        color: clearDoneMA.containsMouse ? Pal.Palette.accent : Pal.Palette.muted
                                        font.pixelSize: Theme.fs(10)
                                        font.family: root.themeStore ? root.themeStore.fontFamily : "JetBrains Mono"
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
