// Levish Control Center: grows out of the status island on the right.
// Quick-settings tiles that open Wi-Fi and Bluetooth device lists, power profiles,
// a slim slider card, media and power. It closes when another window takes focus.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import "../common" as C
import "../common/Theme.js" as Theme
import "../bar" as B
import "../common" as Pal

PanelWindow {
    id: ccPanel

    required property var store
    property var themeStore: null
    property var notifications: null
    property bool open: false
    // Geometry of the status island this panel drops from (screen pixels).
    property real anchorRight: 10
    property real anchorWidth: 240
    signal closeRequested()
    signal settingsRequested()

    // Floating Islands: a separate rounded panel below the bar, not joined to it.
    property bool floating: false
    property real barHeight: 0
    readonly property real flt: floating ? 0 : Theme.fillet
    readonly property real bodyW: 420
    readonly property color cardFill: Pal.Palette.surface
    readonly property color cardEdge: Pal.Palette.surfaceEdge

    // "", "wifi" or "bluetooth": which device list is expanded.
    property string panelMode: ""
    property string passwordFor: ""     // SSID whose password field is showing

    readonly property real baseRight: Math.max(12, Math.min(300, anchorRight > 0 ? (anchorRight - flt) : 12))
    readonly property real padX: Math.min(12, baseRight)

    // Margins are measured from the bar's bottom edge: one fillet above it
    // puts the fillet shoulders beside the island. 12px side and 20px bottom headroom
    // let the liquid spring and warp wave overshoot without clipping.
    anchors { top: true; right: true }
    margins {
        top:   floating ? 10 : 0
        right: baseRight - padX
    }
    implicitWidth:  bodyW + 2 * flt + 24
    implicitHeight: col.implicitHeight + 32 + flt + 20
    color: "transparent"
    exclusiveZone: 0
    WlrLayershell.namespace: "levish-cc"
    WlrLayershell.layer:     WlrLayer.Overlay
    // On demand, so the password field can take typing without holding focus permanently.
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    visible: open || motion.bodyOpacity > 0.01

    C.LiquidPanelMotion {
        id: motion
        open: ccPanel.open
        collapsedScaleX: Math.max(0.24, ccPanel.anchorWidth / (ccPanel.bodyW + 2 * ccPanel.flt))
        collapsedScaleY: 0.14
    }

    onOpenChanged: if (!open) { panelMode = ""; passwordFor = ""; _optimisticProfile = "" }

    // ── State files written by the Python backend ─────────────────────────
    property var _media:      ({ player: "", playing: false, title: "", artist: "", art_url: "" })
    property var _bluetooth:  ({ enabled: false, devices: [] })
    property var _brightness: ({ percent: 50 })
    property var _wifi:       ({ networks: [] })
    property var _profiles:   ({ active: "", profiles: [] })
    property string _optimisticProfile: ""
    readonly property string activeProfile: _optimisticProfile !== "" ? _optimisticProfile : (_profiles.active || "")

    Timer {
        id: profileSettleTimer
        interval: 2500
        repeat: false
        onTriggered: ccPanel._optimisticProfile = ""
    }

    FileView {
        path: "/tmp/levish/media.json"; watchChanges: true; onFileChanged: reload()
        onLoaded: { try { ccPanel._media = JSON.parse(text()) } catch(_) {} }
    }
    FileView {
        path: "/tmp/levish/bluetooth.json"; watchChanges: true; onFileChanged: reload()
        onLoaded: { try { ccPanel._bluetooth = JSON.parse(text()) } catch(_) {} }
    }
    FileView {
        path: "/tmp/levish/brightness.json"; watchChanges: true; onFileChanged: reload()
        onLoaded: { try { ccPanel._brightness = JSON.parse(text()) } catch(_) {} }
    }
    FileView {
        path: "/tmp/levish/wifi_scan.json"; watchChanges: true; onFileChanged: reload()
        onLoaded: { try { ccPanel._wifi = JSON.parse(text()) } catch(_) {} }
    }
    FileView {
        path: "/tmp/levish/power_profiles.json"; watchChanges: true; onFileChanged: reload()
        onLoaded: {
            try {
                ccPanel._profiles = JSON.parse(text())
                if (ccPanel._optimisticProfile !== "" && ccPanel._profiles.active === ccPanel._optimisticProfile) {
                    ccPanel._optimisticProfile = ""
                    profileSettleTimer.stop()
                }
            } catch(_) {}
        }
    }

    // ── Control-socket helper ────────────────────────────────────────────
    // Sends one JSON command to the backend's Unix socket. Commands run one at a time.
    Process {
        id: ctrlProc
        stdout: StdioCollector {}
        stderr: StdioCollector {}
        onRunningChanged: {
            if (!running && ctrlProc._pending !== "") {
                ctrlProc.command = ctrlProc._pendingCmd
                ctrlProc._pending = ""
                ctrlProc.running = true
            }
        }
        property string _pending: ""
        property var _pendingCmd: []
    }

    function _cmd(obj) {
        const json = JSON.stringify(obj)
        const script = "import socket,sys;" +
                       "s=socket.socket(socket.AF_UNIX);" +
                       "s.connect('/tmp/levish/control.sock');" +
                       "s.sendall(sys.argv[1].encode());" +
                       "s.shutdown(socket.SHUT_WR);" +
                       "print(s.recv(4096).decode())"
        const cmd = ["python3", "-c", script, json]
        if (ctrlProc.running) {
            ctrlProc._pendingCmd = cmd
            ctrlProc._pending = json
        } else {
            ctrlProc.command = cmd
            ctrlProc.running = true
        }
    }

    function _connectWifi(ssid, password) {
        const v = password && password.length > 0 ? { ssid: ssid, password: password } : { ssid: ssid }
        _cmd({ cmd: "action", action: "connect_wifi", value: v })
        passwordFor = ""
    }

    // ── Wi-Fi radio switch: pending state until the radio actually changes ──
    readonly property bool wifiOn: store.network.radio !== undefined ? !!store.network.radio : !!store.network.connected
    property bool wifiBusy: false
    property bool wifiTargetOn: false
    onWifiOnChanged: if (wifiBusy && wifiOn === wifiTargetOn) { wifiBusy = false; wifiTimeout.stop() }
    function toggleWifi() {
        if (wifiBusy) return
        wifiTargetOn = !wifiOn
        wifiBusy = true
        wifiTimeout.restart()
        _cmd({ cmd: "action", action: "toggle_wifi" })
    }
    // Stop pulsing even if the radio never reports the change.
    Timer { id: wifiTimeout; interval: 20000; onTriggered: ccPanel.wifiBusy = false }

    readonly property bool nightLightOn: !!(themeStore && themeStore.nightlightEnabled)
    readonly property bool dndOn: !!(notifications && notifications.doNotDisturb)

    readonly property var profileLabels: ({ "power-saver": "Saver", "balanced": "Balanced", "performance": "Performance" })

    // ── Animated body: pours out of the island ───────────────────────────
    Item {
        id: warpHost
        anchors.fill: parent
        Keys.onEscapePressed: ccPanel.closeRequested()

        MouseArea {
            anchors.fill: parent
            z: -1
            enabled: ccPanel.open
            acceptedButtons: Qt.AllButtons
            onPressed: ccPanel.closeRequested()
        }

        Item {
            id: body
            x: ccPanel.padX; y: 0
        width: ccPanel.bodyW + 2 * ccPanel.flt
        height: col.implicitHeight + 32 + ccPanel.flt
        opacity: motion.bodyOpacity

        MouseArea {
            anchors.fill: parent
            anchors.leftMargin: ccPanel.flt
            anchors.rightMargin: ccPanel.flt
            z: -1
            acceptedButtons: Qt.AllButtons
            onPressed: {}
        }

        transform: [
            Scale {
                origin.x: ccPanel.flt + ccPanel.bodyW - ccPanel.anchorWidth / 2
                origin.y: 0
                xScale: motion.scaleX
                yScale: motion.scaleY
            },
            Translate { y: motion.offsetY }
        ]

        // Floating: a rounded glass card. Unified: the shape that flows out of the bar.
        Rectangle {
            visible: ccPanel.floating
            anchors.fill: parent
            radius: 22
            color: Pal.Palette.glass
            border.color: Pal.Palette.glassEdge
            border.width: Pal.Palette.liquidGlass ? 0 : 1
            C.GlassHighlight {
                radius: 22
                active: Pal.Palette.liquidGlass
                ink: Pal.Palette.ink
                rimStrength: 1.0 + motion.crestGlow * 0.9
                sheenStrength: 1.0 + motion.crestGlow * 1.1
            }
        }
        C.DropShape {
            visible: !ccPanel.floating
            anchors.fill: parent
            fillet: ccPanel.flt
            radius: Theme.dropRadius
            fillColor: Pal.Palette.glass
            edgeColor: motion.crestGlow > 0.01
                ? Qt.rgba(Pal.Palette.ink.r, Pal.Palette.ink.g, Pal.Palette.ink.b, Math.min(0.45, Pal.Palette.glassEdge.a + motion.crestGlow * 0.22))
                : Pal.Palette.glassEdge
            morphColor: Pal.Palette.glassMorph
        }

        // Specular liquid crest flash sweeping across the glass as it opens.
        Rectangle {
            anchors.fill: parent
            anchors.leftMargin: ccPanel.flt
            anchors.rightMargin: ccPanel.flt
            radius: ccPanel.floating ? 22 : Theme.dropRadius
            visible: motion.crestGlow > 0.005
            opacity: motion.crestGlow * (Pal.Palette.liquidGlass ? 0.16 : 0.10)
            gradient: Gradient {
                orientation: Gradient.Vertical
                GradientStop { position: 0.0; color: Qt.rgba(Pal.Palette.ink.r, Pal.Palette.ink.g, Pal.Palette.ink.b, 0.9) }
                GradientStop { position: 0.35; color: Qt.rgba(Pal.Palette.ink.r, Pal.Palette.ink.g, Pal.Palette.ink.b, 0.25) }
                GradientStop { position: 1.0; color: "transparent" }
            }
        }

        ColumnLayout {
            id: col
            x: ccPanel.flt + 16; y: ccPanel.flt + 16
            width: ccPanel.bodyW - 32
            spacing: 12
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

            // ── Header: title, battery readout, close ───────────────────
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Text {
                    text: "Control Centre"
                    color: Pal.Palette.text
                    font.pixelSize: Theme.fs(15); font.weight: Font.DemiBold
                    Layout.fillWidth: true
                }
                RowLayout {
                    spacing: 4
                    Text {
                        text: ccPanel.store.battery.percent + "%"
                        color: Pal.Palette.muted; font.pixelSize: Theme.fs(11); font.family: Pal.Palette.fontFamily
                    }
                    B.BatteryIcon {
                        Layout.preferredWidth: 30; Layout.preferredHeight: 18
                        level: ccPanel.store.battery.percent
                        charging: ccPanel.store.battery.charging
                    }
                }
                // The Settings button lives in the top bar only, so Settings has one entry point.
                Rectangle {
                    implicitWidth: 24; implicitHeight: 24; radius: 12
                    color: closeMA.containsMouse ? Qt.rgba(Pal.Palette.ink.r, Pal.Palette.ink.g, Pal.Palette.ink.b, 0.133) : "transparent"
                    C.LiquidBounce {
                        id: closeBounce
                        hovered: closeMA.containsMouse
                        pressed: closeMA.pressed
                        hoverScale: 1.12
                        maxPull: 1.6
                    }
                    transform: [closeBounce.scaleTransform, closeBounce.translateTransform]
                    Behavior on color { ColorAnimation { duration: Theme.dur(140) } }
                    C.GlassHighlight { radius: 12; active: Pal.Palette.liquidGlass && closeMA.containsMouse; ink: Pal.Palette.ink }
                    C.Icon { anchors.centerIn: parent; width: 11; height: 11; kind: "close"; tint: closeMA.containsMouse ? Pal.Palette.text : Pal.Palette.muted }
                    MouseArea {
                        id: closeMA; anchors.fill: parent
                        hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: ccPanel.closeRequested()
                    }
                }
            }

            // ── Media (GlassCard: now-playing card) ───────────────────────
            GlassCard {
                visible: ccPanel._media.player !== ""
                Layout.fillWidth: true
                implicitHeight: mediaRow.implicitHeight + 24
                tint: 0.10

                RowLayout {
                    id: mediaRow
                    anchors { fill: parent; margins: 12 }
                    spacing: 12

                    Rectangle {
                        Layout.preferredWidth: 46; Layout.preferredHeight: 46
                        radius: 14; color: Qt.rgba(Pal.Palette.accent.r, Pal.Palette.accent.g, Pal.Palette.accent.b, 0.102); clip: true
                        Image {
                            id: artImg; anchors.fill: parent
                            source: ccPanel._media.art_url || ""
                            fillMode: Image.PreserveAspectCrop
                            visible: status === Image.Ready
                            asynchronous: true
                        }
                        C.Icon {
                            anchors.centerIn: parent
                            width: 18; height: 18
                            kind: "note"; hierarchical: true; tint: Pal.Palette.accent
                            visible: !artImg.visible
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 1
                        Text {
                            text: ccPanel._media.title || ""
                            color: Pal.Palette.text; font.pixelSize: Theme.fs(13); font.weight: Font.DemiBold
                            elide: Text.ElideRight; Layout.fillWidth: true
                        }
                        Text {
                            text: ccPanel._media.artist || ""
                            color: Pal.Palette.muted; font.pixelSize: Theme.fs(10)
                            elide: Text.ElideRight; Layout.fillWidth: true
                        }
                    }

                    GlassButtonGroup {
                        id: ccMediaBtnGroup
                        size: "md"
                        items: [
                            { kind: "prev", act: "previous", label: "Previous", primary: false },
                            { kind: ccPanel._media.playing ? "pause" : "play", act: "play_pause", label: ccPanel._media.playing ? "Pause" : "Play", primary: true },
                            { kind: "next", act: "next", label: "Next", primary: false }
                        ]
                        onTriggered: (act) => ccPanel._cmd({ cmd: "action", action: act })
                    }
                }
            }

            // ── Quick-settings tiles ──────────────────────────────────────
            GridLayout {
                Layout.fillWidth: true
                columns: 2
                rowSpacing: 10; columnSpacing: 10

                Tile {
                    kind: ccPanel.wifiOn ? "wifi" : "wifiOff"
                    title: "Wi-Fi"
                    subtitle: !ccPanel.wifiOn ? "Off"
                              : (ccPanel.store.network.connected ? (ccPanel.store.network.ssid || "Connected") : "On · not connected")
                    checked: ccPanel.wifiOn
                    busy: ccPanel.wifiBusy
                    busyLabel: ccPanel.wifiTargetOn ? "Turning on…" : "Turning off…"
                    expandable: true
                    onToggled: ccPanel.toggleWifi()
                    onExpandRequested: {
                        ccPanel.panelMode = ccPanel.panelMode === "wifi" ? "" : "wifi"
                        if (ccPanel.panelMode === "wifi") ccPanel._cmd({ cmd: "action", action: "wifi_scan" })
                    }
                }
                Tile {
                    kind: "bluetooth"
                    title: "Bluetooth"
                    subtitle: ccPanel._bluetooth.enabled
                              ? (ccPanel._bluetooth.devices.length > 0 ? ccPanel._bluetooth.devices.length + " devices" : "On")
                              : "Off"
                    checked: ccPanel._bluetooth.enabled
                    expandable: true
                    onToggled: ccPanel._cmd({ cmd: "action", action: "toggle_bluetooth" })
                    onExpandRequested: {
                        ccPanel.panelMode = ccPanel.panelMode === "bluetooth" ? "" : "bluetooth"
                        if (ccPanel.panelMode === "bluetooth") ccPanel._cmd({ cmd: "action", action: "bt_scan" })
                    }
                }
                Tile {
                    kind: "moon"
                    title: "Night Light"
                    subtitle: ccPanel.nightLightOn
                              ? (ccPanel.themeStore ? ccPanel.themeStore.nightlightTemp + " K" : "On")
                              : "Off"
                    checked: ccPanel.nightLightOn
                    onToggled: {
                        if (ccPanel.themeStore) ccPanel.themeStore.set("nightlight.enabled", !ccPanel.nightLightOn)
                    }
                }
                Tile {
                    kind: ccPanel.dndOn ? "bellOff" : "bell"
                    title: "Do Not Disturb"
                    subtitle: ccPanel.dndOn ? "On" : "Off"
                    checked: ccPanel.dndOn
                    onToggled: {
                        if (ccPanel.notifications) ccPanel.notifications.setDoNotDisturb(!ccPanel.dndOn)
                    }
                }
            }

            // ── Device list: plain panel for scrollable lists & password form ──
            Rectangle {
                id: devicePanel
                visible: ccPanel.panelMode !== ""
                Layout.fillWidth: true
                implicitHeight: deviceCol.implicitHeight + 24
                radius: 22
                color: ccPanel.cardFill
                border.color: ccPanel.cardEdge; border.width: 1

                ColumnLayout {
                    id: deviceCol
                    anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
                    spacing: 6

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.bottomMargin: 2
                        Text {
                            text: ccPanel.panelMode === "wifi" ? "Wi-Fi networks" : "Bluetooth devices"
                            color: Pal.Palette.text; font.pixelSize: Theme.fs(12); font.weight: Font.DemiBold
                            Layout.fillWidth: true
                        }
                        Rectangle {
                            implicitWidth: scanTxt.implicitWidth + 24; implicitHeight: 24; radius: 12
                            color: scanMA.containsMouse ? Qt.rgba(Pal.Palette.accent.r, Pal.Palette.accent.g, Pal.Palette.accent.b, 0.161) : Qt.rgba(Pal.Palette.accent.r, Pal.Palette.accent.g, Pal.Palette.accent.b, 0.098)
                            C.LiquidBounce {
                                id: scanBounce
                                hovered: scanMA.containsMouse
                                pressed: scanMA.pressed
                                hoverScale: 1.09
                                maxPull: 2.0
                            }
                            transform: [scanBounce.scaleTransform, scanBounce.translateTransform]
                            Behavior on color { ColorAnimation { duration: Theme.dur(130) } }
                            C.GlassHighlight { radius: 12; active: Pal.Palette.liquidGlass; ink: Pal.Palette.ink }
                            Text { id: scanTxt; anchors.centerIn: parent; text: "Scan"; color: Pal.Palette.accent; font.pixelSize: Theme.fs(11); font.weight: Font.Medium }
                            MouseArea {
                                id: scanMA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: ccPanel._cmd({ cmd: "action", action: ccPanel.panelMode === "wifi" ? "wifi_scan" : "bt_scan" })
                            }
                        }
                    }

                    // Wi-Fi rows
                    Flickable {
                        visible: ccPanel.panelMode === "wifi"
                        Layout.fillWidth: true
                        Layout.preferredHeight: Math.min(wifiRows.implicitHeight, 220)
                        contentHeight: wifiRows.implicitHeight
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        ColumnLayout {
                            id: wifiRows
                            width: parent.width
                            spacing: 6
                            Repeater {
                                model: ccPanel._wifi.networks
                                delegate: Rectangle {
                                    id: wifiRow
                                    required property var modelData
                                    Layout.fillWidth: true
                                    implicitHeight: rowCol.implicitHeight + 16
                                    radius: 14
                                    color: modelData.in_use
                                        ? Qt.rgba(Pal.Palette.accent.r, Pal.Palette.accent.g, Pal.Palette.accent.b, 0.129)
                                        : (rowMA.containsMouse ? Qt.rgba(Pal.Palette.ink.r, Pal.Palette.ink.g, Pal.Palette.ink.b, 0.071) : Qt.rgba(Pal.Palette.ink.r, Pal.Palette.ink.g, Pal.Palette.ink.b, 0.031))
                                    border.width: 1
                                    border.color: modelData.in_use ? Qt.rgba(Pal.Palette.accent.r, Pal.Palette.accent.g, Pal.Palette.accent.b, 0.231) : "transparent"
                                    Behavior on color { ColorAnimation { duration: Theme.dur(130) } }

                                    MouseArea {
                                        id: rowMA
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        enabled: !modelData.in_use
                                        onClicked: {
                                            if (modelData.secured) ccPanel.passwordFor = ccPanel.passwordFor === modelData.ssid ? "" : modelData.ssid
                                            else ccPanel._connectWifi(modelData.ssid, "")
                                        }
                                    }

                                    ColumnLayout {
                                        id: rowCol
                                        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 8 }
                                        spacing: 8

                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 10

                                            // Signal badge: icon brightness steps with signal strength.
                                            Rectangle {
                                                implicitWidth: 30; implicitHeight: 30; radius: 15
                                                color: modelData.in_use ? Pal.Palette.accent : Qt.rgba(Pal.Palette.ink.r, Pal.Palette.ink.g, Pal.Palette.ink.b, 0.094)
                                                C.Icon {
                                                    anchors.centerIn: parent
                                                    width: 15; height: 15
                                                    kind: "wifi"
                                                    tint: modelData.in_use ? Theme.solidPanel : Pal.Palette.text
                                                    opacity: modelData.in_use ? 1.0 : Math.max(0.35, modelData.signal / 100)
                                                }
                                            }

                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: 1
                                                Text {
                                                    text: modelData.ssid
                                                    color: Pal.Palette.text
                                                    font.pixelSize: Theme.fs(12.5); font.weight: modelData.in_use ? Font.DemiBold : Font.Medium
                                                    elide: Text.ElideRight; Layout.fillWidth: true
                                                }
                                                RowLayout {
                                                    spacing: 5
                                                    Text {
                                                        text: modelData.in_use ? "Connected" : modelData.signal + "% signal"
                                                        color: modelData.in_use ? Pal.Palette.accent : Pal.Palette.muted
                                                        font.pixelSize: Theme.fs(10); font.weight: modelData.in_use ? Font.DemiBold : Font.Normal
                                                    }
                                                    C.Icon {
                                                        visible: modelData.secured
                                                        width: 9; height: 9
                                                        kind: "lock"
                                                        tint: Pal.Palette.muted
                                                    }
                                                }
                                            }

                                            C.Icon {
                                                visible: modelData.in_use
                                                width: 16; height: 16
                                                kind: "check"
                                                tint: Pal.Palette.accent
                                            }
                                            Rectangle {
                                                visible: !modelData.in_use
                                                implicitWidth: connTxt.implicitWidth + 18; implicitHeight: 26; radius: 13
                                                color: connMA.containsMouse ? Qt.rgba(Pal.Palette.accent.r, Pal.Palette.accent.g, Pal.Palette.accent.b, 0.2) : Qt.rgba(Pal.Palette.accent.r, Pal.Palette.accent.g, Pal.Palette.accent.b, 0.118)
                                                C.LiquidBounce {
                                                    id: connBounce
                                                    hovered: connMA.containsMouse
                                                    pressed: connMA.pressed
                                                    hoverScale: 1.08
                                                    maxPull: 1.8
                                                }
                                                transform: [connBounce.scaleTransform, connBounce.translateTransform]
                                                Behavior on color { ColorAnimation { duration: Theme.dur(130) } }
                                                C.GlassHighlight { radius: 13; active: Pal.Palette.liquidGlass; ink: Pal.Palette.ink }
                                                Text { id: connTxt; anchors.centerIn: parent; text: modelData.secured ? "Password" : "Connect"; color: Pal.Palette.accent; font.pixelSize: Theme.fs(10.5); font.weight: Font.Medium }
                                                MouseArea {
                                                    id: connMA; anchors.fill: parent; hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: {
                                                        if (modelData.secured) ccPanel.passwordFor = ccPanel.passwordFor === modelData.ssid ? "" : modelData.ssid
                                                        else ccPanel._connectWifi(modelData.ssid, "")
                                                    }
                                                }
                                            }
                                        }
                                        RowLayout {
                                            visible: ccPanel.passwordFor === modelData.ssid
                                            Layout.fillWidth: true
                                            Layout.leftMargin: 40
                                            spacing: 6
                                            Rectangle {
                                                Layout.fillWidth: true
                                                implicitHeight: 30; radius: 11
                                                color: Qt.rgba(Pal.Palette.ink.r, Pal.Palette.ink.g, Pal.Palette.ink.b, 0.078); border.color: ccPanel.cardEdge; border.width: 1
                                                TextInput {
                                                    id: pwField
                                                    anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                                                    verticalAlignment: TextInput.AlignVCenter
                                                    color: Pal.Palette.text; font.pixelSize: Theme.fs(12)
                                                    echoMode: TextInput.Password
                                                    clip: true
                                                    focus: ccPanel.passwordFor === modelData.ssid
                                                    onAccepted: ccPanel._connectWifi(modelData.ssid, text)
                                                    Text {
                                                        anchors.fill: parent; verticalAlignment: Text.AlignVCenter
                                                        visible: pwField.text.length === 0
                                                        text: "Password (blank for saved)"; color: Pal.Palette.muted; font.pixelSize: Theme.fs(11)
                                                    }
                                                }
                                            }
                                            Rectangle {
                                                implicitWidth: goTxt.implicitWidth + 18; implicitHeight: 30; radius: 11
                                                color: goMA.containsMouse ? Qt.rgba(Pal.Palette.accent.r, Pal.Palette.accent.g, Pal.Palette.accent.b, 0.231) : Qt.rgba(Pal.Palette.accent.r, Pal.Palette.accent.g, Pal.Palette.accent.b, 0.149)
                                                C.LiquidBounce {
                                                    id: goBounce
                                                    hovered: goMA.containsMouse
                                                    pressed: goMA.pressed
                                                    hoverScale: 1.08
                                                    maxPull: 1.8
                                                }
                                                transform: [goBounce.scaleTransform, goBounce.translateTransform]
                                                Behavior on color { ColorAnimation { duration: Theme.dur(130) } }
                                                C.GlassHighlight { radius: 11; active: Pal.Palette.liquidGlass; ink: Pal.Palette.ink }
                                                Text { id: goTxt; anchors.centerIn: parent; text: "Join"; color: Pal.Palette.text; font.pixelSize: Theme.fs(11); font.weight: Font.DemiBold }
                                                MouseArea {
                                                    id: goMA; anchors.fill: parent; hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: ccPanel._connectWifi(modelData.ssid, pwField.text)
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                            Text {
                                visible: ccPanel._wifi.networks.length === 0
                                text: "No networks found. Press Scan."
                                color: Pal.Palette.muted; font.pixelSize: Theme.fs(11)
                            }
                        }
                    }

                    // Bluetooth rows
                    Flickable {
                        visible: ccPanel.panelMode === "bluetooth"
                        Layout.fillWidth: true
                        Layout.preferredHeight: Math.min(btRows.implicitHeight, 220)
                        contentHeight: btRows.implicitHeight
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        ColumnLayout {
                            id: btRows
                            width: parent.width
                            spacing: 6
                            Text {
                                visible: !ccPanel._bluetooth.enabled
                                text: "Bluetooth is off. Turn it on from the tile."
                                color: Pal.Palette.muted; font.pixelSize: Theme.fs(11)
                            }
                            Repeater {
                                model: ccPanel._bluetooth.enabled ? ccPanel._bluetooth.devices : []
                                delegate: Rectangle {
                                    required property var modelData
                                    Layout.fillWidth: true
                                    implicitHeight: 46
                                    radius: 14
                                    color: modelData.connected
                                        ? Qt.rgba(Pal.Palette.accent.r, Pal.Palette.accent.g, Pal.Palette.accent.b, 0.129)
                                        : (btRowMA.containsMouse ? Qt.rgba(Pal.Palette.ink.r, Pal.Palette.ink.g, Pal.Palette.ink.b, 0.071) : Qt.rgba(Pal.Palette.ink.r, Pal.Palette.ink.g, Pal.Palette.ink.b, 0.031))
                                    border.width: 1
                                    border.color: modelData.connected ? Qt.rgba(Pal.Palette.accent.r, Pal.Palette.accent.g, Pal.Palette.accent.b, 0.231) : "transparent"
                                    Behavior on color { ColorAnimation { duration: Theme.dur(130) } }

                                    MouseArea {
                                        id: btRowMA; anchors.fill: parent; hoverEnabled: true
                                    }

                                    RowLayout {
                                        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: 8 }
                                        spacing: 10
                                        Rectangle {
                                            implicitWidth: 30; implicitHeight: 30; radius: 15
                                            color: modelData.connected ? Pal.Palette.accent : Qt.rgba(Pal.Palette.ink.r, Pal.Palette.ink.g, Pal.Palette.ink.b, 0.094)
                                            C.Icon {
                                                anchors.centerIn: parent
                                                width: 15; height: 15
                                                kind: "bluetooth"
                                                tint: modelData.connected ? Theme.solidPanel : Pal.Palette.text
                                            }
                                        }
                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 1
                                            Text {
                                                text: modelData.name
                                                color: Pal.Palette.text; font.pixelSize: Theme.fs(12.5); font.weight: modelData.connected ? Font.DemiBold : Font.Medium
                                                elide: Text.ElideRight; Layout.fillWidth: true
                                            }
                                            Text {
                                                text: modelData.connected ? "Connected" : (modelData.paired ? "Paired" : "Available")
                                                color: modelData.connected ? Pal.Palette.accent : Pal.Palette.muted
                                                font.pixelSize: Theme.fs(10); font.weight: modelData.connected ? Font.DemiBold : Font.Normal
                                            }
                                        }
                                        Rectangle {
                                            implicitWidth: btTxt.implicitWidth + 18; implicitHeight: 26; radius: 13
                                            color: btMA.containsMouse ? Qt.rgba(Pal.Palette.accent.r, Pal.Palette.accent.g, Pal.Palette.accent.b, 0.2) : Qt.rgba(Pal.Palette.accent.r, Pal.Palette.accent.g, Pal.Palette.accent.b, 0.118)
                                            C.LiquidBounce {
                                                id: btBounce
                                                hovered: btMA.containsMouse
                                                pressed: btMA.pressed
                                                hoverScale: 1.08
                                                maxPull: 1.8
                                            }
                                            transform: [btBounce.scaleTransform, btBounce.translateTransform]
                                            Behavior on color { ColorAnimation { duration: Theme.dur(130) } }
                                            C.GlassHighlight { radius: 13; active: Pal.Palette.liquidGlass; ink: Pal.Palette.ink }
                                            Text {
                                                id: btTxt; anchors.centerIn: parent
                                                text: modelData.connected ? "Disconnect" : (modelData.paired ? "Connect" : "Pair")
                                                color: Pal.Palette.accent; font.pixelSize: Theme.fs(10.5); font.weight: Font.Medium
                                            }
                                            MouseArea {
                                                id: btMA; anchors.fill: parent; hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    const act = modelData.connected ? "bt_disconnect"
                                                              : (modelData.paired ? "bt_connect" : "bt_pair")
                                                    ccPanel._cmd({ cmd: "action", action: act, value: modelData.address })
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

            // ── Power profile (Travelling Glass Lens) ─────────────────────
            Rectangle {
                id: profileBar
                Layout.fillWidth: true
                implicitHeight: 38
                radius: 19
                visible: ccPanel._profiles.profiles.length > 0
                color: (profileHover.hovered || hoveredIdx >= 0) ? Qt.rgba(1, 1, 1, Pal.Palette.liquidGlass ? 0.06 : 0.08) : Pal.Palette.surface
                border.color: (profileHover.hovered || hoveredIdx >= 0) ? Pal.Palette.glassEdge : Pal.Palette.surfaceEdge
                border.width: 1
                Behavior on color { ColorAnimation { duration: Theme.dur(140) } }
                Behavior on border.color { ColorAnimation { duration: Theme.dur(140) } }

                property int hoveredIdx: -1
                property int pressedIdx: -1
                readonly property int activeIndex: Math.max(0, ccPanel._profiles.profiles.indexOf(ccPanel.activeProfile))
                readonly property bool isBarHovered: profileHover.hovered || hoveredIdx >= 0

                // Sliding glass lens indicator
                Rectangle {
                    id: profileLens
                    readonly property var targetItem: profileRep.itemAt(profileBar.activeIndex)
                    visible: !!targetItem && ccPanel.activeProfile !== ""
                    y: 3
                    height: parent.height - 6
                    radius: height / 2
                    x: targetItem ? (profileRow.x + targetItem.x) : 3
                    width: targetItem ? targetItem.width : 0
                    color: profileBar.isBarHovered
                        ? Qt.rgba(Pal.Palette.accent.r, Pal.Palette.accent.g, Pal.Palette.accent.b, 0.34)
                        : Qt.rgba(Pal.Palette.accent.r, Pal.Palette.accent.g, Pal.Palette.accent.b, 0.22)
                    border.color: profileBar.isBarHovered
                        ? Qt.lighter(Pal.Palette.accent, 1.15)
                        : Qt.rgba(Pal.Palette.accent.r, Pal.Palette.accent.g, Pal.Palette.accent.b, 0.45)
                    border.width: 1
                    C.LiquidBounce {
                        id: lensBounce
                        trackHover: false
                        hovered: profileBar.isBarHovered
                        pressed: profileBar.pressedIdx >= 0
                        hoverScale: 1.065
                        pressScaleX: 1.09
                        pressScaleY: 0.92
                        impulse: 0.045
                        maxPull: 0
                    }
                    transform: [lensBounce.scaleTransform, lensBounce.translateTransform]
                    Behavior on x { SpringAnimation { spring: Theme.springSnappy.spring; damping: Theme.springSnappy.damping } }
                    Behavior on width { SpringAnimation { spring: Theme.springSnappy.spring; damping: Theme.springSnappy.damping } }
                    Behavior on color { ColorAnimation { duration: Theme.dur(140) } }
                    Behavior on border.color { ColorAnimation { duration: Theme.dur(140) } }
                    C.GlassHighlight {
                        radius: profileLens.radius; active: Pal.Palette.liquidGlass; ink: Pal.Palette.ink
                        rimStrength: profileBar.isBarHovered ? 1.35 : 1.0
                        sheenStrength: profileBar.isBarHovered ? 1.40 : 1.0
                    }
                }

                HoverHandler { id: profileHover }

                RowLayout {
                    id: profileRow
                    anchors { fill: parent; margins: 3 }
                    spacing: 4
                    Repeater {
                        id: profileRep
                        model: ccPanel._profiles.profiles
                        delegate: Item {
                            required property string modelData
                            required property int index
                            readonly property bool active: ccPanel.activeProfile === modelData
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            C.LiquidBounce {
                                id: profBounce
                                hovered: pMA.containsMouse
                                pressed: pMA.pressed
                                hoverScale: 1.07
                                pressScaleX: 0.96
                                pressScaleY: 0.90
                                maxPull: 1.6
                            }
                            transform: [profBounce.scaleTransform, profBounce.translateTransform]

                            Rectangle {
                                anchors.fill: parent
                                radius: height / 2
                                color: !active && pMA.containsMouse ? Qt.rgba(1, 1, 1, Pal.Palette.liquidGlass ? 0.10 : 0.12) : "transparent"
                                Behavior on color { ColorAnimation { duration: Theme.dur(120) } }
                            }
                            Text {
                                anchors.centerIn: parent
                                text: ccPanel.profileLabels[modelData] || modelData
                                color: active ? Pal.Palette.accent : (pMA.containsMouse ? Pal.Palette.text : Pal.Palette.textSecondary)
                                font.pixelSize: Theme.fs(11); font.weight: active ? Font.DemiBold : Font.Normal
                            }
                            MouseArea {
                                id: pMA; anchors.fill: parent; hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onContainsMouseChanged: {
                                    if (containsMouse) profileBar.hoveredIdx = index
                                    else if (profileBar.hoveredIdx === index) profileBar.hoveredIdx = -1
                                }
                                onPressedChanged: {
                                    if (pressed) profileBar.pressedIdx = index
                                    else if (profileBar.pressedIdx === index) profileBar.pressedIdx = -1
                                }
                                onClicked: {
                                    ccPanel._optimisticProfile = modelData
                                    profileSettleTimer.restart()
                                    ccPanel._cmd({ cmd: "action", action: "power_profile", value: modelData })
                                }
                            }
                        }
                    }
                }
            }

            // ── Sliders container: glass card holding slider controls ──
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: sliders.implicitHeight + 32
                radius: 22
                color: slidersBounce.isHovered ? Qt.rgba(1, 1, 1, Pal.Palette.liquidGlass ? 0.045 : 0.08) : ccPanel.cardFill
                border.color: slidersBounce.isHovered ? Qt.rgba(1, 1, 1, 0.16) : ccPanel.cardEdge
                border.width: Pal.Palette.liquidGlass ? 0 : 1
                z: slidersBounce.isHovered ? 2 : 0
                HoverHandler { id: slidersHH }
                C.LiquidBounce {
                    id: slidersBounce
                    hovered: slidersHH.hovered
                    hoverScale: 1.008
                    impulse: 0.004
                    maxPull: 0
                    springX: 4.5
                    springY: 4.0
                    dampingX: 0.36
                    dampingY: 0.34
                }
                transform: [slidersBounce.scaleTransform, slidersBounce.translateTransform]
                Behavior on color { ColorAnimation { duration: Theme.dur(150) } }
                Behavior on border.color { ColorAnimation { duration: Theme.dur(150) } }

                C.GlassHighlight {
                    radius: 22; active: Pal.Palette.liquidGlass; ink: Pal.Palette.ink
                    hovered: slidersBounce.isHovered
                    rimStrength: slidersBounce.isHovered ? 1.42 : 1.0
                    sheenStrength: slidersBounce.isHovered ? 1.52 : 1.0
                }

                ColumnLayout {
                    id: sliders
                    anchors { fill: parent; margins: 16 }
                    spacing: 16

                    SleekSlider {
                        id: ccVolSlider
                        kind: ccPanel.store.audio.muted ? "mute"
                              : ccPanel.store.audio.volume > 33 ? "volume" : "volLow"
                        label: "Volume"
                        value: ccPanel.store.audio.muted ? 0 : ccPanel.store.audio.volume
                        muted: ccPanel.store.audio.muted
                        onMoved: (v) => ccPanel._cmd({ cmd: "action", action: "set_volume", value: v })
                    }
                    SleekSlider {
                        id: ccBrightSlider
                        kind: "sun"
                        label: "Brightness"
                        lo: 5
                        value: ccPanel._brightness.percent
                        onMoved: (v) => ccPanel._cmd({ cmd: "action", action: "set_brightness", value: v })
                    }
                }
            }

            // ── Power row ─────────────────────────────────────────────────
            GridLayout {
                Layout.fillWidth: true
                Layout.topMargin: 2
                columns: 4
                columnSpacing: 8

                Repeater {
                    model: [
                        { kind: "lock",    label: "Lock",    act: "lock",     hot: false },
                        { kind: "moon",    label: "Sleep",   act: "suspend",  hot: false },
                        { kind: "restart", label: "Restart", act: "restart",  hot: false },
                        { kind: "power",   label: "Power",   act: "shutdown", hot: true  }
                    ]
                    delegate: ColumnLayout {
                        required property var modelData
                        Layout.fillWidth: true
                        spacing: 8

                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 54; radius: 18
                            color: actMA.containsMouse
                                   ? (modelData.hot ? "#33e94560" : Qt.rgba(Pal.Palette.ink.r, Pal.Palette.ink.g, Pal.Palette.ink.b, actMA.pressed ? 0.09 : 0.06))
                                   : (modelData.hot ? "#18e94560" : Qt.rgba(Pal.Palette.ink.r, Pal.Palette.ink.g, Pal.Palette.ink.b, 0.03))
                            border.color: actMA.containsMouse ? (modelData.hot ? "#66e94560" : Pal.Palette.glassEdge) : Qt.rgba(Pal.Palette.ink.r, Pal.Palette.ink.g, Pal.Palette.ink.b, 0.078)
                            border.width: (Pal.Palette.liquidGlass && !modelData.hot && !actMA.containsMouse) ? 0 : 1
                            C.LiquidBounce {
                                id: actBounce
                                hovered: actMA.containsMouse
                                pressed: actMA.pressed
                                hoverScale: 1.08
                                pressScaleX: 0.96
                                pressScaleY: 0.90
                                maxPull: 2.2
                            }
                            transform: [actBounce.scaleTransform, actBounce.translateTransform]
                            Behavior on color { ColorAnimation { duration: Theme.dur(150) } }
                            C.GlassHighlight { radius: 18; active: Pal.Palette.liquidGlass; ink: Pal.Palette.ink; rimStrength: 0.9; sheenStrength: 0.95 }
                            C.Icon {
                                anchors.centerIn: parent
                                width: 26; height: 26
                                stroke: 1.85
                                kind: modelData.kind
                                hierarchical: true
                                secondaryOpacity: 0.68
                                tint: String(modelData.hot ? "#f0708a" : Pal.Palette.text)
                                scale: actMA.containsMouse ? 1.08 : 1.0
                                Behavior on scale { SpringAnimation { spring: Theme.springInteractive.spring; damping: Theme.springInteractive.damping } }
                            }
                            MouseArea {
                                id: actMA; anchors.fill: parent; hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: ccPanel._cmd({ cmd: "action", action: modelData.act })
                            }
                        }
                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: modelData.label
                            color: Pal.Palette.textSecondary; font.pixelSize: Theme.fs(10.5); font.weight: Font.Medium
                        }
                    }
                }
            }

            Item { Layout.preferredHeight: 2 }
        }
    }
    }

    C.LiquidWarpOverlay {
        sourceItem: warpHost
        motion: motion
        anchorX: (ccPanel.padX + ccPanel.flt + ccPanel.bodyW - ccPanel.anchorWidth / 2) / Math.max(1, warpHost.width)
        anchorY: 0.0
    }
}
