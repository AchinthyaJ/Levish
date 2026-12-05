// Session toggles: caffeine (keep the screen awake) and night light (hyprsunset).
//
// • Caffeine is runtime state. It holds a systemd idle inhibitor while on and is not saved.
// • Night light is saved in config.json. While on, one hyprsunset process runs with the chosen temperature.
// Both are plain processes: turning them off stops them.
import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: svc
    required property var themeStore

    property bool caffeine: false
    // "off" | "on" | "unavailable"
    property string nightStatus: "off"

    function setCaffeine(on) { svc.caffeine = !!on }

    // Caffeine: a systemd idle inhibitor for as long as the process runs.
    Process {
        id: caffeineProc
        running: svc.caffeine
        command: ["systemd-inhibit", "--what=idle", "--who=Levish", "--why=Caffeine is on in Levish Settings", "--mode=block", "sleep", "infinity"]
        onExited: (code) => {
            // If the inhibitor dies on its own, reflect that: caffeine is no longer on.
            if (svc.caffeine) svc.caffeine = false
            if (code !== 0 && code !== 143 && code !== 15) console.warn("caffeine: systemd-inhibit exited with " + code)
        }
    }

    // Night light: hyprsunset as a background process.
    // Debounced and serialized so rapid config loads (enabled + temperature together)
    // never spawn overlapping hyprsunset processes fighting over hyprland_ctm_control_v1.
    Process {
        id: nightProc
        stderr: StdioCollector { id: nightErr }
        onExited: (code) => {
            if (svc._stoppingNight) {
                svc._stoppingNight = false
                if (svc._pendingNightApply) {
                    svc._pendingNightApply = false
                    nightDebounce.restart()
                }
                return
            }
            if (!svc.themeStore.nightlightEnabled) { svc.nightStatus = "off"; return }
            if (code !== 0) { svc.nightStatus = "unavailable"; console.warn("night light: " + nightErr.text) }
        }
    }
    property bool _stoppingNight: false
    property bool _pendingNightApply: false

    Timer {
        id: nightDebounce
        interval: 80
        onTriggered: svc._syncNightLight()
    }

    function _syncNightLight() {
        if (!svc.themeStore || svc.themeStore.status === "loading") return
        if (nightProc.running) {
            svc._stoppingNight = true
            svc._pendingNightApply = true
            nightProc.running = false
            return
        }
        if (!svc.themeStore.nightlightEnabled) {
            svc.nightStatus = "off"
            return
        }
        nightProc.command = ["hyprsunset", "-t", String(svc.themeStore.nightlightTemp)]
        nightProc.running = true
        svc.nightStatus = "on"
    }

    function applyNightLight() {
        nightDebounce.restart()
    }

    Component.onCompleted: applyNightLight()
    Connections {
        target: svc.themeStore
        function onStatusChanged() { svc.applyNightLight() }
        function onNightlightEnabledChanged() { svc.applyNightLight() }
        function onNightlightTempChanged() { svc.applyNightLight() }
    }
}
