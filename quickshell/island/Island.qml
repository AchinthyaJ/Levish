// Dynamic Island pill component for Levish's top bar.
// Anchored centered in the bar without pushing siblings; animates only its own width.
import QtQuick
import Quickshell
import Quickshell.Hyprland
import "../common" as C
import "../common/Theme.js" as Theme
import "../common" as Pal
import "AppMatcher.js" as Matcher

Item {
    id: root

    required property var bar
    required property var store
    required property var themeStore
    required property var islandState
    property var dragService: null
    property bool open: false
    property real maxWidth: 440

    signal clicked()

    readonly property string mode: root.islandState ? root.islandState.mode : "title"
    readonly property bool isActiveState: root.islandState ? root.islandState.isActiveState : false
    readonly property bool hovered: pillMA.containsMouse || muteBtnMA.containsMouse || dismissBtnMA.containsMouse || notifRow.actionHovered
    onHoveredChanged: if (root.islandState) root.islandState.notifHoverPaused = (root.hovered && root.mode === "notification")
    onModeChanged: if (root.islandState) root.islandState.notifHoverPaused = (root.hovered && root.mode === "notification")
    readonly property bool reducedMotion: root.themeStore ? root.themeStore.reducedMotion : false
    property real anchorStretch: 0.0
    onOpenChanged: {
        if (!reducedMotion) anchorPulse.restart()
        else anchorStretch = 0.0
    }
    SequentialAnimation {
        id: anchorPulse
        NumberAnimation { target: root; property: "anchorStretch"; to: 1.0; duration: 95; easing.type: Easing.OutCubic }
        NumberAnimation { target: root; property: "anchorStretch"; to: 0.0; duration: 310; easing.type: Easing.OutBack; easing.overshoot: 1.4 }
    }

    readonly property real targetContentW: {
        if (mode === "osd") return osdRow.implicitWidth
        if (mode === "reminder") return reminderRow.implicitWidth
        if (mode === "notification") return notifRow.implicitWidth
        if (mode === "pomodoro") return pomoRow.implicitWidth
        if (mode === "media") return mediaRow.implicitWidth
        return titleRow.implicitWidth
    }

    readonly property real pillW: Math.max(124, Math.min(root.maxWidth, targetContentW + 28))
    implicitWidth: pill.width
    implicitHeight: root.bar ? root.bar.zoneH : 30
    width: pill.width
    height: implicitHeight

    // Soft orange outer glow only in active states (hidden while expanded so pill morphs into panel)
    Rectangle {
        anchors.centerIn: pill
        width: pill.width + 6
        height: pill.height + 6
        radius: height / 2
        color: "transparent"
        border.color: Pal.Palette.accent
        border.width: 2
        opacity: (root.isActiveState && !root.open) ? 0.22 : 0.0
        scale: root.hovered && !root.open && !pillMA.dragging ? 1.045 : 1.0
        Behavior on opacity { NumberAnimation { duration: Theme.dur(200); easing.type: Easing.OutCubic } }
        Behavior on scale { SpringAnimation { spring: Theme.springInteractive.spring; damping: Theme.springInteractive.damping } }
    }

    Rectangle {
        id: pill
        anchors.centerIn: parent
        height: root.height
        width: root.pillW
        radius: height / 2
        clip: true
        opacity: pillMA.dragging ? 0.42 : 1.0
        C.LiquidBounce {
            id: pillBounce
            active: !root.open && !pillMA.dragging
            hovered: root.hovered && !root.open && !pillMA.dragging
            hoverScale: 1.045
            impulse: 0.032
            maxPull: 1.6
            dampingX: 0.28
            dampingY: 0.26
        }
        Scale {
            id: anchorScale
            origin.x: pill.width / 2
            origin.y: (root.bar && root.bar.atBottom) ? 0 : pill.height
            xScale: 1.0 + root.anchorStretch * 0.032
            yScale: 1.0 + root.anchorStretch * 0.085
        }
        Translate {
            id: anchorTranslate
            y: (root.bar && root.bar.atBottom ? -1 : 1) * root.anchorStretch * 2.4
                + (root.open ? (root.bar && root.bar.atBottom ? -0.8 : 0.8) : 0.0)
        }
        transform: [
            pillBounce.scaleTransform,
            pillBounce.translateTransform,
            anchorScale,
            anchorTranslate
        ]

        // Glass sheen on the island pill (only when it is a glass island, not the unified bar).
        C.GlassHighlight {
            radius: pill.height / 2
            active: Pal.Palette.liquidGlass && !!root.bar && !!root.bar.islands
            ink: Pal.Palette.ink
        }

        // Dark glass slightly lighter than the bar; subtle 1px border; melts seamlessly into overlay when open.
        color: {
            if (root.bar && root.bar.islands) {
                return Pal.Palette.glass
            }
            // Unified bar: no background until hovered (subtle clear tint, never whitish).
            if (root.open || !root.hovered) return "transparent"
            return Qt.rgba(Pal.Palette.ink.r, Pal.Palette.ink.g, Pal.Palette.ink.b, 0.04)
        }
        border.width: 1
        // Unified bar: no border until hovered.
        border.color: (root.open && !(root.bar && root.bar.islands))
            ? "transparent"
            : (!(root.bar && root.bar.islands) && !root.hovered)
                ? "transparent"
                : (root.isActiveState
                    ? Qt.rgba(Pal.Palette.accent.r, Pal.Palette.accent.g, Pal.Palette.accent.b, 0.52)
                    : (root.hovered ? Qt.rgba(Pal.Palette.ink.r, Pal.Palette.ink.g, Pal.Palette.ink.b, 0.12) : Pal.Palette.glassEdge))

        Behavior on width { NumberAnimation { duration: Theme.dur(190); easing.type: Easing.OutBack; easing.overshoot: 0.45 } }
        Behavior on color { ColorAnimation { duration: Theme.dur(110) } }
        Behavior on border.color { ColorAnimation { duration: Theme.dur(110) } }
        Behavior on opacity { NumberAnimation { duration: Theme.dur(100) } }

        // ── 1. Volume / Brightness / Scroll App Volume (2 s) ──────────────
        Row {
            id: osdRow
            readonly property bool on: root.mode === "osd"
            anchors.centerIn: parent
            anchors.verticalCenterOffset: on ? 0 : 4
            spacing: 7
            opacity: on ? 1 : 0
            visible: opacity > 0.01
            Behavior on opacity { NumberAnimation { duration: Theme.dur(120); easing.type: Easing.OutCubic } }
            Behavior on anchors.verticalCenterOffset { NumberAnimation { duration: Theme.dur(120); easing.type: Easing.OutCubic } }

            readonly property string kind: root.islandState ? root.islandState.osdKind : "volume"
            readonly property bool muted: root.islandState ? root.islandState.osdMuted : false
            readonly property real level: root.islandState ? root.islandState.osdLevel : 0

            C.Icon {
                anchors.verticalCenter: parent.verticalCenter
                width: 14; height: 14
                kind: osdRow.kind === "brightness"
                    ? "sun"
                    : (osdRow.muted ? "mute" : (osdRow.level > 33 ? "volume" : "volLow"))
                tint: osdRow.muted ? Pal.Palette.muted : Pal.Palette.accent
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: root.islandState ? root.islandState.osdPrefix : ""
                color: Pal.Palette.muted
                font.pixelSize: Theme.fs(11)
                font.family: root.themeStore ? root.themeStore.fontFamily : Pal.Palette.fontFamily
                font.weight: Font.Medium
                elide: Text.ElideRight
                width: Math.min(implicitWidth, 90)
            }

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                visible: osdRow.kind !== "no_audio"
                width: 52; height: 4; radius: 2
                color: Pal.Palette.track

                Rectangle {
                    height: parent.height
                    radius: 2
                    width: parent.width * Math.max(0, Math.min(1, osdRow.level / 100))
                    color: osdRow.muted ? Pal.Palette.muted : Pal.Palette.accent
                    Behavior on width { NumberAnimation { duration: Theme.dur(120); easing.type: Easing.OutCubic } }
                }
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: root.islandState ? root.islandState.osdLabel : ""
                color: osdRow.kind === "no_audio" ? Pal.Palette.muted : Pal.Palette.text
                font.pixelSize: Theme.fs(11)
                font.family: root.themeStore ? root.themeStore.fontFamily : Pal.Palette.fontFamily
                font.weight: Font.DemiBold
            }
        }

        // ── 2. Per-App Reminder Firing (until dismissed) ──────────────────
        Row {
            id: reminderRow
            readonly property bool on: root.mode === "reminder"
            anchors.centerIn: parent
            anchors.verticalCenterOffset: on ? 0 : 4
            spacing: 7
            opacity: on ? 1 : 0
            visible: opacity > 0.01
            Behavior on opacity { NumberAnimation { duration: Theme.dur(120); easing.type: Easing.OutCubic } }
            Behavior on anchors.verticalCenterOffset { NumberAnimation { duration: Theme.dur(120); easing.type: Easing.OutCubic } }

            readonly property var rem: root.islandState ? root.islandState.firingReminder : null

            C.Icon {
                id: reminderBellIcon
                anchors.verticalCenter: parent.verticalCenter
                width: 15; height: 15
                kind: "bell"
                tint: Pal.Palette.accent
                transformOrigin: Item.Top

                SequentialAnimation {
                    id: bellShakeAnim
                    running: reminderRow.on && root.visible && !root.reducedMotion
                    loops: Animation.Infinite
                    onRunningChanged: if (!running) reminderBellIcon.rotation = 0

                    NumberAnimation { target: reminderBellIcon; property: "rotation"; to: -20; duration: 60; easing.type: Easing.OutQuad }
                    NumberAnimation { target: reminderBellIcon; property: "rotation"; to: 20;  duration: 90; easing.type: Easing.InOutQuad }
                    NumberAnimation { target: reminderBellIcon; property: "rotation"; to: -15; duration: 85; easing.type: Easing.InOutQuad }
                    NumberAnimation { target: reminderBellIcon; property: "rotation"; to: 15;  duration: 80; easing.type: Easing.InOutQuad }
                    NumberAnimation { target: reminderBellIcon; property: "rotation"; to: -8;  duration: 70; easing.type: Easing.InOutQuad }
                    NumberAnimation { target: reminderBellIcon; property: "rotation"; to: 8;   duration: 65; easing.type: Easing.InOutQuad }
                    NumberAnimation { target: reminderBellIcon; property: "rotation"; to: 0;   duration: 60; easing.type: Easing.OutQuad }
                    PauseAnimation  { duration: 650 }
                }
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: reminderRow.rem ? reminderRow.rem.appName : ""
                color: Pal.Palette.accent
                font.pixelSize: Theme.fs(11)
                font.family: root.themeStore ? root.themeStore.fontFamily : Pal.Palette.fontFamily
                font.weight: Font.Bold
                visible: text !== ""
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: reminderRow.rem ? reminderRow.rem.text : ""
                color: Pal.Palette.text
                font.pixelSize: Theme.fs(12)
                font.family: root.themeStore ? root.themeStore.fontFamily : Pal.Palette.fontFamily
                font.weight: Font.Medium
                elide: Text.ElideRight
                width: Math.min(implicitWidth, 190)
            }

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 20; height: 20; radius: 10
                color: dismissBtnMA.containsMouse ? Qt.rgba(1, 1, 1, 0.22) : Qt.rgba(1, 1, 1, 0.10)
                C.LiquidBounce {
                    id: dismissBounce
                    hovered: dismissBtnMA.containsMouse
                    pressed: dismissBtnMA.pressed
                    hoverScale: 1.12
                    maxPull: 1.4
                }
                transform: [dismissBounce.scaleTransform, dismissBounce.translateTransform]
                C.Icon {
                    anchors.centerIn: parent
                    width: 10; height: 10
                    kind: "close"
                    tint: Pal.Palette.text
                }
                MouseArea {
                    id: dismissBtnMA
                    anchors.fill: parent
                    anchors.margins: -3
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: if (root.islandState) root.islandState.dismissFiringReminder(false)
                }
            }
        }

        // ── 3. Notification (4 s / 7 s with inline action buttons) ────────
        Row {
            id: notifRow
            readonly property bool on: root.mode === "notification"
            property bool actionHovered: false
            anchors.centerIn: parent
            anchors.verticalCenterOffset: on ? 0 : 4
            spacing: 7
            opacity: on ? 1 : 0
            visible: opacity > 0.01
            Behavior on opacity { NumberAnimation { duration: Theme.dur(120); easing.type: Easing.OutCubic } }
            Behavior on anchors.verticalCenterOffset { NumberAnimation { duration: Theme.dur(120); easing.type: Easing.OutCubic } }

            readonly property var actionsList: (root.islandState && root.islandState.notifActions) ? root.islandState.notifActions : []

            Image {
                id: notifAppImg
                anchors.verticalCenter: parent.verticalCenter
                width: 15; height: 15
                source: root.islandState ? root.islandState.notifIcon : ""
                sourceSize.width: 28; sourceSize.height: 28
                fillMode: Image.PreserveAspectFit
                asynchronous: true
                visible: source !== "" && status === Image.Ready
            }

            C.Icon {
                anchors.verticalCenter: parent.verticalCenter
                width: 14; height: 14
                kind: "bell"
                tint: Pal.Palette.accent
                visible: !notifAppImg.visible
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: root.islandState ? root.islandState.notifApp : ""
                color: Pal.Palette.accent
                font.pixelSize: Theme.fs(11)
                font.family: root.themeStore ? root.themeStore.fontFamily : Pal.Palette.fontFamily
                font.weight: Font.DemiBold
                visible: text !== ""
                width: Math.min(implicitWidth, 80)
                elide: Text.ElideRight
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: root.islandState ? root.islandState.notifSummary : ""
                color: Pal.Palette.text
                font.pixelSize: Theme.fs(12)
                font.family: root.themeStore ? root.themeStore.fontFamily : Pal.Palette.fontFamily
                font.weight: Font.Medium
                elide: Text.ElideRight
                width: Math.min(implicitWidth, notifRow.actionsList.length > 0 ? 150 : 210)
            }

            Repeater {
                model: notifRow.actionsList.slice(0, 2)
                delegate: Rectangle {
                    required property var modelData
                    anchors.verticalCenter: parent.verticalCenter
                    height: 22
                    width: Math.min(96, pillActText.implicitWidth + 16)
                    radius: 11
                    color: pillActMA.containsMouse
                        ? Qt.rgba(Pal.Palette.accent.r, Pal.Palette.accent.g, Pal.Palette.accent.b, 0.30)
                        : Qt.rgba(Pal.Palette.accent.r, Pal.Palette.accent.g, Pal.Palette.accent.b, 0.16)
                    border.color: Qt.rgba(Pal.Palette.accent.r, Pal.Palette.accent.g, Pal.Palette.accent.b, 0.50)
                    border.width: 1
                    C.LiquidBounce {
                        id: pillActBounce
                        hovered: pillActMA.containsMouse
                        pressed: pillActMA.pressed
                        hoverScale: 1.08
                        maxPull: 1.6
                    }
                    transform: [pillActBounce.scaleTransform, pillActBounce.translateTransform]

                    Text {
                        id: pillActText
                        anchors.centerIn: parent
                        text: modelData.text || ""
                        color: Pal.Palette.accent
                        font.pixelSize: Theme.fs(10.5)
                        font.family: root.themeStore ? root.themeStore.fontFamily : Pal.Palette.fontFamily
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                        width: Math.min(implicitWidth, 80)
                    }

                    MouseArea {
                        id: pillActMA
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onContainsMouseChanged: notifRow.actionHovered = containsMouse
                        onClicked: if (root.islandState) root.islandState.invokeNotificationAction(modelData)
                    }
                }
            }
        }

        // ── 4. Per-App Pomodoro Timer ─────────────────────────────────────
        Row {
            id: pomoRow
            readonly property bool on: root.mode === "pomodoro"
            anchors.centerIn: parent
            anchors.verticalCenterOffset: on ? 0 : 4
            spacing: 7
            opacity: on ? 1 : 0
            visible: opacity > 0.01
            Behavior on opacity { NumberAnimation { duration: Theme.dur(120); easing.type: Easing.OutCubic } }
            Behavior on anchors.verticalCenterOffset { NumberAnimation { duration: Theme.dur(120); easing.type: Easing.OutCubic } }

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 7; height: 7; radius: 3.5
                color: Pal.Palette.accent
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: root.islandState ? root.islandState.activeAppName : ""
                color: Pal.Palette.textSecondary
                font.pixelSize: Theme.fs(12)
                font.family: root.themeStore ? root.themeStore.fontFamily : Pal.Palette.fontFamily
                font.weight: Font.Medium
                elide: Text.ElideRight
                width: Math.min(implicitWidth, 140)
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                readonly property var pomo: root.islandState ? root.islandState.currentPomodoro : null
                text: pomo ? Matcher.formatClock(pomo.remainingSec) : "00:00"
                color: Pal.Palette.accent
                font.pixelSize: Theme.fs(12)
                font.family: root.themeStore ? root.themeStore.fontFamily : Pal.Palette.fontFamily
                font.weight: Font.Bold
            }
        }

        // ── 5. Playing Media (MPRIS with tiny animated equalizer) ─────────
        Row {
            id: mediaRow
            readonly property bool on: root.mode === "media"
            anchors.centerIn: parent
            anchors.verticalCenterOffset: on ? 0 : 4
            spacing: 7
            opacity: on ? 1 : 0
            visible: opacity > 0.01
            Behavior on opacity { NumberAnimation { duration: Theme.dur(120); easing.type: Easing.OutCubic } }
            Behavior on anchors.verticalCenterOffset { NumberAnimation { duration: Theme.dur(120); easing.type: Easing.OutCubic } }

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 17; height: 17; radius: 5
                color: Qt.rgba(Pal.Palette.accent.r, Pal.Palette.accent.g, Pal.Palette.accent.b, 0.16)
                clip: true

                Image {
                    id: islandArt
                    anchors.fill: parent
                    source: (root.islandState && root.islandState.media.art_url) ? root.islandState.media.art_url : ""
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    visible: status === Image.Ready
                }

                C.Icon {
                    anchors.centerIn: parent
                    width: 10; height: 10
                    kind: "note"
                    tint: Pal.Palette.accent
                    visible: !islandArt.visible
                }
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: {
                    if (!root.islandState) return ""
                    const m = root.islandState.media
                    const t = m.title ? m.title.trim() : ""
                    const a = m.artist ? m.artist.trim() : ""
                    if (t && a) return t + " — " + a
                    return t || a || m.player || "Playing"
                }
                color: Pal.Palette.text
                font.pixelSize: Theme.fs(12)
                font.family: root.themeStore ? root.themeStore.fontFamily : Pal.Palette.fontFamily
                font.weight: Font.DemiBold
                elide: Text.ElideRight
                width: Math.min(implicitWidth, 230)
            }

            // Tiny 3-bar equalizer (stops completely when not in media mode or reduced motion)
            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2
                height: 12
                Repeater {
                    model: [0.55, 1.0, 0.7]
                    delegate: Rectangle {
                        required property real modelData
                        required property int index
                        width: 2.5
                        radius: 1.25
                        color: Pal.Palette.accent
                        anchors.bottom: parent.bottom
                        height: 4 + Math.round(7 * modelData)
                        SequentialAnimation on height {
                            running: mediaRow.on && root.visible && !root.reducedMotion
                            loops: Animation.Infinite
                            NumberAnimation { to: 4 + (index % 2 === 0 ? 8 : 4); duration: 320 + index * 90; easing.type: Easing.InOutSine }
                            NumberAnimation { to: 4 + (index % 2 === 0 ? 3 : 9); duration: 320 + index * 90; easing.type: Easing.InOutSine }
                        }
                    }
                }
            }
        }

        // ── 6. Idle Window Title (+ subtle hover hints) ───────────────────
        Row {
            id: titleRow
            readonly property bool on: root.mode === "title"
            anchors.centerIn: parent
            anchors.verticalCenterOffset: on ? 0 : 4
            spacing: 7
            opacity: on ? 1 : 0
            visible: opacity > 0.01
            Behavior on opacity { NumberAnimation { duration: Theme.dur(120); easing.type: Easing.OutCubic } }
            Behavior on anchors.verticalCenterOffset { NumberAnimation { duration: Theme.dur(120); easing.type: Easing.OutCubic } }

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 6; height: 6; radius: 3
                color: Pal.Palette.accent
            }

            Text {
                id: titleText
                text: {
                    const title = root.store && root.store.activeTitle ? root.store.activeTitle.trim() : ""
                    if (title.length > 0) return title
                    const cls = root.store && root.store.activeClass ? root.store.activeClass.trim() : ""
                    if (cls.length > 0) return cls
                    return "Desktop"
                }
                color: Pal.Palette.text
                font.pixelSize: Theme.fs(14)
                font.family: root.themeStore ? root.themeStore.fontFamily : Pal.Palette.fontFamily
                font.weight: Font.DemiBold
                font.letterSpacing: 0.2
                elide: Text.ElideMiddle
                maximumLineCount: 1
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, 280)
                horizontalAlignment: Text.AlignLeft
            }

            // Quick hover hint: focused app audio mute toggle (or muted badge)
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                visible: root.islandState && root.islandState.hasAppAudio && (root.hovered || root.islandState.appAudioMuted)
                height: 18
                width: appAudioHint.implicitWidth + 10
                radius: 9
                color: root.islandState && root.islandState.appAudioMuted
                    ? Qt.rgba(Pal.Palette.ink.r, Pal.Palette.ink.g, Pal.Palette.ink.b, 0.10)
                    : Qt.rgba(Pal.Palette.accent.r, Pal.Palette.accent.g, Pal.Palette.accent.b, 0.16)

                Row {
                    id: appAudioHint
                    anchors.centerIn: parent
                    spacing: 3
                    C.Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 10; height: 10
                        kind: root.islandState && root.islandState.appAudioMuted ? "mute" : "volume"
                        tint: root.islandState && root.islandState.appAudioMuted ? Pal.Palette.muted : Pal.Palette.accent
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.islandState
                            ? (root.islandState.appAudioMuted ? "Muted" : (root.islandState.appAudioPercent + "%"))
                            : ""
                        color: root.islandState && root.islandState.appAudioMuted ? Pal.Palette.muted : Pal.Palette.accent
                        font.pixelSize: Theme.fs(10)
                        font.family: root.themeStore ? root.themeStore.fontFamily : Pal.Palette.fontFamily
                        font.weight: Font.DemiBold
                    }
                }

                MouseArea {
                    id: muteBtnMA
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: if (root.islandState) root.islandState.toggleFocusedAppMute()
                }
            }

            // Compact reminder count badge when focused app has pending reminders
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                visible: root.islandState && root.islandState.currentPendingReminders > 0
                height: 18
                width: remBadgeRow.implicitWidth + 10
                radius: 9
                color: Qt.rgba(Pal.Palette.accent.r, Pal.Palette.accent.g, Pal.Palette.accent.b, 0.18)
                border.color: Qt.rgba(Pal.Palette.accent.r, Pal.Palette.accent.g, Pal.Palette.accent.b, 0.45)
                border.width: 1

                Row {
                    id: remBadgeRow
                    anchors.centerIn: parent
                    spacing: 3
                    C.Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 10; height: 10
                        kind: "bell"
                        tint: Pal.Palette.accent
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.islandState ? String(root.islandState.currentPendingReminders) : ""
                        color: Pal.Palette.accent
                        font.pixelSize: Theme.fs(10)
                        font.family: root.themeStore ? root.themeStore.fontFamily : Pal.Palette.fontFamily
                        font.weight: Font.Bold
                    }
                }
            }
        }

        // Main mouse & wheel interaction (click expands / middle-click mutes / drag moves window / scroll adjusts app vol)
        MouseArea {
            id: pillMA
            anchors.fill: parent
            z: -1
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.MiddleButton
            cursorShape: Qt.PointingHandCursor

            property bool dragging: false
            property real pressX: 0
            property real pressY: 0
            property string capturedAddr: ""
            property bool capturedFloating: false
            property int capturedWs: -1

            function _globalOf(mx, my) {
                const p = pillMA.mapToItem(null, mx, my)
                const o = (root.bar && root.bar.barOrigin) ? root.bar.barOrigin() : { x: 0, y: 0 }
                return { x: o.x + p.x, y: o.y + p.y }
            }

            onWheel: (wheel) => {
                if (!root.islandState) return
                const dy = wheel.angleDelta.y !== 0 ? wheel.angleDelta.y : wheel.pixelDelta.y
                if (dy === 0) return
                const step = dy > 0 ? 1 : -1
                if (wheel.modifiers & Qt.MetaModifier) {
                    root.islandState.scrollMpris(step)
                } else {
                    root.islandState.scrollFocusedAppVolume(step * 5)
                }
            }

            onPressed: (mouse) => {
                if (mouse.button === Qt.MiddleButton) return
                pressX = mouse.x
                pressY = mouse.y
                dragging = false
                const tl = Hyprland.activeToplevel
                if (!tl || !tl.address || !root.dragService) {
                    capturedAddr = ""
                    return
                }
                capturedAddr = String(tl.address || "")
                capturedFloating = !!(tl.lastIpcObject && tl.lastIpcObject.floating)
                capturedWs = (tl.lastIpcObject && tl.lastIpcObject.workspace)
                    ? Number(tl.lastIpcObject.workspace.id)
                    : (tl.workspace ? Number(tl.workspace.id) : -1)
            }

            onPositionChanged: (mouse) => {
                if (!pressed || !capturedAddr || !root.dragService) return
                const g = _globalOf(mouse.x, mouse.y)
                if (!dragging) {
                    if (Math.hypot(mouse.x - pressX, mouse.y - pressY) >= 6) {
                        dragging = true
                        root.dragService.beginTitleDrag(
                            root.bar,
                            capturedAddr,
                            capturedFloating,
                            capturedWs,
                            g.x, g.y,
                            titleText.text
                        )
                    }
                } else {
                    root.dragService.updateTitleDrag(g.x, g.y)
                }
            }

            onReleased: (mouse) => {
                if (mouse.button === Qt.MiddleButton) {
                    if (root.islandState) root.islandState.toggleFocusedAppMute()
                    return
                }
                if (dragging && root.dragService) {
                    const g = _globalOf(mouse.x, mouse.y)
                    root.dragService.endTitleDrag(g.x, g.y)
                } else if (containsMouse) {
                    if (root.mode === "reminder" && root.islandState) {
                        root.islandState.dismissFiringReminder(true)
                    } else {
                        root.clicked()
                    }
                }
                dragging = false
                capturedAddr = ""
            }

            onCanceled: {
                if (dragging && root.dragService) root.dragService.cancelDrag()
                dragging = false
                capturedAddr = ""
            }
        }
    }
}
