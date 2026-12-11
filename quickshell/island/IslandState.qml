// Central state, persistence, and priority coordinator for the Dynamic Island.
// Instantiated once in shell.qml and shared across all bars and overlays.
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import "AppMatcher.js" as Matcher
import "../hypr/HyprCompat.js" as HyprCompat

Item {
    id: svc

    required property var store
    required property var themeStore
    required property var audioService
    required property var notifications

    // Track PipeWire stream objects directly so volume/mute properties stay reactive.
    PwObjectTracker {
        objects: svc.audioService ? svc.audioService.streams : []
    }

    // ── Persistence (~/.local/state/levish/island-data.json) ───────────────
    readonly property string home: Quickshell.env("HOME") || ""
    readonly property string stateDir: {
        const xdg = Quickshell.env("XDG_STATE_HOME")
        if (xdg && xdg !== "") return xdg + "/levish"
        if (home && home !== "") return home + "/.local/state/levish"
        return "/tmp/levish"
    }
    readonly property string stateFilePath: stateDir + "/island-data.json"

    property var appVolumes: ({})      // appKey -> { volume: 0..1, muted: bool }
    property var reminders: []         // [{ id, appKey, appName, text, kind, dueAt, armedReturn, done, createdAt }]
    property string usageDate: ""      // YYYY-MM-DD
    property var usageSeconds: ({})    // appKey -> int seconds focused today
    property var pomodoros: ({})       // appKey -> { running, remainingSec, totalSec, phase }
    property var snoozedApps: ({})     // appKey -> -1 (muted) or epochMs (snoozed until)
    property int revision: 0

    property bool _loaded: false
    property var _restoredStreamIds: ({})
    property int _unsavedUsageTicks: 0

    function _todayStr() {
        return Qt.formatDate(new Date(), "yyyy-MM-dd")
    }

    Process {
        id: ensureDirProc
        command: ["mkdir", "-p", svc.stateDir]
        onExited: dataFile.reload()
    }

    FileView {
        id: dataFile
        path: svc.stateFilePath
        atomicWrites: true
        printErrors: false
        onLoaded: {
            try {
                const d = JSON.parse(text())
                if (d && typeof d === "object") {
                    if (d.appVolumes && typeof d.appVolumes === "object") svc.appVolumes = d.appVolumes
                    if (Array.isArray(d.reminders)) svc.reminders = d.reminders
                    if (d.snoozedApps && typeof d.snoozedApps === "object") svc.snoozedApps = d.snoozedApps
                    if (d.pomodoros && typeof d.pomodoros === "object") svc.pomodoros = d.pomodoros
                    const today = svc._todayStr()
                    if (d.usageDate === today && d.usageSeconds && typeof d.usageSeconds === "object") {
                        svc.usageDate = today
                        svc.usageSeconds = d.usageSeconds
                    } else {
                        svc.usageDate = today
                        svc.usageSeconds = {}
                    }
                }
            } catch (e) {}
            if (!svc.usageDate) svc.usageDate = svc._todayStr()
            svc._loaded = true
            svc.revision++
            svc._restoreMatchingStreams()
        }
        onLoadFailed: {
            svc.usageDate = svc._todayStr()
            svc._loaded = true
        }
    }

    Timer {
        id: persistDebounce
        interval: 300
        repeat: false
        onTriggered: svc._writeNow()
    }

    function _schedulePersist() {
        if (!svc._loaded) return
        persistDebounce.restart()
    }

    function _writeNow() {
        if (!svc._loaded) return
        const payload = {
            appVolumes: svc.appVolumes,
            reminders: svc.reminders,
            usageDate: svc.usageDate || svc._todayStr(),
            usageSeconds: svc.usageSeconds,
            pomodoros: svc.pomodoros,
            snoozedApps: svc.snoozedApps
        }
        dataFile.setText(JSON.stringify(payload, null, 2) + "\n")
    }

    Component.onCompleted: ensureDirProc.running = true

    // ── Focused Window Context ─────────────────────────────────────────────
    readonly property string activeClass: svc.store && svc.store.activeClass ? String(svc.store.activeClass).trim() : ""
    readonly property string activeTitle: svc.store && svc.store.activeTitle ? String(svc.store.activeTitle).trim() : ""
    readonly property string activeAppKey: Matcher.normalizeKey(activeClass)
    readonly property string activeAppName: Matcher.friendlyName(activeClass)
    readonly property int activePid: {
        const tl = Hyprland.activeToplevel
        return (tl && tl.lastIpcObject && tl.lastIpcObject.pid) ? Number(tl.lastIpcObject.pid) : 0
    }

    property string _prevAppKey: ""
    onActiveAppKeyChanged: {
        const prev = svc._prevAppKey
        const cur = svc.activeAppKey
        svc._prevAppKey = cur

        // Arm any "return" reminders belonging to the app we just left
        if (prev && prev !== cur) {
            let changed = false
            const next = svc.reminders.map(r => {
                if (!r.done && r.kind === "return" && r.appKey === prev && !r.armedReturn) {
                    changed = true
                    return Object.assign({}, r, { armedReturn: true })
                }
                return r
            })
            if (changed) {
                svc.reminders = next
                svc.revision++
                svc._schedulePersist()
            }
        }

        // Fire armed "return" reminder for the newly focused app
        if (cur) {
            for (let i = 0; i < svc.reminders.length; i++) {
                const r = svc.reminders[i]
                if (!r.done && r.kind === "return" && r.armedReturn && r.appKey === cur) {
                    svc._triggerReminderFire(r)
                    break
                }
            }
        }

        if (svc._unsavedUsageTicks > 0) {
            svc._unsavedUsageTicks = 0
            svc._schedulePersist()
        }
    }

    // ── 1. Transient OSD State (System Vol/Bright & Per-App Scroll Vol, 2 s) ─
    property bool osdActive: false
    property string osdKind: "volume"       // "volume" | "brightness" | "app_volume" | "no_audio"
    property real osdLevel: 0               // 0..100
    property bool osdMuted: false
    property string osdLabel: ""
    property string osdPrefix: ""


    Timer {
        id: osdTimer
        interval: 2000
        onTriggered: svc.osdActive = false
    }

    function _parseJson(raw) {
        try { return JSON.parse(raw) } catch (e) { return null }
    }

    function _showOsd(kind, prefix, level, label, muted, ms) {
        svc.osdKind = kind
        svc.osdPrefix = prefix
        svc.osdLevel = Math.max(0, Math.min(100, Number(level) || 0))
        svc.osdLabel = label
        svc.osdMuted = !!muted
        svc.osdActive = true
        osdTimer.interval = ms || 2000
        osdTimer.restart()
    }

    // ── Per-App PipeWire Audio Matching, Persistence & Scroll/Mute ─────────
    readonly property var matchingAppStreams: {
        if (!svc.audioService || !svc.audioService.streams) return []
        return Matcher.matchAudioStreams(
            svc.activeClass,
            svc.activePid,
            svc.audioService.streams,
            (node, k) => svc.audioService.prop(node, k)
        )
    }

    readonly property bool hasAppAudio: matchingAppStreams.length > 0
    readonly property bool appAudioMuted: hasAppAudio && matchingAppStreams[0].audio ? !!matchingAppStreams[0].audio.muted : false
    readonly property int appAudioPercent: hasAppAudio && matchingAppStreams[0].audio ? Math.round(matchingAppStreams[0].audio.volume * 100) : 0

    function _appKeyForStream(node) {
        if (!node || !svc.audioService) return ""
        const iconName = svc.audioService.prop(node, "application.icon-name").toLowerCase()
        const binName = svc.audioService.prop(node, "application.process.binary").toLowerCase()
        const appName = svc.audioService.prop(node, "application.name").toLowerCase()

        // First see if the stream matches a saved key directly or via override tokens
        const savedKeys = Object.keys(svc.appVolumes || {})
        for (let i = 0; i < savedKeys.length; i++) {
            const sk = savedKeys[i]
            const toks = Matcher.classTokens(sk)
            for (let t = 0; t < toks.length; t++) {
                const tok = toks[t]
                if (iconName === tok || binName === tok || appName === tok) return sk
            }
        }
        return iconName || binName || appName
    }

    function _restoreMatchingStreams() {
        if (!svc._loaded || !svc.audioService || !svc.audioService.streams) return
        const streams = svc.audioService.streams
        for (let i = 0; i < streams.length; i++) {
            const node = streams[i]
            if (!node || svc._restoredStreamIds[node.id]) continue
            svc._restoredStreamIds[node.id] = true
            const key = svc._appKeyForStream(node)
            if (key && svc.appVolumes[key]) {
                const saved = svc.appVolumes[key]
                if (typeof saved.volume === "number") svc.audioService.setVolume(node, saved.volume)
                if (typeof saved.muted === "boolean") svc.audioService.setMuted(node, saved.muted)
            }
        }
    }

    Connections {
        target: svc.audioService
        function onAllChanged() { svc._restoreMatchingStreams() }
    }

    function _saveAppAudio(appKey, volFrac, muted) {
        if (!appKey) return
        const next = Object.assign({}, svc.appVolumes)
        next[appKey] = { volume: Math.max(0, Math.min(1, Number(volFrac))), muted: !!muted }
        svc.appVolumes = next
        svc._schedulePersist()
    }

    function setStreamVolume(node, pct) {
        if (!svc.audioService || !node) return
        const frac = Math.max(0, Math.min(1, Number(pct) / 100))
        svc.audioService.setVolume(node, frac)
        const key = svc.activeAppKey || svc._appKeyForStream(node)
        const muted = node.audio ? !!node.audio.muted : false
        svc._saveAppAudio(key, frac, muted)
    }

    function toggleStreamMute(node) {
        if (!svc.audioService || !node || !node.audio) return
        const nextMuted = !node.audio.muted
        svc.audioService.setMuted(node, nextMuted)
        const key = svc.activeAppKey || svc._appKeyForStream(node)
        svc._saveAppAudio(key, node.audio.volume, nextMuted)
    }

    function scrollFocusedAppVolume(deltaPct) {
        if (!svc.hasAppAudio) {
            svc._showOsd("no_audio", svc.activeAppName, 0, "No audio", true, 1600)
            return
        }
        const primary = svc.matchingAppStreams[0]
        const curPct = primary.audio ? Math.round(primary.audio.volume * 100) : 0
        const nextPct = Math.max(0, Math.min(100, curPct + deltaPct))
        const frac = nextPct / 100
        for (let i = 0; i < svc.matchingAppStreams.length; i++) {
            svc.audioService.setVolume(svc.matchingAppStreams[i], frac)
        }
        svc._saveAppAudio(svc.activeAppKey, frac, primary.audio ? !!primary.audio.muted : false)
        svc._showOsd("app_volume", svc.activeAppName, nextPct, nextPct + "%", false, 2000)
    }

    function toggleFocusedAppMute() {
        if (!svc.hasAppAudio) {
            svc._showOsd("no_audio", svc.activeAppName, 0, "No audio", true, 1600)
            return
        }
        const primary = svc.matchingAppStreams[0]
        const nextMuted = primary.audio ? !primary.audio.muted : true
        const curVol = primary.audio ? primary.audio.volume : 1.0
        for (let i = 0; i < svc.matchingAppStreams.length; i++) {
            svc.audioService.setMuted(svc.matchingAppStreams[i], nextMuted)
        }
        svc._saveAppAudio(svc.activeAppKey, curVol, nextMuted)
        const pct = Math.round(curVol * 100)
        svc._showOsd("app_volume", svc.activeAppName, nextMuted ? 0 : pct, nextMuted ? "Muted" : (pct + "%"), nextMuted, 2000)
    }

    // ── 2. Per-App Firing Reminder (highest persistent alert until dismissed) ─
    property var firingReminder: null       // { id, appKey, appName, text }

    Process { id: chimeProc }

    function playReminderSound(soundPath) {
        const path = soundPath || "/usr/share/sounds/freedesktop/stereo/bell.oga"
        chimeProc.running = false
        chimeProc.command = [
            "sh", "-c",
            'if command -v pw-play >/dev/null 2>&1; then exec pw-play "$1"; elif command -v paplay >/dev/null 2>&1; then exec paplay "$1"; fi',
            "sh",
            path
        ]
        chimeProc.running = true
    }

    function _triggerReminderFire(r) {
        if (!r) return
        svc.firingReminder = {
            id: r.id,
            appKey: r.appKey,
            appName: r.appName || Matcher.friendlyName(r.appKey),
            text: r.text
        }
        svc.playReminderSound(r.sound || "/usr/share/sounds/freedesktop/stereo/bell.oga")
    }

    function dismissFiringReminder(focusWindow) {
        const cur = svc.firingReminder
        svc.firingReminder = null
        if (!cur) return
        // Mark the fired reminder as done so it doesn't re-fire
        const next = svc.reminders.map(r => r.id === cur.id ? Object.assign({}, r, { done: true }) : r)
        svc.reminders = next
        svc.revision++
        svc._schedulePersist()
        if (focusWindow && cur.appKey) svc.focusAppWindow(cur.appKey)
    }

    function focusAppWindow(appKey) {
        const target = Matcher.normalizeKey(appKey)
        if (!target) return false
        const raw = Hyprland.toplevels && Hyprland.toplevels.values !== undefined
            ? Hyprland.toplevels.values : (Hyprland.toplevels || [])
        for (let i = 0; i < raw.length; i++) {
            const t = raw[i]
            const ipc = t.lastIpcObject || {}
            const cls = Matcher.normalizeKey(ipc.class || ipc.initialClass || "")
            if (cls === target) {
                const addr = String(t.address || "")
                if (addr) {
                    const norm = addr.indexOf("0x") === 0 ? addr : ("0x" + addr)
                    Hyprland.dispatch(HyprCompat.dispatchFocusWindow(norm))
                    return true
                }
            }
        }
        return false
    }

    // dueAtMs: absolute time in epoch milliseconds.
    function addTimedReminder(appKey, text, dueAtMs) {
        const key = Matcher.normalizeKey(appKey || svc.activeAppKey || "desktop")
        const trimmed = String(text || "").trim()
        if (!trimmed || !(Number(dueAtMs) > 0)) return false
        const entry = {
            id: String(Date.now()) + "-" + Math.random().toString(36).slice(2, 6),
            appKey: key,
            appName: Matcher.friendlyName(key),
            text: trimmed,
            kind: "timed",
            dueAt: Number(dueAtMs),
            armedReturn: false,
            done: false,
            createdAt: Date.now()
        }
        svc.reminders = [entry].concat(svc.reminders)
        svc.revision++
        svc._schedulePersist()
        return true
    }

    function addReturnReminder(appKey, text) {
        const key = Matcher.normalizeKey(appKey || svc.activeAppKey || "desktop")
        const trimmed = String(text || "").trim()
        if (!trimmed) return false
        const entry = {
            id: String(Date.now()) + "-" + Math.random().toString(36).slice(2, 6),
            appKey: key,
            appName: Matcher.friendlyName(key),
            text: trimmed,
            kind: "return",
            dueAt: 0,
            armedReturn: (key !== svc.activeAppKey),
            done: false,
            createdAt: Date.now()
        }
        svc.reminders = [entry].concat(svc.reminders)
        svc.revision++
        svc._schedulePersist()
        return true
    }

    function addQuickReminder(appKey, rawText) {
        const parsed = Matcher.parseQuickReminder(rawText, Date.now())
        if (!parsed) return { handled: false, ok: false }
        const ok = parsed.kind === "return"
            ? svc.addReturnReminder(appKey, parsed.text)
            : svc.addTimedReminder(appKey, parsed.text, parsed.dueAt)
        return { handled: true, ok: ok, parsed: parsed }
    }

    function toggleReminderDone(id) {
        svc.reminders = svc.reminders.map(r => r.id === id ? Object.assign({}, r, { done: !r.done }) : r)
        svc.revision++
        svc._schedulePersist()
    }

    function removeReminder(id) {
        if (svc.firingReminder && svc.firingReminder.id === id) svc.firingReminder = null
        svc.reminders = svc.reminders.filter(r => r.id !== id)
        svc.revision++
        svc._schedulePersist()
    }

    function clearDoneReminders(appKey) {
        const key = Matcher.normalizeKey(appKey)
        svc.reminders = svc.reminders.filter(r => {
            if (!r.done) return true
            if (key && r.appKey !== key) return true
            return false
        })
        svc.revision++
        svc._schedulePersist()
    }

    function remindersFor(appKey) {
        const key = Matcher.normalizeKey(appKey)
        if (!key) return svc.reminders
        return svc.reminders.filter(r => r.appKey === key)
    }

    readonly property int currentPendingReminders: {
        void svc.revision
        if (!svc.activeAppKey) return 0
        let count = 0
        for (let i = 0; i < svc.reminders.length; i++) {
            const r = svc.reminders[i]
            if (!r.done && r.appKey === svc.activeAppKey) count++
        }
        return count
    }

    // ── 3. Notifications (4 s / 7 s in Dynamic Island, with actions & per-app snooze/mute) ─
    property bool notifActive: false
    property bool notifHoverPaused: false
    property string notifApp: ""
    property string notifSummary: ""
    property string notifBody: ""
    property string notifIcon: ""
    property string notifTime: ""
    property var activeNotifObj: null
    readonly property var notifActions: (activeNotifObj && activeNotifObj.actions) ? activeNotifObj.actions : []

    Timer {
        id: notifTimer
        interval: (svc.notifActions && svc.notifActions.length > 0) ? 7000 : 4000
        running: svc.notifActive && !svc.notifHoverPaused
        onTriggered: svc.notifActive = false
    }

    Connections {
        target: svc.activeNotifObj
        function onClosed() {
            svc.activeNotifObj = null
            svc.notifActive = false
            notifTimer.stop()
        }
    }

    function isAppSnoozed(appKeyOrName) {
        const tokens = Matcher.classTokens(appKeyOrName)
        const now = Date.now()
        for (let i = 0; i < tokens.length; i++) {
            const v = svc.snoozedApps[tokens[i]]
            if (v === -1) return true
            if (typeof v === "number" && v > now) return true
        }
        return false
    }

    function snoozeApp(appKey, durationMinutes) {
        const key = Matcher.normalizeKey(appKey)
        if (!key) return
        const next = Object.assign({}, svc.snoozedApps)
        if (durationMinutes === 0) {
            delete next[key]
        } else if (durationMinutes < 0) {
            next[key] = -1
        } else {
            next[key] = Date.now() + Math.round(durationMinutes * 60000)
        }
        svc.snoozedApps = next
        svc.revision++
        svc._schedulePersist()
    }

    function snoozeLabel(appKey) {
        const key = Matcher.normalizeKey(appKey)
        if (!key) return "Active"
        const v = svc.snoozedApps[key]
        if (v === -1) return "Muted"
        if (typeof v === "number" && v > Date.now()) {
            const mins = Math.max(1, Math.ceil((v - Date.now()) / 60000))
            return "Snoozed " + mins + "m"
        }
        return "Active"
    }

    // Every non-snoozed notification is shown in the island (the old popup stays hidden while the island is on).
    function shouldHandleNotificationInIsland(n) {
        if (!n) return false
        if (svc.themeStore && !svc.themeStore.islandEnabled) return false
        const appName = String(n.appName || "")
        const desktop = String(n.desktopEntry || "")
        if (svc.isAppSnoozed(appName || desktop)) return false
        return true
    }

    function dismissNotificationBanner() {
        const obj = svc.activeNotifObj
        svc.notifActive = false
        notifTimer.stop()
        svc.notifSummary = ""
        svc.notifBody = ""
        svc.activeNotifObj = null
        if (obj) {
            try { obj.dismiss() } catch (e) {}
        }
    }

    function invokeNotificationAction(actionObj) {
        if (!actionObj) return
        try { actionObj.invoke() } catch (e) {}
        const resident = !!(svc.activeNotifObj && svc.activeNotifObj.resident)
        if (!resident) {
            svc.notifActive = false
            notifTimer.stop()
            svc.notifSummary = ""
            svc.notifBody = ""
            svc.activeNotifObj = null
        }
    }

    Connections {
        target: svc.notifications
        function onNotificationReceived(n) {
            if (!svc.shouldHandleNotificationInIsland(n)) return
            if (svc.activeNotifObj && svc.activeNotifObj !== n) {
                try { svc.activeNotifObj.expire() } catch (e) {}
            }
            const appName = String(n.appName || n.desktopEntry || "Notification")
            svc.activeNotifObj = n
            svc.notifApp = appName
            svc.notifSummary = String(n.summary || n.body || "")
            svc.notifBody = n.summary ? String(n.body || "") : ""
            svc.notifTime = Qt.formatTime(new Date(), "HH:mm")
            const iconKey = n.appIcon || n.desktopEntry || ""
            svc.notifIcon = iconKey ? Quickshell.iconPath(iconKey, "") : ""
            svc.notifActive = true
            notifTimer.restart()
        }
    }

    // ── 4. Per-App Usage Timer & Per-App Pomodoro ──────────────────────────
    readonly property int currentAppUsageSec: {
        void svc.revision
        if (!svc.activeAppKey) return 0
        return Number(svc.usageSeconds[svc.activeAppKey] || 0)
    }

    readonly property var currentPomodoro: {
        void svc.revision
        if (!svc.activeAppKey) return null
        return svc.pomodoros[svc.activeAppKey] || null
    }

    readonly property bool pomodoroRunningForCurrentApp: !!(currentPomodoro && currentPomodoro.running && currentPomodoro.remainingSec > 0)

    function startPomodoro(appKey, minutes) {
        const key = Matcher.normalizeKey(appKey || svc.activeAppKey)
        if (!key) return
        const secs = Math.max(60, Math.round((Number(minutes) || 25) * 60))
        const next = Object.assign({}, svc.pomodoros)
        next[key] = { running: true, remainingSec: secs, totalSec: secs, phase: "focus" }
        svc.pomodoros = next
        svc.revision++
        svc._schedulePersist()
    }

    function togglePomodoro(appKey) {
        const key = Matcher.normalizeKey(appKey || svc.activeAppKey)
        if (!key) return
        const cur = svc.pomodoros[key]
        if (!cur) {
            startPomodoro(key, 25)
            return
        }
        const next = Object.assign({}, svc.pomodoros)
        next[key] = Object.assign({}, cur, { running: !cur.running })
        svc.pomodoros = next
        svc.revision++
        svc._schedulePersist()
    }

    function resetPomodoro(appKey) {
        const key = Matcher.normalizeKey(appKey || svc.activeAppKey)
        if (!key || !svc.pomodoros[key]) return
        const next = Object.assign({}, svc.pomodoros)
        delete next[key]
        svc.pomodoros = next
        svc.revision++
        svc._schedulePersist()
    }

    readonly property bool _hasPendingTimedReminder: {
        void svc.revision
        for (let i = 0; i < svc.reminders.length; i++) {
            const r = svc.reminders[i]
            if (!r.done && r.kind === "timed" && r.dueAt > 0) return true
        }
        return false
    }

    // Runs ONLY while an app is focused or a timed reminder is pending (zero idle polling).
    Timer {
        id: oneSecondTimer
        interval: 1000
        repeat: true
        running: svc._loaded && (svc.activeAppKey !== "" || svc._hasPendingTimedReminder)
        onTriggered: {
            const now = Date.now()
            const today = svc._todayStr()
            if (svc.usageDate !== today) {
                svc.usageDate = today
                svc.usageSeconds = {}
            }

            if (svc.activeAppKey !== "") {
                const nextUsage = Object.assign({}, svc.usageSeconds)
                nextUsage[svc.activeAppKey] = Number(nextUsage[svc.activeAppKey] || 0) + 1
                svc.usageSeconds = nextUsage
                svc._unsavedUsageTicks++

                const pomo = svc.pomodoros[svc.activeAppKey]
                if (pomo && pomo.running && pomo.remainingSec > 0) {
                    const rem = pomo.remainingSec - 1
                    const nextPomos = Object.assign({}, svc.pomodoros)
                    if (rem <= 0) {
                        nextPomos[svc.activeAppKey] = Object.assign({}, pomo, { running: false, remainingSec: 0 })
                        svc.pomodoros = nextPomos
                        svc._triggerReminderFire({
                            id: "pomo-" + now,
                            appKey: svc.activeAppKey,
                            appName: svc.activeAppName,
                            text: "Pomodoro complete! Time for a break.",
                            sound: "/usr/share/sounds/freedesktop/stereo/complete.oga"
                        })
                    } else {
                        nextPomos[svc.activeAppKey] = Object.assign({}, pomo, { remainingSec: rem })
                        svc.pomodoros = nextPomos
                    }
                    svc.revision++
                }
            }

            // Check timed reminders
            for (let i = 0; i < svc.reminders.length; i++) {
                const r = svc.reminders[i]
                if (!r.done && r.kind === "timed" && r.dueAt > 0 && now >= r.dueAt) {
                    if (!svc.firingReminder) svc._triggerReminderFire(r)
                    break
                }
            }

            if (svc._unsavedUsageTicks >= 15) {
                svc._unsavedUsageTicks = 0
                svc._schedulePersist()
            } else if (svc.activeAppKey !== "") {
                svc.revision++
            }
        }
    }

    // ── 5. MPRIS Media (merges D-Bus Mpris.players + /tmp/levish/media.json) ─
    property bool overlayOpen: false
    property real mediaPosSec: 0
    property real mediaLenSec: 0
    property bool mediaCanSeek: false
    property real mediaVolFrac: 1.0
    property bool mediaVolSupported: false

    function _syncMediaTiming() {
        const p = svc.activePlayer
        const fb = svc._fallbackMedia
        if (p && (p.trackTitle || p.isPlaying || p.playbackState === MprisPlaybackState.Playing)) {
            const len = (p.lengthSupported && p.length > 0) ? Number(p.length) : Number(fb.length || 0)
            const pos = p.positionSupported ? Math.max(0, Number(p.position || 0)) : Number(fb.position || 0)
            svc.mediaLenSec = Math.max(0, len)
            svc.mediaPosSec = len > 0 ? Math.min(len, pos) : pos
            svc.mediaCanSeek = !!(p.canSeek && len > 0)
            svc.mediaVolSupported = !!p.volumeSupported
            if (p.volumeSupported) svc.mediaVolFrac = Math.max(0, Math.min(1, Number(p.volume)))
        } else {
            const len = Number(fb.length || 0)
            svc.mediaLenSec = Math.max(0, len)
            svc.mediaPosSec = Math.max(0, Number(fb.position || 0))
            svc.mediaCanSeek = false
            svc.mediaVolSupported = false
        }
    }

    Timer {
        id: mediaPosTimer
        interval: 1000
        repeat: true
        running: svc.overlayOpen && svc.mediaPlaying
        onTriggered: svc._syncMediaTiming()
    }

    Connections {
        target: svc.activePlayer
        function onPositionChanged() { svc._syncMediaTiming() }
        function onLengthChanged() { svc._syncMediaTiming() }
        function onVolumeChanged() { svc._syncMediaTiming() }
        function onTrackTitleChanged() { svc._syncMediaTiming() }
        function onPlaybackStateChanged() { svc._syncMediaTiming() }
    }

    onActivePlayerChanged: svc._syncMediaTiming()
    onOverlayOpenChanged: if (svc.overlayOpen) svc._syncMediaTiming()

    property var _fileMedia: ({ player: "", playing: false, title: "", artist: "", album: "", art_url: "" })

    FileView {
        path: "/tmp/levish/media.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const d = svc._parseJson(text())
            if (d && typeof d === "object") {
                svc._fileMedia = d
                svc._syncMediaTiming()
            }
        }
    }

    readonly property var activePlayer: {
        const list = Mpris.players && Mpris.players.values !== undefined
            ? Mpris.players.values : (Mpris.players || [])
        let withTrack = null
        let first = null
        for (let i = 0; i < list.length; i++) {
            const p = list[i]
            if (!p) continue
            if (!first) first = p
            if (p.isPlaying || p.playbackState === MprisPlaybackState.Playing) return p
            if (!withTrack && (p.trackTitle || p.trackArtist || p.identity)) withTrack = p
        }
        return withTrack || first
    }

    readonly property var _fallbackMedia: {
        const fm = svc._fileMedia
        if (fm && fm.player) return fm
        return (svc.store && svc.store.media)
            ? svc.store.media
            : ({ player: "", playing: false, title: "", artist: "", album: "", art_url: "" })
    }

    readonly property var media: {
        const p = svc.activePlayer
        const fb = svc._fallbackMedia
        if (p && (p.trackTitle || p.isPlaying || p.playbackState === MprisPlaybackState.Playing)) {
            return {
                player: p.identity || p.desktopEntry || fb.player || p.dbusName || "Player",
                playing: !!(p.isPlaying || p.playbackState === MprisPlaybackState.Playing),
                title: p.trackTitle || fb.title || "",
                artist: p.trackArtist || fb.artist || "",
                album: p.trackAlbum || fb.album || "",
                art_url: p.trackArtUrl || fb.art_url || ""
            }
        }
        return fb
    }

    readonly property bool mediaPlaying: !!(media.playing && media.player !== "")

    Process { id: mprisFallbackProc }

    function _runPlayerctl(subcmd, extraArg) {
        const pName = svc._fallbackMedia && svc._fallbackMedia.player ? String(svc._fallbackMedia.player) : ""
        mprisFallbackProc.running = false
        const args = pName ? ["playerctl", "--player=" + pName, subcmd] : ["playerctl", subcmd]
        if (extraArg !== undefined && extraArg !== "") args.push(String(extraArg))
        mprisFallbackProc.command = args
        mprisFallbackProc.running = true
    }

    function seekMediaFraction(frac) {
        const len = Number(svc.mediaLenSec || 0)
        if (!(len > 0)) return
        const target = Math.max(0, Math.min(len, Number(frac) * len))
        const cur = Number(svc.mediaPosSec || 0)
        svc.mediaPosSec = target
        const p = svc.activePlayer
        if (p && p.canSeek) {
            p.seek(target - cur)
            return
        }
        svc._runPlayerctl("position", target.toFixed(1))
    }

    function setMediaVolume(frac) {
        const v = Math.max(0, Math.min(1, Number(frac)))
        const p = svc.activePlayer
        if (p && p.volumeSupported) {
            p.volume = v
            svc.mediaVolFrac = v
            return
        }
        if (svc.hasAppAudio) {
            for (let i = 0; i < svc.matchingAppStreams.length; i++) {
                svc.audioService.setVolume(svc.matchingAppStreams[i], v)
            }
            svc._saveAppAudio(svc.activeAppKey, v, svc.appAudioMuted)
        }
    }

    function mediaPlayPause() {
        const p = svc.activePlayer
        if (p && (p.canTogglePlaying || p.canPlay || p.canPause)) {
            if (p.canTogglePlaying) p.togglePlaying()
            else if (p.isPlaying || p.playbackState === MprisPlaybackState.Playing) {
                if (p.canPause) p.pause()
                else p.togglePlaying()
            } else {
                if (p.canPlay) p.play()
                else p.togglePlaying()
            }
            return
        }
        svc._runPlayerctl("play-pause")
    }

    function mediaNext() {
        const p = svc.activePlayer
        if (p && p.canGoNext) { p.next(); return }
        svc._runPlayerctl("next")
    }

    function mediaPrevious() {
        const p = svc.activePlayer
        if (p && p.canGoPrevious) { p.previous(); return }
        svc._runPlayerctl("previous")
    }

    function scrollMpris(deltaStep) {
        const p = svc.activePlayer
        if (!p) return
        if (p.volumeSupported) {
            const nextVol = Math.max(0, Math.min(1, p.volume + (deltaStep > 0 ? 0.05 : -0.05)))
            p.volume = nextVol
            const pct = Math.round(nextVol * 100)
            svc._showOsd("app_volume", svc.media.player || "Media", pct, pct + "%", false, 1600)
        } else {
            if (deltaStep > 0) svc.mediaNext()
            else svc.mediaPrevious()
        }
    }

    // ── Resolved Priority Mode ─────────────────────────────────────────────
    // Priority: osd (2s) > reminder firing (until dismissed) > notification (4s)
    //           > pomodoro > playing media (MPRIS) > window title (idle).
    readonly property string mode: {
        if (svc.osdActive) return "osd"
        if (svc.firingReminder !== null) return "reminder"
        if (svc.notifActive) return "notification"
        if (svc.pomodoroRunningForCurrentApp) return "pomodoro"
        if (svc.mediaPlaying) return "media"
        return "title"
    }

    readonly property bool isActiveState: mode !== "title"
}
