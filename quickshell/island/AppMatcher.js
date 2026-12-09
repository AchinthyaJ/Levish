// Pure JS helpers for matching Hyprland windows to PipeWire audio streams,
// desktop notifications, and friendly application names.
.pragma library

var STREAM_OVERRIDES = {
    "brave-browser":        ["brave", "brave browser", "brave-browser", "chromium"],
    "google-chrome":        ["chrome", "google chrome", "google-chrome", "chromium"],
    "chromium":             ["chromium", "chrome"],
    "vivaldi-stable":       ["vivaldi", "chromium"],
    "microsoft-edge":       ["msedge", "edge", "microsoft edge", "chromium"],
    "com.microsoft.vscode": ["code", "vscode", "vs code", "visual studio code", "electron"],
    "code":                 ["code", "vscode", "vs code", "visual studio code", "electron"],
    "code-oss":             ["code", "code-oss", "vs code", "electron"],
    "discord":              ["discord", "electron", "webrtc"],
    "vesktop":              ["vesktop", "electron", "chromium", "vencord"],
    "webcord":              ["webcord", "electron", "chromium"],
    "slack":                ["slack", "electron"],
    "obsidian":             ["obsidian", "electron"],
    "spotify":              ["spotify"],
    "vlc":                  ["vlc"],
    "mpv":                  ["mpv"],
    "firefox":              ["firefox", "mozilla"],
    "zen":                  ["zen", "zen-browser", "firefox"],
    "zen-alpha":            ["zen", "zen-browser", "firefox"],
    "org.telegram.desktop": ["telegram", "telegram-desktop"],
    "telegramdesktop":      ["telegram", "telegram-desktop"],
    "steam":                ["steam", "steamwebhelper"]
}

function normalizeKey(cls) {
    return String(cls || "").trim().toLowerCase()
}

function friendlyName(cls) {
    var raw = String(cls || "").trim()
    if (!raw) return "Desktop"
    var key = raw.toLowerCase()
    if (key.indexOf("vscode") !== -1 || key === "code" || key === "code-oss") return "VS Code"
    if (key.indexOf("brave") !== -1) return "Brave"
    if (key.indexOf("firefox") !== -1) return "Firefox"
    if (key.indexOf("vesktop") !== -1) return "Vesktop"
    if (key.indexOf("discord") !== -1) return "Discord"
    if (key.indexOf("spotify") !== -1) return "Spotify"
    var base = raw
    if (base.indexOf(".") !== -1) {
        var parts = base.split(".")
        base = parts[parts.length - 1]
    }
    base = base.replace(/-browser$|-desktop$|-bin$/i, "").replace(/[_-]+/g, " ").trim()
    if (!base) return raw
    return base.replace(/\b\w/g, function(c) { return c.toUpperCase() })
}

function classTokens(cls) {
    var key = normalizeKey(cls)
    if (!key) return []
    var tokens = []
    function add(t) {
        if (t && tokens.indexOf(t) === -1) tokens.push(t)
    }
    add(key)
    var overrides = STREAM_OVERRIDES[key]
    if (overrides) {
        for (var i = 0; i < overrides.length; i++) add(overrides[i])
    }
    if (key.indexOf(".") !== -1) {
        var parts = key.split(".")
        add(parts[parts.length - 1])
    }
    var stripped = tokens[tokens.length - 1].replace(/-browser$|-desktop$|-bin$/, "")
    add(stripped)
    return tokens
}

