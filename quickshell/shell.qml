//@ pragma UseQApplication
// Levish — Quickshell root. Unified Top Bar + performance panel + control center + power menu + dock + launcher + settings.
// UseQApplication lets tray items open their native menus (SystemTrayItem.display needs it).
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Hyprland
import "common"
import "common" as Pal
import "hypr/HyprCompat.js" as HyprCompat
import "bar"
import "dashboard"
import "controls"
import "dock"
import "launcher"
import "settings"
import "wallpaper"
import "notifications"
import "osd"
import "clipboard"
import "hypr"
import "session"
import "lock"
import "audio"
import "workspaces"
import "island"

ShellRoot {
    id: root

    ThemeStore { id: themeStore }
    AudioService { id: audioService }
    // The colour palette reads its values from this store. Set through the alias import: the bare
    // name does not reach the singleton from this file.
    property bool _hyprVersionReady: false
    Process {
        id: hyprVersionProc
        command: ["hyprctl", "version", "-j"]
        stdout: StdioCollector { id: hyprVersionOut }
        onExited: (code) => {
            if (code === 0) {
                HyprCompat.setVersionFromOutput(hyprVersionOut.text)
            }
            root._hyprVersionReady = true
            root.syncLayerBlur()
        }
    }

    Component.onCompleted: {
        Pal.Palette.store = themeStore
        hyprVersionProc.running = true
    }
    readonly property var themeStoreObj: themeStore
    Data { id: dataStore }
    readonly property var store: dataStore
    // Explicit handle for the island state, so bars and overlays never resolve the name to their own property.
    readonly property var islandStateObj: islandState

    // ── Compositor backdrop blur (Hyprland 0.57 Lua layer_rule) ──────────
    // Lightweight 2-pass Kawase blur with high vibrancy on the shell's glass
    // surfaces in Liquid Glass mode. Using ignore_alpha = 0.10 keeps fullscreen
    // click-catcher scrims (like the app menu backdrop) unblurred while blurring
    // the actual glass cards and panels.
    Process { id: blurProc }
    function syncLayerBlur() {
        if (!root._hyprVersionReady || themeStore.status === "loading") return
        const on = themeStore.surfaceStyle === "liquid"
        const blurLayers = [
            { name: "levish-blur-bar",           ns: "^levish-bar$" },
            { name: "levish-blur-cc",            ns: "^levish-cc$" },
            { name: "levish-blur-panel",         ns: "^levish-panel$" },
            { name: "levish-blur-dock",          ns: "^levish-dock$" },
            { name: "levish-blur-launcher",      ns: "^levish-launcher$" },
            { name: "levish-blur-dock-menu",     ns: "^levish-dock-menu$" },
            { name: "levish-blur-tray-menu",     ns: "^levish-tray-menu$" },
            { name: "levish-blur-power-menu",    ns: "^levish-power-menu$" },
            { name: "levish-blur-notifications", ns: "^levish-notifications$" },
            { name: "levish-blur-osd",           ns: "^levish-osd$" },
            { name: "levish-blur-island",        ns: "^levish-island$" },
            { name: "levish-blur-island-notif",   ns: "^levish-island-notif$" }
        ]
        const noBlurLayers = [
            { name: "levish-blur-workspaces",    ns: "^levish-workspaces$" }
        ]
        blurProc.running = false
        blurProc.command = HyprCompat.blurCommand(on, blurLayers, noBlurLayers)
        blurProc.running = true
    }
    Connections {
        target: themeStore
        function onSurfaceStyleChanged() { root.syncLayerBlur() }
        function onStatusChanged() { if (themeStore.status !== "loading") root.syncLayerBlur() }
    }

    // ── Application dock: one instance, shared by every dock window ──
    DockSettings { id: dockSettings; themeStore: root.themeStoreObj }
    DockModel { id: dockModel; dockConfig: dockSettings }
    readonly property var dockConfig: dockSettings
    readonly property var dockState: dockModel
    property bool launcherOpen: false
    property bool powerOpen: false
    property bool settingsOpen: false
    property bool workspaceOverlayOpen: false
    property bool workspaceOverlayAutoHide: false
    property int workspaceOverlayPulse: 0
    property double _suppressAutoOverlayUntil: 0

    function suppressAutoOverlay(ms) {
        const until = Date.now() + (ms || 500)
        if (until > root._suppressAutoOverlayUntil) root._suppressAutoOverlayUntil = until
    }

    function stepWorkspace(delta) {
        const raw = Hyprland.workspaces && Hyprland.workspaces.values !== undefined
            ? Hyprland.workspaces.values : (Hyprland.workspaces || [])
        const list = []
        for (let i = 0; i < raw.length; i++) {
            const id = Number(raw[i].id)
            if (id > 0) list.push(raw[i])
        }
        list.sort((a, b) => Number(a.id) - Number(b.id))

        root.launcherOpen = false
        root.ccOpen = false
        root.powerOpen = false
        root.workspaceOverlayAutoHide = true
        root.workspaceOverlayOpen = true
        root.workspaceOverlayPulse++

        if (list.length > 1) {
            let cur = 0
            for (let i = 0; i < list.length; i++) {
                if (list[i].focused) { cur = i; break }
            }
            const next = (cur + delta + list.length) % list.length
            Hyprland.dispatch(HyprCompat.dispatchFocusWorkspace(list[next].id))
        }
    }

    Connections {
        target: dockModel
        function onLauncherRequested() { root.launcherOpen = !root.launcherOpen }
    }

    Variants {
        model: dockSettings.targetScreens
        delegate: Scope {
            required property var modelData
            Dock {
                screen: modelData
                dockState: root.dockState
                dockConfig: root.dockConfig
            }
            Launcher {
                themeStore: root.themeStoreObj
                screen: modelData
                dockState: root.dockState
                open: root.launcherOpen && modelData === dockSettings.targetScreens[0]
                onCloseRequested: root.launcherOpen = false
            }
        }
    }

    // ── Keyboard shortcuts ─────────────────────────────────────────────
    // Hyprland binds call scripts/levish-ipc.sh, which calls these functions:
    //   qs -p <quickshell dir> ipc call levish <function>
    IpcHandler {
        target: "levish"

        function toggleLauncher() {
            root.workspaceOverlayOpen = false
            root.launcherOpen = !root.launcherOpen
        }
        function toggleWorkspaceOverlay() {
            root.launcherOpen = false
            root.ccOpen = false
            root.powerOpen = false
            root.workspaceOverlayAutoHide = false
            root.workspaceOverlayOpen = !root.workspaceOverlayOpen
        }
        function openWorkspaceOverlay() {
            root.launcherOpen = false
            root.ccOpen = false
            root.powerOpen = false
            root.workspaceOverlayAutoHide = false
            root.workspaceOverlayOpen = true
        }
        function closeWorkspaceOverlay() { root.workspaceOverlayOpen = false }
        function workspaceNext() { root.stepWorkspace(1) }
        function workspacePrev() { root.stepWorkspace(-1) }
        function toggleControlCenter() {
            root.powerOpen = false
            root.settingsOpen = false
            root.ccOpen = !root.ccOpen
        }
        function togglePerformance() { root.panelState = !root.panelState }
        function toggleIsland() {
            root.ccOpen = false
            root.powerOpen = false
            root.settingsOpen = false
            root.panelState = false
            if (root.islandOpen) {
                root.islandOpen = false
            } else {
                const s0 = Quickshell.screens && Quickshell.screens.length > 0 ? Quickshell.screens[0].name : ""
                root.islandScreenName = s0 || ""
                root.islandOpen = true
            }
        }
        function togglePowerMenu() {
            root.ccOpen = false
            root.settingsOpen = false
            root.powerOpen = !root.powerOpen
        }
        function toggleSettings() {
            root.ccOpen = false
            root.powerOpen = false
            root.settingsOpen = !root.settingsOpen
        }
        // Persisted: showing or hiding the dock is a configuration change, like in Settings.
        function toggleDock() { themeStore.set("dock.enabled", !themeStore.dockEnabled) }
        // Used by the Settings wallpaper page and by scripts: sets the wallpaper image path.
        function setWallpaper(path) { themeStore.set("wallpaper.path", path) }
        function setWallpaperFit(fit) { themeStore.set("wallpaper.fit", fit) }
        function toggleWallpaperRotate() { themeStore.set("wallpaper.auto_rotate", !themeStore.wallpaperAutoRotate) }
        // Read-only status for scripts and debugging: config state and the active wallpaper path.
        function wallpaperStatus() { return themeStore.status + " " + themeStore.wallpaperPath + " (" + themeStore.wallpaperFit + ")" }
        function lock() { lockService.lockNow() }
        function unlock() { lockService.unlock() }
        function isLocked() { return lockService.isLocked }
        // Keyboard brightness keys (XF86MonBrightnessUp / Down): one 5 % step each.
        function brightnessUp() { root.adjustBrightness(5) }
        function brightnessDown() { root.adjustBrightness(-5) }
    }

    // ── Notifications: one server for the session, one popup window ──
    NotificationService {
        id: notifications
        themeStore: root.themeStoreObj
        isAppSnoozedFn: (appName) => islandState.isAppSnoozed(appName)
        shouldHandleInIslandFn: (n) => islandState.shouldHandleNotificationInIsland(n)
    }

    // ── Clipboard history (text, in memory, opt-in in Settings) ──
    ClipboardService { id: clipboardHistory; themeStore: root.themeStoreObj }

    // Read-only Hyprland queries (keybinds, monitors) for the Keyboard and Displays pages.
    HyprQuery { id: hyprQuery }

    // Drag windows (via Hyprland move-window bind or bar title) onto workspace dots.
    WindowDragService {
        id: windowDrag
        onWorkspaceMoved: root.suppressAutoOverlay(500)
    }

    // Dynamic Island state, per-app audio, reminders, usage timer, pomodoro, and notifications.
    IslandState {
        id: islandState
        store: root.store
        themeStore: root.themeStoreObj
        audioService: audioService
        notifications: notifications
    }

    // Night light (hyprsunset) and caffeine (idle inhibitor).
    SessionTools { id: sessionTools; themeStore: root.themeStoreObj }

    // Lock screen (hyprlock look) and idle locking (hypridle).
    LockService { id: lockService; themeStore: root.themeStoreObj; store: root.store }

    NotificationPopups { service: notifications; themeStore: root.themeStoreObj }

    // ── On-screen display: volume, brightness and keyboard layout ──
    Osd { themeStore: root.themeStoreObj }

    // Settings window overlay
    SettingsWindow {
        themeStore: root.themeStoreObj
        notifications: notifications
        clipboard: clipboardHistory
        hypr: hyprQuery
        session: sessionTools
        lock: lockService
        audio: audioService
        open: root.settingsOpen
        onCloseRequested: root.settingsOpen = false
    }

    // ── Performance panel: opened and closed by clicking the island ──
    // It stays open until the island is clicked again or another window takes focus.
    property bool panelState: false

    // ── Control Center, Power Menu & Dynamic Island toggles ───────────
    property bool ccOpen: false
    property bool islandOpen: false
    property string islandScreenName: ""

    // Close control center, power menu, perf panel and island overlay on window focus change,
    // and optionally show the workspace overlay when Hyprland switches workspaces.
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if ((root.ccOpen || root.powerOpen || root.panelState || root.islandOpen) && (event.name === "activewindow" || event.name === "activewindowv2")) {
                root.ccOpen = false
                root.powerOpen = false
                root.panelState = false
                root.islandOpen = false
            }
            if ((event.name === "workspace" || event.name === "workspacev2") && root.themeStoreObj.workspaceOverlayOnSwitch) {
                if (Date.now() < root._suppressAutoOverlayUntil) return
                if (!root.workspaceOverlayOpen) root.workspaceOverlayAutoHide = true
                root.workspaceOverlayOpen = true
                root.workspaceOverlayPulse++
            }
        }
    }

    // ── Control socket sender for power menu, shell actions and keys ──
    // Commands go out one at a time, in order. Nothing is dropped while one is in flight:
    // brightness steps are relative, so a key press that was queued must still be sent.
    Process {
        id: ctrlProc
        stdout: StdioCollector {}
        stderr: StdioCollector {}
        onRunningChanged: if (!running) root.pumpControl()
    }

    property var controlQueue: []

    function pumpControl() {
        if (ctrlProc.running || controlQueue.length === 0) return
        const json = controlQueue[0]
        controlQueue = controlQueue.slice(1)
        const script = "import socket,sys; s=socket.socket(socket.AF_UNIX); s.connect('/tmp/levish/control.sock'); s.sendall(sys.argv[1].encode()); s.shutdown(socket.SHUT_WR); print(s.recv(4096).decode())"
        ctrlProc.command = ["python3", "-c", script, json]
        ctrlProc.running = true
    }

    function sendControl(payload) {
        controlQueue = controlQueue.concat([JSON.stringify(payload)])
        pumpControl()
    }

    function sendAction(act) {
        if (act === "lock") {
            lockService.lockNow()
            return
        }
        sendControl({ cmd: "action", action: act })
    }

    // Keyboard brightness: a relative step handled by the backend (brightnessctl), which clamps 1–100 %.
    function adjustBrightness(delta) {
        sendControl({ cmd: "action", action: "adjust_brightness", value: delta })
    }

    // Wallpaper: applied through hyprpaper whenever the chosen path changes.
    WallpaperService { themeStore: root.themeStoreObj }

    // One scope per screen: the unified top bar and the drop-downs that grow out of it
    Variants {
        model: Quickshell.screens
        delegate: Scope {
            id: monitor
            required property var modelData

            Wallpaper {
                screen: monitor.modelData
                themeStore: root.themeStoreObj
            }

            Bar {
                id: bar
                screen: monitor.modelData
                store: root.store
                dragService: windowDrag
                islandState: root.islandStateObj
                notifOpen: monitor.modelData === Quickshell.screens[0] && !!root.islandStateObj && root.islandStateObj.mode === "notification"
                onTrayMenuRequested: (item, x) => trayMenu.openFor(item, x)
                themeStore: root.themeStoreObj
                onPerfClicked: {
                    root.ccOpen = false
                    root.powerOpen = false
                    root.settingsOpen = false
                    root.islandOpen = false
                    root.panelState = !root.panelState
                }
                onStatusClicked: {
                    root.powerOpen = false
                    root.settingsOpen = false
                    root.islandOpen = false
                    root.panelState = false
                    root.ccOpen = !root.ccOpen
                }
                onPowerClicked: {
                    root.ccOpen = false
                    root.settingsOpen = false
                    root.islandOpen = false
                    root.panelState = false
                    root.powerOpen = !root.powerOpen
                }
                onSettingsClicked: {
                    root.ccOpen = false
                    root.powerOpen = false
                    root.islandOpen = false
                    root.panelState = false
                    root.settingsOpen = !root.settingsOpen
                }
                onIslandClicked: {
                    root.ccOpen = false
                    root.powerOpen = false
                    root.settingsOpen = false
                    root.panelState = false
                    const sName = monitor.modelData.name || ""
                    if (root.islandOpen && root.islandScreenName === sName) {
                        root.islandOpen = false
                    } else {
                        root.islandScreenName = sName
                        root.islandOpen = true
                    }
                }
                onBackgroundClicked: {
                    root.panelState = false
                    root.ccOpen = false
                    root.powerOpen = false
                    root.islandOpen = false
                }
                onWorkspaceAction: root.suppressAutoOverlay(500)
                perfOpen: root.panelState
                statusOpen: root.ccOpen
                powerOpen: root.powerOpen
                settingsOpen: root.settingsOpen
                islandOpen: root.islandOpen && (root.islandScreenName === "" || root.islandScreenName === monitor.modelData.name)
            }

            IslandOverlay {
                screen: monitor.modelData
                store: root.store
                themeStore: root.themeStoreObj
                islandState: root.islandStateObj
                anchorWidth: bar.islandWidth
                open: root.islandOpen && (root.islandScreenName === "" ? monitor.modelData === Quickshell.screens[0] : root.islandScreenName === monitor.modelData.name)
                onCloseRequested: root.islandOpen = false
            }

            // Big notification card under the island (primary screen only).
            IslandNotifCard {
                screen: monitor.modelData
                active: monitor.modelData === Quickshell.screens[0]
                themeStore: root.themeStoreObj
                islandState: root.islandStateObj
                anchorWidth: bar.islandWidth
            }

            // Fullscreen click catcher underneath Overlay panels so clicking anywhere else closes them.
            PanelWindow {
                screen: monitor.modelData
                visible: root.panelState || root.ccOpen || root.powerOpen
                color: "transparent"
                exclusiveZone: 0
                WlrLayershell.namespace: "levish-panel-catch"
                WlrLayershell.layer: WlrLayer.Top
                anchors { top: true; bottom: true; left: true; right: true }

                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.AllButtons
                    onPressed: {
                        root.panelState = false
                        root.ccOpen = false
                        root.powerOpen = false
                    }
                }
            }

            PerfPanel {
                screen: monitor.modelData
                store: root.store
                anchorLeft: bar.perfLeft
                anchorWidth: bar.perfWidth
                floating: bar.islands
                barHeight: bar.implicitHeight   // islands fill the window, so this is their bottom edge
                open: root.panelState
                onCloseRequested: root.panelState = false
            }

            ControlCenter {
                screen: monitor.modelData
                store: root.store
                themeStore: root.themeStoreObj
                notifications: notifications
                anchorRight: bar.statusRight
                anchorWidth: bar.statusWidth
                floating: bar.islands
                barHeight: bar.implicitHeight   // islands fill the window, so this is their bottom edge
                open: root.ccOpen
                onCloseRequested: root.ccOpen = false
                onSettingsRequested: {
                    root.ccOpen = false
                    root.settingsOpen = true
                }
            }

            // Styled context menu for tray apps (one per screen, opened by the bar).
            TrayMenu { id: trayMenu; screen: monitor.modelData }

            PowerMenu {
                screen: monitor.modelData
                anchorRight: bar.powerRight
                anchorWidth: bar.powerWidth
                open: root.powerOpen
                onCloseRequested: root.powerOpen = false
                onActionTriggered: (act) => root.sendAction(act)
            }

            WorkspaceOverlay {
                screen: monitor.modelData
                dockState: root.dockState
                themeStore: root.themeStoreObj
                autoHideMode: root.workspaceOverlayAutoHide
                autoHideMs: root.themeStoreObj.workspaceOverlayTimeout
                pulse: root.workspaceOverlayPulse
                open: root.workspaceOverlayOpen && (
                    Hyprland.focusedMonitor
                    ? Hyprland.focusedMonitor.name === monitor.modelData.name
                    : monitor.modelData === Quickshell.screens[0]
                )
                onWorkspaceStepped: (delta) => root.stepWorkspace(delta)
                onWorkspacePicked: root.suppressAutoOverlay(500)
                onCloseRequested: root.workspaceOverlayOpen = false
            }
        }
    }
}
