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