// Match focused window to PipeWire streams in priority order:
//   1. Window class (including override table for Brave / Electron apps)
//   2. Stream application.name / application.process.binary / application.icon-name
//   3. Process PID
function matchAudioStreams(activeClass, activePid, streams, propFn) {
    if (!streams || streams.length === 0) return []
    var key = normalizeKey(activeClass)
    var tokens = classTokens(activeClass)
    var pid = Number(activePid || 0)
    if (!key && pid <= 0) return []

    function getProp(node, k) {
        return propFn ? String(propFn(node, k) || "").trim().toLowerCase() : ""
    }

    // Tier 1: exact class / icon-name / override match
    var tier1 = []
    // Tier 2: application.name or process.binary token match
    var tier2 = []
    // Tier 3: PID match
    var tier3 = []

    for (var i = 0; i < streams.length; i++) {
        var node = streams[i]
        if (!node) continue
        var iconName = getProp(node, "application.icon-name")
        var appName = getProp(node, "application.name")
        var binary = getProp(node, "application.process.binary")
        var nodeName = String(node.name || "").toLowerCase()
        var streamPid = Number(getProp(node, "application.process.id") || 0)

        var isClassHit = false
        for (var t = 0; t < tokens.length; t++) {
            var tok = tokens[t]
            if (iconName === tok || appName === tok || binary === tok) {
                isClassHit = true
                break
            }
        }
        if (isClassHit) {
            tier1.push(node)
            continue
        }

        var isNameHit = false
        for (var t2 = 0; t2 < tokens.length; t2++) {
            var tok2 = tokens[t2]
            if (tok2.length < 3) continue
            if (appName.indexOf(tok2) !== -1 || binary.indexOf(tok2) !== -1 || iconName.indexOf(tok2) !== -1 || nodeName.indexOf(tok2) !== -1) {
                isNameHit = true
                break
            }
        }
        if (isNameHit) {
            tier2.push(node)
            continue
        }

        if (pid > 0 && streamPid > 0 && streamPid === pid) {
            tier3.push(node)
        }
    }

    if (tier1.length > 0) return tier1
    if (tier2.length > 0) return tier2
    return tier3
}

function matchesNotification(activeClass, activeTitle, notifAppName, notifDesktopEntry) {
    var tokens = classTokens(activeClass)
    if (tokens.length === 0) return false
    var a = normalizeKey(notifAppName)
    var d = normalizeKey(notifDesktopEntry)
    var title = normalizeKey(activeTitle)

    for (var i = 0; i < tokens.length; i++) {
        var tok = tokens[i]
        if (!tok) continue
        if (a === tok || d === tok) return true
        if (tok.length >= 3 && ((a && a.indexOf(tok) !== -1) || (d && d.indexOf(tok) !== -1))) return true
    }
    if (a && a.length >= 3 && title && title.indexOf(a) !== -1) return true
    return false
}

function formatDuration(totalSeconds) {
    var sec = Math.max(0, Math.floor(Number(totalSeconds) || 0))
    var h = Math.floor(sec / 3600)
    var m = Math.floor((sec % 3600) / 60)
    var s = sec % 60
    if (h > 0) return h + "h " + (m < 10 ? "0" : "") + m + "m"
    if (m > 0) return m + "m " + (s < 10 ? "0" : "") + s + "s"
    return s + "s"
}

function formatClock(totalSeconds) {
    var sec = Math.max(0, Math.floor(Number(totalSeconds) || 0))
    var m = Math.floor(sec / 60)
    var s = sec % 60
    return (m < 10 ? "0" : "") + m + ":" + (s < 10 ? "0" : "") + s
}

function formatMediaTime(totalSeconds) {
    var sec = Math.max(0, Math.floor(Number(totalSeconds) || 0))
    var h = Math.floor(sec / 3600)
    var m = Math.floor((sec % 3600) / 60)
    var s = sec % 60
    if (h > 0) return h + ":" + (m < 10 ? "0" : "") + m + ":" + (s < 10 ? "0" : "") + s
    return m + ":" + (s < 10 ? "0" : "") + s
}

// Parse quick natural-language reminder entries:
//   - "in 20 min stretch", "in 1h 15m review", "stretch in 20m"
//   - "on return check tabs", "when i return check tabs", "check tabs on return"
//   - "at 18:30 wrap up", "wrap up at 18:30"
// Returns null for plain text so the caller falls back to the manual time picker.
function parseQuickReminder(rawText, nowMs) {
    var raw = String(rawText || "").trim()
    if (!raw) return null
    var now = Number(nowMs) > 0 ? Number(nowMs) : Date.now()

    // 1. "on return ..." or "... on return"
    var retLead = raw.match(/^(?:on\s+return|when\s+i\s+return)\b[,:\s-]*(.+)$/i)
    if (retLead && retLead[1].trim()) {
        return { kind: "return", text: retLead[1].trim(), dueAt: 0, label: "on return" }
    }
    var retTrail = raw.match(/^(.+?)\s+(?:on\s+return|when\s+i\s+return)$/i)
    if (retTrail && retTrail[1].trim()) {
        return { kind: "return", text: retTrail[1].trim(), dueAt: 0, label: "on return" }
    }

    // 2. Relative duration: "in X hr Y min <msg>" or "<msg> in Xm"
    function parseDurMs(hStr, mStr, sStr) {
        var totalSec = 0
        if (hStr) totalSec += Math.round(parseFloat(hStr) * 3600)
        if (mStr) totalSec += Math.round(parseFloat(mStr) * 60)
        if (sStr) totalSec += Math.round(parseFloat(sStr))
        return totalSec > 0 ? totalSec * 1000 : 0
    }

    var durPat = "in\\s+(?:(\\d+(?:\\.\\d+)?)\\s*(?:hours?|hrs?|h))?(?:\\s*(?:(\\d+(?:\\.\\d+)?)\\s*(?:minutes?|mins?|m)))?(?:\\s*(?:(\\d+)\\s*(?:seconds?|secs?|s)))?"
    var leadRe = new RegExp("^" + durPat + "\\b[,:\\s-]+(.+)$", "i")
    var leadM = raw.match(leadRe)
    if (leadM && leadM[4] && leadM[4].trim()) {
        var ms1 = parseDurMs(leadM[1], leadM[2], leadM[3])
        if (ms1 > 0) {
            return {
                kind: "timed",
                text: leadM[4].trim(),
                dueAt: now + ms1,
                label: "in " + formatDuration(Math.round(ms1 / 1000))
            }
        }
    }

    var trailRe = new RegExp("^(.+?)\\s+" + durPat + "$", "i")
    var trailM = raw.match(trailRe)
    if (trailM && trailM[1] && trailM[1].trim()) {
        var ms2 = parseDurMs(trailM[2], trailM[3], trailM[4])
        if (ms2 > 0) {
            return {
                kind: "timed",
                text: trailM[1].trim(),
                dueAt: now + ms2,
                label: "in " + formatDuration(Math.round(ms2 / 1000))
            }
        }
    }

    // 3. Explicit clock time: "at HH:MM <msg>" or "<msg> at HH:MM"
    function atClockMs(hhStr, mmStr) {
        var hh = parseInt(hhStr, 10)
        var mm = parseInt(mmStr, 10)
        if (isNaN(hh) || isNaN(mm) || hh < 0 || hh > 23 || mm < 0 || mm > 59) return 0
        var d = new Date(now)
        d.setHours(hh, mm, 0, 0)
        if (d.getTime() <= now) d.setDate(d.getDate() + 1)
        return d.getTime()
    }

    var atLead = raw.match(/^at\s+(\d{1,2}):(\d{2})\b[,:\s-]*(.+)$/i)
    if (atLead && atLead[3].trim()) {
        var due1 = atClockMs(atLead[1], atLead[2])
        if (due1 > 0) {
            var lbl1 = (atLead[1].length < 2 ? "0" : "") + atLead[1] + ":" + atLead[2]
            return { kind: "timed", text: atLead[3].trim(), dueAt: due1, label: "at " + lbl1 }
        }
    }
    var atTrail = raw.match(/^(.+?)\s+at\s+(\d{1,2}):(\d{2})$/i)
    if (atTrail && atTrail[1].trim()) {
        var due2 = atClockMs(atTrail[2], atTrail[3])
        if (due2 > 0) {
            var lbl2 = (atTrail[2].length < 2 ? "0" : "") + atTrail[2] + ":" + atTrail[3]
            return { kind: "timed", text: atTrail[1].trim(), dueAt: due2, label: "at " + lbl2 }
        }
    }

    return null
}

function mediaMatchesApp(activeClass, activeAppName, playerName) {
    var p = normalizeKey(playerName)
    if (!p) return false
    var name = normalizeKey(activeAppName)
    if (name && (p.indexOf(name) !== -1 || name.indexOf(p) !== -1)) return true
    var tokens = classTokens(activeClass)
    for (var i = 0; i < tokens.length; i++) {
        var tok = tokens[i]
        if (tok && tok.length >= 3 && (p.indexOf(tok) !== -1 || tok.indexOf(p) !== -1)) return true
    }
    return false
}
